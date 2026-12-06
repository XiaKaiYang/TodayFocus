import Foundation

/// 备战复盘与记忆提取智能服务
public final class ExamMemoryAIService: Sendable {
    public static let shared = ExamMemoryAIService()

    private init() {}

    /// 综合当天数据生成《今日备战战报》（支持接入本地/云端 LLM 动态生成 + 确定性降级兜底）
    public func generateDailyDiary(
        for date: Date,
        totalMinutes: Int,
        sessionsCount: Int,
        subjectMinutes: [String: Int],
        completedTaskTitles: [String],
        distractionCount: Int,
        llmGenerator: (@Sendable (String) async throws -> String)? = nil
    ) async -> DailyStudyDiary {
        // 计算专注效率指数 (0 ~ 100)
        var score = 70
        if totalMinutes >= 360 { // >= 6小时
            score += 20
        } else if totalMinutes >= 240 { // >= 4小时
            score += 10
        }
        if distractionCount == 0 {
            score += 10
        } else {
            score = max(30, score - distractionCount * 5)
        }
        score = min(100, score)

        // 生成默认每日记忆标题
        let topSubject = subjectMinutes.max(by: { $0.value < $1.value })?.key ?? "核心工作"
        var title: String
        if totalMinutes >= 300 {
            title = "每日记忆：\(topSubject)深度推进与阶段性收尾"
        } else if totalMinutes >= 120 {
            title = "每日记忆：推进\(topSubject)与关键节点沉淀"
        } else {
            title = "每日记忆：日常工作轨迹与上下文记录"
        }

        var generatedReport: String
        var tomorrowPlans: [String]
        var keyBreakthroughs: [String] = completedTaskTitles.isEmpty ? ["核心考点沉淀"] : Array(completedTaskTitles.prefix(3))

        if totalMinutes > 0 {
            let taskText = completedTaskTitles.isEmpty ? "日常重点推进与知识巩固" : completedTaskTitles.joined(separator: "、")
            generatedReport = """
            今日有效专注达到 \(totalMinutes) 分钟（共计 \(sessionsCount) 个专注周期）。
            在【\(topSubject)】方向投入最为专注，完成或推进了：\(taskText)。
            \(distractionCount == 0 ? "全天几乎零干扰，保持了高纯度专注心流！" : "期间出现约 \(distractionCount) 次轻微分心，建议在易疲劳时段缩短单次番茄钟时长（如 25 分钟一休）。")
            持续记录真实轨迹有助于形成稳定的长期复盘习惯。
            """
            tomorrowPlans = [
                "延续今日高优先主线的未完成节点",
                "结合睡眠学习整合后的记忆卡片进行巩固",
                "预留 30 分钟整理次日核心时间块"
            ]
        } else {
            generatedReport = "今日尚未开启有效专注。选择一个核心待办，立即开启第一段深度专注计时吧！"
            tomorrowPlans = ["开启至少 1 个 45 分钟深度专注周期", "梳理本周重点任务与记忆库变更"]
        }

        // 若提供了自定义 LLM 生成器或处于非单元测试运行时且已开启有效专注，尝试调用大模型生成个性化复盘
        let isRunningUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if totalMinutes > 0, (llmGenerator != nil || !isRunningUnitTests) {
            let subjectSummary = PerceptionExclusionManager.shared.sanitizeSensitiveText(
                subjectMinutes.map { "\($0.key): \($0.value)分钟" }.joined(separator: "，")
            )
            let rawTasks = PerceptionExclusionManager.shared.sanitizeSensitiveText(
                completedTaskTitles.prefix(6).joined(separator: "；")
            )
            let prompt = PerceptionExclusionManager.shared.sanitizeSensitiveText("""
            请根据今日真实专注轨迹生成结构化《今日备战战报》JSON（仅输出合法 JSON 对象）：
            - 总专注时长：\(totalMinutes) 分钟（\(sessionsCount) 个周期，分心 \(distractionCount) 次）
            - 科目/领域分布：\(subjectSummary.isEmpty ? topSubject : subjectSummary)
            - 完成事项与研读材料：\(rawTasks.isEmpty ? "日常推进" : rawTasks)

            输出 JSON 格式：
            {
              "diaryTitle": "每日记忆：...",
              "aiReviewReport": "100字左右的针对性复盘点评",
              "breakthroughKeypoints": ["关键突破1", "关键突破2"],
              "tomorrowActionPlan": ["明日行动建议1", "明日行动建议2"]
            }
            """)
            do {
                let rawResponse: String
                if let customGen = llmGenerator {
                    rawResponse = try await customGen(prompt)
                } else {
                    rawResponse = try await Self.invokeConfiguredLLM(prompt: prompt)
                }
                if let firstBrace = rawResponse.firstIndex(of: "{"),
                   let lastBrace = rawResponse.lastIndex(of: "}"),
                   firstBrace < lastBrace,
                   let data = String(rawResponse[firstBrace...lastBrace]).data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    if let t = (json["diaryTitle"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
                        title = t
                    }
                    if let r = (json["aiReviewReport"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !r.isEmpty {
                        generatedReport = r
                    }
                    if let kp = json["breakthroughKeypoints"] as? [String], !kp.isEmpty {
                        keyBreakthroughs = Array(kp.prefix(4))
                    }
                    if let tp = json["tomorrowActionPlan"] as? [String], !tp.isEmpty {
                        tomorrowPlans = Array(tp.prefix(4))
                    }
                }
            } catch {
                // 静默回退至确定性战报模板，保证离线可用性
            }
        }

        return DailyStudyDiary(
            date: Calendar.current.startOfDay(for: date),
            totalFocusMinutes: totalMinutes,
            sessionCount: sessionsCount,
            subjectMinutes: subjectMinutes,
            efficiencyScore: score,
            diaryTitle: title,
            aiReviewReport: generatedReport,
            breakthroughKeypoints: keyBreakthroughs,
            tomorrowActionPlan: tomorrowPlans,
            createdAt: Date()
        )
    }

    private static let dailyDiaryStaticSystemPrompt = """
    你是专业、严谨的个人效率与专注复盘助手。仅输出严格合法的 JSON 对象，不输出任何 Markdown 代码块以外的解释文字。
    """

    private static func invokeConfiguredLLM(prompt: String) async throws -> String {
        let startTime = Date()
        let sanitizedPrompt = PerceptionExclusionManager.shared.sanitizeSensitiveText(prompt)
        let prefixHash = AIWorkspaceBriefingService.computeSHA256Hex(dailyDiaryStaticSystemPrompt)
        let defaults = UserDefaults.standard
        let engineType = (defaults.string(forKey: "preferences.aiVisionEngineType") ?? "local").lowercased()
        if engineType == "cloud" {
            let baseURL = defaults.string(forKey: "preferences.aiVisionCloudBaseURL") ?? ""
            let apiKey = defaults.string(forKey: "preferences.aiVisionCloudAPIKey") ?? ""
            let model = defaults.string(forKey: "preferences.aiVisionCloudModel") ?? "gpt-4o-mini"
            guard !baseURL.isEmpty, !apiKey.isEmpty, let url = URL(string: baseURL) else {
                throw URLError(.userAuthenticationRequired)
            }
            var endpoint = url.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines)
            if !endpoint.hasSuffix("/chat/completions") {
                while endpoint.hasSuffix("/") { endpoint.removeLast() }
                endpoint += "/chat/completions"
            }
            guard let reqURL = URL(string: endpoint) else { throw URLError(.badURL) }
            var request = URLRequest(url: reqURL)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            request.timeoutInterval = 15.0
            let body: [String: Any] = [
                "model": model,
                "response_format": ["type": "json_object"],
                "messages": [
                    ["role": "system", "content": dailyDiaryStaticSystemPrompt],
                    ["role": "user", "content": sanitizedPrompt]
                ],
                "max_tokens": 800,
                "temperature": 0.3
            ]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, response) = try await AIWorkspaceBriefingService.performURLRequestWithRetry(
                request,
                priority: .backgroundMaintenance
            )
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let message = choices.first?["message"] as? [String: Any],
                  let content = (message["content"] as? String) ?? (message["reasoning_content"] as? String) else {
                throw URLError(.cannotParseResponse)
            }
            let usage = AIWorkspaceBriefingService.parseTokenUsage(from: json, isOllama: false)
            let latencyMs = Int(Date().timeIntervalSince(startTime) * 1000)
            let promptLen = dailyDiaryStaticSystemPrompt.count + sanitizedPrompt.count
            let respLen = content.count
            await MainActor.run {
                AIWorkspaceBriefingService.shared.recordVisionLLMTelemetry(
                    caller: "memory_diary",
                    modelName: model,
                    promptChars: promptLen,
                    responseChars: respLen,
                    latencyMs: latencyMs,
                    prefixHash: prefixHash,
                    promptTokens: usage.prompt,
                    cachedTokens: usage.cached,
                    completionTokens: usage.completion,
                    jsonParseSucceeded: content.contains("{")
                )
            }
            return content
        } else {
            var host = defaults.string(forKey: "preferences.aiVisionLocalHost") ?? "http://127.0.0.1:11434"
            let model = defaults.string(forKey: "preferences.aiVisionLocalModel") ?? "qwen2.5-vl:7b"
            if !host.hasSuffix("/") { host += "/" }
            guard let reqURL = URL(string: "\(host)api/generate") else { throw URLError(.badURL) }
            var request = URLRequest(url: reqURL)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.timeoutInterval = 12.0
            let body: [String: Any] = [
                "model": model,
                "system": dailyDiaryStaticSystemPrompt,
                "prompt": sanitizedPrompt,
                "stream": false,
                "format": "json",
                "keep_alive": "10m"
            ]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, response) = try await AIWorkspaceBriefingService.performURLRequestWithRetry(
                request,
                priority: .backgroundMaintenance
            )
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let text = json["response"] as? String else {
                throw URLError(.cannotParseResponse)
            }
            let usage = AIWorkspaceBriefingService.parseTokenUsage(from: json, isOllama: true)
            let latencyMs = Int(Date().timeIntervalSince(startTime) * 1000)
            let promptLen = dailyDiaryStaticSystemPrompt.count + sanitizedPrompt.count
            let respLen = text.count
            await MainActor.run {
                AIWorkspaceBriefingService.shared.recordVisionLLMTelemetry(
                    caller: "memory_diary_local",
                    modelName: model,
                    promptChars: promptLen,
                    responseChars: respLen,
                    latencyMs: latencyMs,
                    prefixHash: prefixHash,
                    promptTokens: usage.prompt,
                    cachedTokens: usage.cached,
                    completionTokens: usage.completion,
                    jsonParseSucceeded: text.contains("{")
                )
            }
            return text
        }
    }
}
