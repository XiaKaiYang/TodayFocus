import Foundation

/// 统一的视觉专注判定协议（支持滑窗历史轨迹 `<agent_status>` 注入，降低查资料误判率）
public protocol FocusVisionEvaluator: Sendable {
    func checkHealth() async throws -> String
    func evaluate(
        screenshotJPEG: Data,
        targetGoal: String,
        timestamp: Date,
        recentTrajectoryStatus: String
    ) async throws -> FocusVerdict
}

public extension FocusVisionEvaluator {
    func evaluate(screenshotJPEG: Data, targetGoal: String, timestamp: Date) async throws -> FocusVerdict {
        try await evaluate(
            screenshotJPEG: screenshotJPEG,
            targetGoal: targetGoal,
            timestamp: timestamp,
            recentTrajectoryStatus: ""
        )
    }

    func evaluate(screenshotJPEG: Data, targetGoal: String) async throws -> FocusVerdict {
        try await evaluate(
            screenshotJPEG: screenshotJPEG,
            targetGoal: targetGoal,
            timestamp: Date(),
            recentTrajectoryStatus: ""
        )
    }
}

/// 视觉模型统一调度与弹性请求已由 `LocalModelScheduler` 统一托管（含单端点优先级抢占 + AIMD 自适应并发 + 退避重试）

/// 本地 Ollama 专属执行器
public final class OllamaVisionEvaluator: FocusVisionEvaluator, @unchecked Sendable {
    public let hostURL: URL
    public let modelName: String

    /// 绝对静态的视觉评审系统前缀（拆分自 `prompt`，使本地推理也能命中静态前缀 KV Cache，第2章 2.3 节）
    public static let staticSystemPrompt = """
    你是专注状态视觉审查助手。请根据所附屏幕截图与历史轨迹状态栏，判断用户是否围绕当前专注目标开展工作（包括查资料、看文档、搜索文献、使用开发工具等正当辅助行为）。必须且仅输出严格合法 JSON 对象：
    {"isFocused": true, "confidence": 0.95, "currentActivity": "当前具体活动简述", "reasoning": "简短判定理由"}
    """

    public init(hostURL: URL, modelName: String) {
        self.hostURL = hostURL
        self.modelName = modelName
    }

    /// 获取本地已安装的所有模型列表
    public func fetchAvailableModels() async throws -> [String] {
        let endpoint = hostURL.appendingPathComponent("api/tags")
        let (data, response) = try await URLSession.shared.data(from: endpoint)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        struct TagsResponse: Decodable {
            struct ModelItem: Decodable {
                let name: String
            }
            let models: [ModelItem]?
        }
        let decoded = try JSONDecoder().decode(TagsResponse.self, from: data)
        return decoded.models?.map(\.name) ?? []
    }

    /// 检查 Ollama 服务连通性与模型可用性
    public func checkHealth() async throws -> String {
        let models = try await fetchAvailableModels()
        if models.isEmpty {
            return "服务正常运行，但尚未检测到本地模型。可运行 `ollama run qwen2.5-vl:7b` 下载"
        }
        return "连接正常，检测到 \(models.count) 个本地模型"
    }

    /// 执行单次专注判定（静态 `system` 前缀前置 + 动态 `<agent_status>` 轨迹状态栏置尾 + 弹性重试 + 遥测上报）
    public func evaluate(
        screenshotJPEG: Data,
        targetGoal: String,
        timestamp: Date,
        recentTrajectoryStatus: String = ""
    ) async throws -> FocusVerdict {
        let startTime = Date()
        let endpoint = hostURL.appendingPathComponent("api/generate")
        let base64Image = screenshotJPEG.base64EncodedString()
        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "HH:mm:ss"
        let timeStr = timeFormatter.string(from: timestamp)

        let trajectoryBlock = recentTrajectoryStatus.isEmpty
            ? ""
            : "\n<agent_status>\n\(recentTrajectoryStatus)\n</agent_status>"

        let prompt = """
        用户当前的专注目标是:「\(targetGoal)」。
        此屏幕截图采集的时间节点为: [\(timeStr)]。\(trajectoryBlock)
        """
        let body: [String: Any] = [
            "model": modelName,
            "system": Self.staticSystemPrompt,
            "prompt": prompt,
            "images": [base64Image],
            "stream": false,
            "format": "json",
            "keep_alive": "10m"
        ]
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 25.0

        let (data, rawResponse) = try await LocalModelScheduler.shared.performURLRequest(request, priority: .visionAudit)
        guard let http = rawResponse as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        let rawJSON = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let usage = AIWorkspaceBriefingService.parseTokenUsage(from: rawJSON, isOllama: true)
        let prefixHash = AIWorkspaceBriefingService.computeSHA256Hex(Self.staticSystemPrompt)
        let latencyMs = Int(Date().timeIntervalSince(startTime) * 1000)

        struct OllamaResponse: Decodable {
            let response: String?
        }
        let res = try JSONDecoder().decode(OllamaResponse.self, from: data)
        guard let text = res.response else {
            throw URLError(.cannotParseResponse)
        }
        let parsed = try? Self.parseVerdictJSON(from: text)
        let promptLen = Self.staticSystemPrompt.count + prompt.count
        let respLen = text.count
        let model = modelName
        Task { @MainActor in
            AIWorkspaceBriefingService.shared.recordVisionLLMTelemetry(
                caller: "vision_local",
                modelName: model,
                promptChars: promptLen,
                responseChars: respLen,
                latencyMs: latencyMs,
                prefixHash: prefixHash,
                promptTokens: usage.prompt,
                cachedTokens: usage.cached,
                completionTokens: usage.completion,
                jsonParseSucceeded: parsed != nil
            )
        }
        guard let parsed else {
            throw URLError(.cannotParseResponse)
        }
        return parsed
    }

    public static func extractJSON(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = trimmed.firstIndex(of: "{"),
           let end = trimmed.lastIndex(of: "}"),
           start <= end {
            return String(trimmed[start...end])
        }
        return trimmed
    }

    private static func parseVerdictJSON(from text: String) throws -> FocusVerdict {
        let cleaned = extractJSON(from: text)
        guard let data = cleaned.data(using: .utf8) else {
            throw URLError(.cannotParseResponse)
        }
        return try JSONDecoder().decode(FocusVerdict.self, from: data)
    }
}

/// 云端 API 专属执行器 (兼容 OpenAI Vision 格式)
public final class CloudVisionEvaluator: FocusVisionEvaluator, @unchecked Sendable {
    public let baseURL: URL
    public let apiKey: String
    public let modelName: String

    public init(baseURL: URL, apiKey: String, modelName: String) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.modelName = modelName
    }

    private var chatCompletionsEndpoint: URL {
        var str = baseURL.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines)
        if str.hasSuffix("/chat/completions") {
            return URL(string: str) ?? baseURL
        }
        while str.hasSuffix("/") {
            str.removeLast()
        }
        return URL(string: "\(str)/chat/completions") ?? baseURL.appendingPathComponent("chat/completions")
    }

    private var modelsEndpoint: URL {
        var str = baseURL.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines)
        if str.hasSuffix("/chat/completions") {
            str = String(str.dropLast("/chat/completions".count))
        }
        while str.hasSuffix("/") {
            str.removeLast()
        }
        return URL(string: "\(str)/models") ?? baseURL.appendingPathComponent("models")
    }

    /// 验证 API Key 与服务端点
    public func checkHealth() async throws -> String {
        let endpoint = modelsEndpoint
        var request = URLRequest(url: endpoint)
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.timeoutInterval = 10.0
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        if http.statusCode == 200 {
            return "API Key 与服务端点验证通过"
        } else {
            let bodyText = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw NSError(
                domain: "CloudVisionEvaluator",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "验证失败 (HTTP \(http.statusCode)): \(bodyText)"]
            )
        }
    }

    /// 执行云端多模态专注判定（静态系统提示词命中 Prompt Cache，动态时间与 `<agent_status>` 追加在用户消息末尾，支持退避重试与遥测上报）
    public static let staticCloudSystemPrompt = """
    You are an AI focus auditor. Determine whether the user's current screen activity supports their target focus goal (including legitimate auxiliary actions such as reading documentation, searching technical references, or checking academic papers related to the goal). Pay close attention to any learned boundary rules inside <agent_status>. Output valid JSON only with schema: {"isFocused": true, "confidence": 0.95, "currentActivity": "string", "reasoning": "string"}.
    """

    public func evaluate(
        screenshotJPEG: Data,
        targetGoal: String,
        timestamp: Date,
        recentTrajectoryStatus: String = ""
    ) async throws -> FocusVerdict {
        let startTime = Date()
        let endpoint = chatCompletionsEndpoint
        let base64Image = screenshotJPEG.base64EncodedString()
        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "HH:mm:ss"
        let timeStr = timeFormatter.string(from: timestamp)

        let trajectoryBlock = recentTrajectoryStatus.isEmpty
            ? ""
            : "\n<agent_status>\n\(recentTrajectoryStatus)\n</agent_status>"

        let prompt = """
        用户当前的专注目标是:「\(targetGoal)」。
        此屏幕截图采集的时间节点为: [\(timeStr)]。\(trajectoryBlock)
        """
        let payload: [String: Any] = [
            "model": modelName,
            "response_format": ["type": "json_object"],
            "messages": [
                [
                    "role": "system",
                    "content": Self.staticCloudSystemPrompt
                ],
                [
                    "role": "user",
                    "content": [
                        ["type": "text", "text": prompt],
                        [
                            "type": "image_url",
                            "image_url": [
                                "url": "data:image/jpeg;base64,\(base64Image)",
                                "detail": "low"
                            ]
                        ]
                    ]
                ]
            ],
            "max_tokens": 1500,
            "temperature": 0.2
        ]
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        request.timeoutInterval = 30.0

        let (data, rawResponse) = try await LocalModelScheduler.shared.performURLRequest(request, priority: .visionAudit)
        guard let http = rawResponse as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard http.statusCode == 200 else {
            let errorText = String(data: data, encoding: .utf8) ?? "HTTP status \(http.statusCode)"
            throw NSError(
                domain: "CloudVisionEvaluator",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: errorText]
            )
        }

        let rawJSON = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let usage = AIWorkspaceBriefingService.parseTokenUsage(from: rawJSON, isOllama: false)
        let prefixHash = AIWorkspaceBriefingService.computeSHA256Hex(Self.staticCloudSystemPrompt)
        let latencyMs = Int(Date().timeIntervalSince(startTime) * 1000)

        struct OpenAIResponse: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable {
                    let content: String?
                    let reasoning_content: String?
                }
                let message: Message
            }
            let choices: [Choice]?
        }
        let res = try JSONDecoder().decode(OpenAIResponse.self, from: data)
        guard let choice = res.choices?.first else {
            throw URLError(.cannotParseResponse)
        }
        let rawText = (choice.message.content?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? (choice.message.content ?? "")
            : (choice.message.reasoning_content ?? "")
        guard !rawText.isEmpty else {
            throw URLError(.cannotParseResponse)
        }
        let cleaned = OllamaVisionEvaluator.extractJSON(from: rawText)
        let parsedVerdict = cleaned.data(using: .utf8).flatMap { try? JSONDecoder().decode(FocusVerdict.self, from: $0) }
        let promptLen = Self.staticCloudSystemPrompt.count + prompt.count
        let respLen = rawText.count
        let model = modelName
        Task { @MainActor in
            AIWorkspaceBriefingService.shared.recordVisionLLMTelemetry(
                caller: "vision_cloud",
                modelName: model,
                promptChars: promptLen,
                responseChars: respLen,
                latencyMs: latencyMs,
                prefixHash: prefixHash,
                promptTokens: usage.prompt,
                cachedTokens: usage.cached,
                completionTokens: usage.completion,
                jsonParseSucceeded: parsedVerdict != nil
            )
        }
        guard var verdict = parsedVerdict else {
            throw URLError(.cannotParseResponse)
        }
        verdict.timestamp = timestamp
        return verdict
    }
}
