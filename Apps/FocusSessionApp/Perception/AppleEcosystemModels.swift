import Foundation
import Combine

/// 备忘录文件夹元数据
public struct AppleNotesFolder: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var name: String
    public var noteCount: Int

    public init(id: String, name: String, noteCount: Int = 0) {
        self.id = id
        self.name = name
        self.noteCount = noteCount
    }
}

/// 备忘录单篇笔记详情
public struct AppleNoteItem: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var name: String
    public var folder: String
    public var body: String
    public var modifiedDate: Date?

    public init(id: String, name: String, folder: String, body: String, modifiedDate: Date? = nil) {
        self.id = id
        self.name = name
        self.folder = folder
        self.body = body
        self.modifiedDate = modifiedDate
    }

    public var previewSnippet: String {
        let lines = body.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if lines.count > 1 {
            return lines.dropFirst().prefix(3).joined(separator: " ")
        }
        return lines.first ?? "暂无内容"
    }
}

/// 邮件考务与研读分类
public enum ExamMailCategory: String, CaseIterable, Codable, Sendable {
    case examNotice = "考务公告"
    case admitCard = "准考证/考场"
    case examResult = "初试/复试成绩"
    case registration = "报名与缴费"
    case academic = "学术研讨/前沿"
    case general = "重要提醒"

    public var icon: String {
        switch self {
        case .examNotice: return "megaphone.fill"
        case .admitCard: return "person.text.rectangle"
        case .examResult: return "graduationcap.fill"
        case .registration: return "checkmark.seal.fill"
        case .academic: return "book.closed.fill"
        case .general: return "bell.fill"
        }
    }
}

/// 邮箱条目（针对考研/考公重要通知智能识别）
public struct AppleMailItem: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var subject: String
    public var sender: String
    public var date: Date?
    public var snippet: String
    public var category: ExamMailCategory
    public var extractedDeadline: String?
    public var sourceAccount: String

    public init(
        id: String,
        subject: String,
        sender: String,
        date: Date?,
        snippet: String,
        category: ExamMailCategory,
        extractedDeadline: String? = nil,
        sourceAccount: String = "Google Gmail"
    ) {
        self.id = id
        self.subject = subject
        self.sender = sender
        self.date = date
        self.snippet = snippet
        self.category = category
        self.extractedDeadline = extractedDeadline
        self.sourceAccount = sourceAccount
    }
}

public typealias GmailMessageItem = AppleMailItem

/// 系统待办（提醒事项）
public struct AppleReminderItem: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var listName: String
    public var title: String
    public var notes: String
    public var dueDate: Date?

    public init(id: String, listName: String, title: String, notes: String = "", dueDate: Date? = nil) {
        self.id = id
        self.listName = listName
        self.title = title
        self.notes = notes
        self.dueDate = dueDate
    }
}

/// 系统日历日程
public struct AppleCalendarItem: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var title: String
    public var startDate: Date?
    public var calendarName: String

    public init(id: String, title: String, startDate: Date?, calendarName: String) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.calendarName = calendarName
    }
}

/// 系统通讯录联系人条目
public struct AppleContactItem: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var fullName: String
    public var organization: String
    public var email: String
    public var phone: String

    public init(id: String, fullName: String, organization: String = "", email: String = "", phone: String = "") {
        self.id = id
        self.fullName = fullName
        self.organization = organization
        self.email = email
        self.phone = phone
    }
}

// MARK: - 标准 MCP (Model Context Protocol) JSON-RPC 2.0 客户端与跨工具动态发现（第4章 4.3/4.4 节）

public enum MCPTransportKind: String, Codable, Equatable, Sendable {
    case builtinAdapter
    case streamableHTTP
}

public struct MCPServerConfig: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var transport: MCPTransportKind
    public var endpointURL: String
    public var authToken: String
    public var isEnabled: Bool
    /// 故障安全只读标志：默认 true，禁止非授权写入型外部工具直接越权执行（第1章 1.2.5 & 第4章 4.6）
    public var isReadOnly: Bool

    public init(
        id: String = UUID().uuidString,
        name: String,
        transport: MCPTransportKind,
        endpointURL: String = "",
        authToken: String = "",
        isEnabled: Bool = true,
        isReadOnly: Bool = true
    ) {
        self.id = id
        self.name = name
        self.transport = transport
        self.endpointURL = endpointURL
        self.authToken = authToken
        self.isEnabled = isEnabled
        self.isReadOnly = isReadOnly
    }
}

public struct MCPDiscoveredTool: Identifiable, Codable, Equatable, Sendable {
    public var id: String { "\(serverId)::\(name)" }
    public var serverId: String
    public var serverName: String
    public var name: String
    public var description: String
    public var inputSchemaJSON: String
    public var riskLevel: String
    public var isReadOnly: Bool

    /// 命名空间隔离后的 OpenAI Tool 名称，防止不同 MCP Server 同名工具冲突（第4章 思考题2）
    public var namespacedToolName: String {
        let safeServer = serverId
            .replacingOccurrences(of: #"[^a-zA-Z0-9_]"#, with: "_", options: .regularExpression)
        let safeName = name
            .replacingOccurrences(of: #"[^a-zA-Z0-9_]"#, with: "_", options: .regularExpression)
        return "mcp__\(safeServer)__\(safeName)"
    }

    public init(
        serverId: String,
        serverName: String,
        name: String,
        description: String,
        inputSchemaJSON: String = #"{"type":"object","properties":{}}"#,
        riskLevel: String = "low",
        isReadOnly: Bool = true
    ) {
        self.serverId = serverId
        self.serverName = serverName
        self.name = name
        self.description = description
        self.inputSchemaJSON = inputSchemaJSON
        self.riskLevel = riskLevel
        self.isReadOnly = isReadOnly
    }
}

public enum MCPServerConnectionStatus: Equatable, Sendable {
    case idle
    case connecting
    case connected(toolCount: Int)
    case error(message: String)
}

/// AGH 副作用账本结算状态：严格区分“前置校验确定未生效”、“已结算完成”与“发出后中断导致的结算未知”
public enum ToolEffectSettlement: String, Codable, Equatable, Sendable {
    case rejectedBeforeEffect = "rejected_before_effect"
    case settled = "settled"
    case unknownSettlement = "unknown_settlement"
}

public struct MCPToolExecutionResult: Equatable, Sendable {
    public let isError: Bool
    public let content: String
    public let serverId: String
    public let toolName: String
    public let latencyMs: Int
    public let settlement: ToolEffectSettlement

    public init(
        isError: Bool,
        content: String,
        serverId: String,
        toolName: String,
        latencyMs: Int,
        settlement: ToolEffectSettlement = .settled
    ) {
        self.isError = isError
        self.content = content
        self.serverId = serverId
        self.toolName = toolName
        self.latencyMs = latencyMs
        self.settlement = settlement
    }
}

/// 标准 MCP Client Hub：管理内置生态 MCP 适配器与外部 Streamable HTTP MCP Server，提供 JSON-RPC 2.0 发现与调用及主动工具发现
@MainActor
public final class MCPClientHub: ObservableObject {
    public static let shared = MCPClientHub()

    private static let storageKey = "todayfocus.mcp_server_configs_v1"

    @Published public private(set) var servers: [MCPServerConfig] = []
    @Published public private(set) var serverStatuses: [String: MCPServerConnectionStatus] = [:]
    @Published public private(set) var discoveredTools: [MCPDiscoveredTool] = []
    @Published public private(set) var lastCallLog: [MCPToolExecutionResult] = []

    private var nextRPCId: Int = 1

    public static var defaultBuiltinServers: [MCPServerConfig] {
        [
            MCPServerConfig(
                id: "builtin_anki",
                name: "AnkiConnect MCP",
                transport: .builtinAdapter,
                endpointURL: "http://127.0.0.1:8765",
                isEnabled: true,
                isReadOnly: true
            ),
            MCPServerConfig(
                id: "builtin_websearch",
                name: "Web Intelligence MCP",
                transport: .builtinAdapter,
                endpointURL: "https://cn.bing.com/search",
                isEnabled: true,
                isReadOnly: true
            ),
            MCPServerConfig(
                id: "builtin_calendar_mail",
                name: "Calendar & Mail MCP",
                transport: .builtinAdapter,
                endpointURL: "local://apple-ecosystem",
                isEnabled: true,
                isReadOnly: true
            )
        ]
    }

    private init() {
        loadServers()
        refreshBuiltinDiscoveredToolsSynchronously()
    }

    private func loadServers() {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode([MCPServerConfig].self, from: data),
           !decoded.isEmpty {
            var merged = decoded
            // 确保 3 个核心内置适配器存在
            for builtin in Self.defaultBuiltinServers where !merged.contains(where: { $0.id == builtin.id }) {
                merged.insert(builtin, at: 0)
            }
            self.servers = merged
        } else {
            self.servers = Self.defaultBuiltinServers
        }
    }

    private func saveServers() {
        if let data = try? JSONEncoder().encode(servers) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    // MARK: - MCP JSON-RPC 2.0 协议编解码（纯函数，可直接单元测试）

    nonisolated public static func buildJSONRPCRequest(
        id: Int,
        method: String,
        params: [String: Any] = [:]
    ) throws -> Data {
        let payload: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id,
            "method": method,
            "params": params
        ]
        return try JSONSerialization.data(withJSONObject: payload)
    }

    /// 兼容普通 JSON 与 Streamable HTTP SSE (`text/event-stream` 中的 `data: {...}` 事件) 负载提取
    nonisolated public static func extractJSONRPCPayloadData(_ rawData: Data) -> Data {
        guard let rawText = String(data: rawData, encoding: .utf8) else { return rawData }
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
            return rawData
        }
        // 解析 SSE 流（查找最后一个有效 JSON-RPC `data:` 行，兼容 Streamable HTTP MCP 服务端）
        let lines = rawText.components(separatedBy: .newlines)
        var candidatePayloads: [String] = []
        var buffer = ""
        for line in lines {
            let clean = line.trimmingCharacters(in: .whitespaces)
            if clean.hasPrefix("data:") {
                let payloadPart = String(clean.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                if payloadPart == "[DONE]" { continue }
                if !payloadPart.isEmpty {
                    if payloadPart.hasPrefix("{") || payloadPart.hasPrefix("[") {
                        candidatePayloads.append(payloadPart)
                    } else {
                        buffer += payloadPart
                    }
                }
            } else if clean.isEmpty && !buffer.isEmpty {
                candidatePayloads.append(buffer)
                buffer = ""
            }
        }
        if !buffer.isEmpty {
            candidatePayloads.append(buffer)
        }
        for payload in candidatePayloads.reversed() {
            if let d = payload.data(using: .utf8),
               (try? JSONSerialization.jsonObject(with: d)) != nil {
                return d
            }
        }
        return rawData
    }

    nonisolated public static func parseToolsListResponse(
        _ data: Data,
        serverId: String,
        serverName: String,
        enforceReadOnly: Bool = true
    ) throws -> [MCPDiscoveredTool] {
        let jsonPayload = extractJSONRPCPayloadData(data)
        guard let root = try JSONSerialization.jsonObject(with: jsonPayload) as? [String: Any] else {
            throw URLError(.cannotParseResponse)
        }
        if let errorObj = root["error"] as? [String: Any] {
            let msg = (errorObj["message"] as? String) ?? "MCP JSON-RPC error"
            throw NSError(domain: "MCPClientHub", code: (errorObj["code"] as? Int) ?? -32000, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        guard let result = root["result"] as? [String: Any],
              let rawTools = result["tools"] as? [[String: Any]] else {
            throw URLError(.cannotParseResponse)
        }

        return rawTools.compactMap { item -> MCPDiscoveredTool? in
            guard let rawName = (item["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !rawName.isEmpty else { return nil }
            // 工具描述防提示注入截断与清洗（第4章 4.3 节安全审查）
            let rawDesc = (item["description"] as? String) ?? "MCP 工具 \(rawName)"
            let sanitizedDesc = String(
                PerceptionExclusionManager.shared.sanitizeSensitiveText(rawDesc)
                    .replacingOccurrences(of: "\n", with: " ")
                    .prefix(240)
            )
            let schemaJSON: String
            if let schemaObj = item["inputSchema"],
               let sData = try? JSONSerialization.data(withJSONObject: schemaObj),
               let sStr = String(data: sData, encoding: .utf8) {
                schemaJSON = sStr
            } else {
                schemaJSON = #"{"type":"object","properties":{}}"#
            }

            let annotations = item["annotations"] as? [String: Any]
            let readOnlyHint = (annotations?["readOnlyHint"] as? Bool) ?? enforceReadOnly
            let destructiveHint = (annotations?["destructiveHint"] as? Bool) ?? false
            let riskLevel = destructiveHint ? "high" : (readOnlyHint ? "low" : "medium")

            return MCPDiscoveredTool(
                serverId: serverId,
                serverName: serverName,
                name: rawName,
                description: sanitizedDesc,
                inputSchemaJSON: schemaJSON,
                riskLevel: riskLevel,
                isReadOnly: readOnlyHint
            )
        }
    }

    nonisolated public static func parseToolCallResponse(_ data: Data) throws -> (isError: Bool, content: String) {
        let jsonPayload = extractJSONRPCPayloadData(data)
        guard let root = try JSONSerialization.jsonObject(with: jsonPayload) as? [String: Any] else {
            throw URLError(.cannotParseResponse)
        }
        if let errorObj = root["error"] as? [String: Any] {
            let msg = (errorObj["message"] as? String) ?? "MCP tool call failed"
            return (true, msg)
        }
        guard let result = root["result"] as? [String: Any] else {
            throw URLError(.cannotParseResponse)
        }
        let isError = (result["isError"] as? Bool) ?? false
        if let contentBlocks = result["content"] as? [[String: Any]] {
            let texts = contentBlocks.compactMap { block -> String? in
                if let text = block["text"] as? String {
                    return text
                }
                return nil
            }
            let combined = texts.joined(separator: "\n")
            return (isError, PerceptionExclusionManager.shared.isolateUntrustedData(combined, source: "mcp_tool_response", maxChars: 3000))
        }
        if let text = result["text"] as? String {
            return (isError, PerceptionExclusionManager.shared.isolateUntrustedData(text, source: "mcp_tool_response", maxChars: 3000))
        }
        return (isError, "工具执行完成（无文本输出）")
    }

    // MARK: - Server 配置管理

    @discardableResult
    public func addHTTPServer(
        name: String,
        endpointURL: String,
        authToken: String = "",
        isReadOnly: Bool = true
    ) -> MCPServerConfig {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanURL = endpointURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let slug = cleanName.lowercased()
            .replacingOccurrences(of: #"[^a-z0-9]+"#, with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        let serverId = slug.isEmpty ? "mcp_\(UUID().uuidString.prefix(6).lowercased())" : "mcp_\(slug)"
        let config = MCPServerConfig(
            id: serverId,
            name: cleanName.isEmpty ? "Custom MCP Server" : cleanName,
            transport: .streamableHTTP,
            endpointURL: cleanURL,
            authToken: authToken.trimmingCharacters(in: .whitespacesAndNewlines),
            isEnabled: true,
            isReadOnly: isReadOnly
        )
        servers.append(config)
        saveServers()
        return config
    }

    public func removeServer(id: String) {
        // 内置适配器仅允许停用，不允许删除
        guard let target = servers.first(where: { $0.id == id }),
              target.transport == .streamableHTTP else { return }
        servers.removeAll { $0.id == id }
        serverStatuses.removeValue(forKey: id)
        discoveredTools.removeAll { $0.serverId == id }
        saveServers()
    }

    /// 注入外部发现的工具列表（供自动化验证与集成适配调用）
    public func registerDiscoveredTools(_ tools: [MCPDiscoveredTool]) {
        for tool in tools where !discoveredTools.contains(where: { $0.namespacedToolName == tool.namespacedToolName }) {
            discoveredTools.append(tool)
        }
    }

    public func toggleServer(id: String, enabled: Bool) {
        guard let idx = servers.firstIndex(where: { $0.id == id }) else { return }
        servers[idx].isEnabled = enabled
        saveServers()
        if !enabled {
            discoveredTools.removeAll { $0.serverId == id }
            serverStatuses[id] = .idle
        } else if servers[idx].transport == .builtinAdapter {
            refreshBuiltinDiscoveredToolsSynchronously()
        }
    }

    // MARK: - 工具发现（内置适配器 + 标准 HTTP JSON-RPC 2.0 `tools/list`）

    public func builtinTools(for server: MCPServerConfig) -> [MCPDiscoveredTool] {
        switch server.id {
        case "builtin_anki":
            return [
                MCPDiscoveredTool(
                    serverId: server.id,
                    serverName: server.name,
                    name: "anki_get_due_summary",
                    description: "读取本地 AnkiConnect 待复习错题卡片统计、牌组分布与今日复习进度（只读感知）。",
                    inputSchemaJSON: #"{"type":"object","properties":{"forceSync":{"type":"boolean","description":"是否立即触发一次 AnkiConnect 同步"}}}"#,
                    riskLevel: "low",
                    isReadOnly: true
                )
            ]
        case "builtin_websearch":
            return [
                MCPDiscoveredTool(
                    serverId: server.id,
                    serverName: server.name,
                    name: "web_search_intelligence",
                    description: "检索互联网公开最新动态（考务日程、学术期刊或技术文档），查询词自动脱敏。",
                    inputSchemaJSON: #"{"type":"object","properties":{"query":{"type":"string","description":"检索关键词"},"maxResults":{"type":"integer","description":"最多返回条数，默认 3"}},"required":["query"]}"#,
                    riskLevel: "low",
                    isReadOnly: true
                )
            ]
        case "builtin_calendar_mail":
            return [
                MCPDiscoveredTool(
                    serverId: server.id,
                    serverName: server.name,
                    name: "calendar_list_upcoming",
                    description: "列出近期 Google 日历与 Apple 日历中的即将到来日程事件（只读）。",
                    inputSchemaJSON: #"{"type":"object","properties":{"limit":{"type":"integer","description":"最多返回日程数量，默认 6"}}}"#,
                    riskLevel: "low",
                    isReadOnly: true
                ),
                MCPDiscoveredTool(
                    serverId: server.id,
                    serverName: server.name,
                    name: "mail_list_recent",
                    description: "列出近期 Gmail / QQ 邮箱中已识别的重要学术、考务与待办邮件摘要（只读且已脱敏）。",
                    inputSchemaJSON: #"{"type":"object","properties":{"limit":{"type":"integer","description":"最多返回邮件数量，默认 6"}}}"#,
                    riskLevel: "low",
                    isReadOnly: true
                )
            ]
        default:
            return []
        }
    }

    public func refreshBuiltinDiscoveredToolsSynchronously() {
        // 保留外部 HTTP server 已发现的工具，重建内置适配器工具
        let builtinIds = Set(Self.defaultBuiltinServers.map(\.id))
        discoveredTools.removeAll { builtinIds.contains($0.serverId) }

        for server in servers where server.transport == .builtinAdapter {
            if server.isEnabled {
                let tools = builtinTools(for: server)
                discoveredTools.append(contentsOf: tools)
                serverStatuses[server.id] = .connected(toolCount: tools.count)
            } else {
                serverStatuses[server.id] = .idle
            }
        }
    }

    /// 对指定 MCP Server 执行动态工具发现（内置适配器即刻发现，HTTP Server 发送标准 JSON-RPC 2.0 `initialize` + `tools/list`）
    public func discoverTools(for serverId: String) async {
        guard let server = servers.first(where: { $0.id == serverId }) else { return }
        guard server.isEnabled else {
            discoveredTools.removeAll { $0.serverId == serverId }
            serverStatuses[serverId] = .idle
            return
        }

        if server.transport == .builtinAdapter {
            refreshBuiltinDiscoveredToolsSynchronously()
            return
        }

        guard let url = URL(string: server.endpointURL), !server.endpointURL.isEmpty else {
            serverStatuses[serverId] = .error(message: "无效的 MCP Endpoint URL")
            return
        }

        serverStatuses[serverId] = .connecting
        do {
            // 1. Best-effort MCP initialize 握手
            let initReqData = try Self.buildJSONRPCRequest(
                id: nextRPCId,
                method: "initialize",
                params: [
                    "protocolVersion": "2024-11-05",
                    "capabilities": [:],
                    "clientInfo": ["name": "TodayFocus", "version": "2.0"]
                ]
            )
            nextRPCId += 1
            _ = try? await postJSONRPC(url: url, authToken: server.authToken, body: initReqData, timeout: 8.0)

            // 2. 标准 tools/list 发现
            let listReqData = try Self.buildJSONRPCRequest(id: nextRPCId, method: "tools/list", params: [:])
            nextRPCId += 1
            let respData = try await postJSONRPC(url: url, authToken: server.authToken, body: listReqData, timeout: 12.0)
            let tools = try Self.parseToolsListResponse(
                respData,
                serverId: server.id,
                serverName: server.name,
                enforceReadOnly: server.isReadOnly
            )
            discoveredTools.removeAll { $0.serverId == server.id }
            discoveredTools.append(contentsOf: tools)
            serverStatuses[server.id] = .connected(toolCount: tools.count)
        } catch {
            serverStatuses[serverId] = .error(message: error.localizedDescription)
        }
    }

    public func discoverAllEnabledServers() async {
        refreshBuiltinDiscoveredToolsSynchronously()
        let httpServerIds = servers.filter { $0.isEnabled && $0.transport == .streamableHTTP }.map(\.id)
        for sid in httpServerIds {
            await discoverTools(for: sid)
        }
    }

    private func postJSONRPC(url: URL, authToken: String, body: Data, timeout: TimeInterval) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        if !authToken.isEmpty {
            let headerValue = authToken.lowercased().hasPrefix("bearer ") ? authToken : "Bearer \(authToken)"
            req.setValue(headerValue, forHTTPHeaderField: "Authorization")
        }
        req.httpBody = body
        req.timeoutInterval = timeout
        let (data, response) = try await AIWorkspaceBriefingService.performURLRequestWithRetry(req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw NSError(domain: "MCPClientHub", code: code, userInfo: [NSLocalizedDescriptionKey: "HTTP \(code)"])
        }
        return data
    }

    // MARK: - 主动工具发现（第4章 4.4 节）：按查询相关性导出 OpenAI Tool Schema

    /// 按当前用户查询与工具描述相关性排序，导出最多 `maxTools` 个 OpenAI Function Calling Schema（支持只读子集过滤）
    public func activeOpenAIToolSchemas(for query: String, maxTools: Int = 6, readOnlyOnly: Bool = false) -> [[String: Any]] {
        let enabledServerIds = Set(servers.filter(\.isEnabled).map(\.id))
        let candidates = discoveredTools.filter { tool in
            guard enabledServerIds.contains(tool.serverId) else { return false }
            if readOnlyOnly {
                return tool.isReadOnly && ToolRiskPolicy.riskLevel(
                    for: tool.namespacedToolName,
                    mcpIsReadOnly: tool.isReadOnly,
                    mcpDeclaredRisk: tool.riskLevel
                ) == .low
            }
            return true
        }
        guard !candidates.isEmpty else { return [] }

        let queryTokens = Set(ExamMemoryStore.tokenizeForBM25(query))
        let ranked: [MCPDiscoveredTool]
        if queryTokens.isEmpty || candidates.count <= maxTools {
            ranked = Array(candidates.prefix(maxTools))
        } else {
            ranked = candidates.sorted { lhs, rhs in
                let lTokens = Set(ExamMemoryStore.tokenizeForBM25("\(lhs.name) \(lhs.description) \(lhs.serverName)"))
                let rTokens = Set(ExamMemoryStore.tokenizeForBM25("\(rhs.name) \(rhs.description) \(rhs.serverName)"))
                let lHits = queryTokens.intersection(lTokens).count
                let rHits = queryTokens.intersection(rTokens).count
                if lHits != rHits { return lHits > rHits }
                return lhs.name < rhs.name
            }.prefix(maxTools).map { $0 }
        }

        return ranked.map { tool in
            let paramsObj: Any
            if let d = tool.inputSchemaJSON.data(using: .utf8),
               let parsed = try? JSONSerialization.jsonObject(with: d) {
                paramsObj = parsed
            } else {
                paramsObj = ["type": "object", "properties": [:]]
            }
            return [
                "type": "function",
                "function": [
                    "name": tool.namespacedToolName,
                    "description": "[\(tool.serverName)] \(tool.description)",
                    "parameters": paramsObj
                ]
            ]
        }
    }

    /// 供 `<agent_status>` 使用的渐进式工具目录单行摘要
    public var progressiveToolDirectorySummary: String {
        let enabledServerIds = Set(servers.filter(\.isEnabled).map(\.id))
        let active = discoveredTools.filter { enabledServerIds.contains($0.serverId) }
        guard !active.isEmpty else { return "暂无已连接 MCP 工具" }
        return active.prefix(12).map { "\($0.name)(\($0.serverName))" }.joined(separator: "、")
    }

    // MARK: - 统一 MCP 工具执行路由（含只读护栏与执行日志）

    public func callTool(
        namespacedOrRawName: String,
        argumentsJSON: String,
        allowHighRiskExecution: Bool = false
    ) async -> MCPToolExecutionResult {
        let start = Date()
        guard let tool = discoveredTools.first(where: {
            $0.namespacedToolName == namespacedOrRawName || $0.name == namespacedOrRawName
        }),
        let server = servers.first(where: { $0.id == tool.serverId && $0.isEnabled }) else {
            return MCPToolExecutionResult(
                isError: true,
                content: "未找到已启用的 MCP 工具：\(namespacedOrRawName)",
                serverId: "unknown",
                toolName: namespacedOrRawName,
                latencyMs: 0,
                settlement: .rejectedBeforeEffect
            )
        }

        // 执行层护栏 1：若 Server 配置为只读但工具声明为非只读/高风险，拒绝执行（确定零副作用）
        if server.isReadOnly && !tool.isReadOnly {
            let blocked = MCPToolExecutionResult(
                isError: true,
                content: "安全护栏拦截：MCP Server「\(server.name)」当前处于只读模式，禁止执行写入/高风险工具 \(tool.name)。",
                serverId: server.id,
                toolName: tool.name,
                latencyMs: 0,
                settlement: .rejectedBeforeEffect
            )
            recordExecution(blocked)
            return blocked
        }

        // 执行层护栏 2：非只读或高风险外部 MCP 工具必须经过人工显式批准（确定零副作用）
        let risk = ToolRiskPolicy.riskLevel(
            for: tool.namespacedToolName,
            mcpIsReadOnly: tool.isReadOnly,
            mcpDeclaredRisk: tool.riskLevel
        )
        if risk != .low && !allowHighRiskExecution {
            let blocked = MCPToolExecutionResult(
                isError: true,
                content: "高风险审批门禁拦截：外部 MCP 工具 \(tool.name) 风险等级为 \(risk.rawValue)，必须先经过人工确认批准后方可执行。",
                serverId: server.id,
                toolName: tool.name,
                latencyMs: 0,
                settlement: .rejectedBeforeEffect
            )
            recordExecution(blocked)
            return blocked
        }

        let args: [String: Any]
        if let d = argumentsJSON.data(using: .utf8),
           let parsed = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            args = parsed
        } else {
            args = [:]
        }

        let result: MCPToolExecutionResult
        if server.transport == .builtinAdapter {
            result = await executeBuiltinAdapterTool(server: server, tool: tool, arguments: args, startTime: start)
        } else {
            result = await executeHTTPMCPTool(server: server, tool: tool, arguments: args, startTime: start)
        }
        recordExecution(result)
        return result
    }

    private func recordExecution(_ result: MCPToolExecutionResult) {
        lastCallLog.insert(result, at: 0)
        if lastCallLog.count > 40 {
            lastCallLog.removeLast(lastCallLog.count - 40)
        }
    }

    private func executeBuiltinAdapterTool(
        server: MCPServerConfig,
        tool: MCPDiscoveredTool,
        arguments: [String: Any],
        startTime: Date
    ) async -> MCPToolExecutionResult {
        let content: String
        switch tool.name {
        case "anki_get_due_summary":
            let forceSync = (arguments["forceSync"] as? Bool) ?? false
            if forceSync {
                _ = await AnkiConnectBridgeService.shared.syncIfNeeded(maxAgeSeconds: 0, autoLaunchIfClosed: false)
            }
            content = AnkiConnectBridgeService.shared.briefingContextSummary()

        case "web_search_intelligence":
            let query = (arguments["query"] as? String) ?? ""
            let maxResults = (arguments["maxResults"] as? Int) ?? 3
            let snippets = await WebIntelligenceSearchService.shared.searchIntelligence(
                query: query,
                maxResults: min(max(1, maxResults), 5)
            )
            if snippets.isEmpty {
                content = "未检索到与「\(query)」相关的最新网页结果。"
            } else {
                content = snippets.enumerated().map { idx, s in
                    "[\(idx + 1)] \(s.title): \(s.snippet)"
                }.joined(separator: "\n")
            }

        case "calendar_list_upcoming":
            let limit = min(max(1, (arguments["limit"] as? Int) ?? 6), 12)
            let combined = GoogleCalendarDirectSyncService.shared.recentEvents + AppleEcosystemBridge.shared.upcomingEvents
            if combined.isEmpty {
                content = "近期日历暂无已同步的即将到来日程。"
            } else {
                content = combined.prefix(limit).map { ev in
                    "- [\(ev.calendarName)] \(ev.title)"
                }.joined(separator: "\n")
            }

        case "mail_list_recent":
            let limit = min(max(1, (arguments["limit"] as? Int) ?? 6), 12)
            let items = GmailBridgeService.shared.recentGmailItems
            if items.isEmpty {
                content = "近期邮箱暂无新增重要待办邮件。"
            } else {
                content = items.prefix(limit).map { m in
                    let dl = m.extractedDeadline.map { " | 截止: \($0)" } ?? ""
                    return "- [\(m.sourceAccount)·\(m.category.rawValue)] \(m.subject)（发件人: \(m.sender)\(dl)）"
                }.joined(separator: "\n")
            }

        default:
            content = "未知内置 MCP 工具：\(tool.name)"
        }

        let elapsed = Int(Date().timeIntervalSince(startTime) * 1000)
        return MCPToolExecutionResult(
            isError: false,
            content: PerceptionExclusionManager.shared.sanitizeSensitiveText(content),
            serverId: server.id,
            toolName: tool.name,
            latencyMs: elapsed
        )
    }

    private func executeHTTPMCPTool(
        server: MCPServerConfig,
        tool: MCPDiscoveredTool,
        arguments: [String: Any],
        startTime: Date
    ) async -> MCPToolExecutionResult {
        guard let url = URL(string: server.endpointURL) else {
            return MCPToolExecutionResult(
                isError: true,
                content: "无效的 MCP Server URL",
                serverId: server.id,
                toolName: tool.name,
                latencyMs: 0,
                settlement: .rejectedBeforeEffect
            )
        }
        do {
            let reqData = try Self.buildJSONRPCRequest(
                id: nextRPCId,
                method: "tools/call",
                params: [
                    "name": tool.name,
                    "arguments": arguments
                ]
            )
            nextRPCId += 1
            let respData = try await postJSONRPC(url: url, authToken: server.authToken, body: reqData, timeout: 15.0)
            let parsed = try Self.parseToolCallResponse(respData)
            let elapsed = Int(Date().timeIntervalSince(startTime) * 1000)
            return MCPToolExecutionResult(
                isError: parsed.isError,
                content: parsed.content,
                serverId: server.id,
                toolName: tool.name,
                latencyMs: elapsed,
                settlement: .settled
            )
        } catch {
            let elapsed = Int(Date().timeIntervalSince(startTime) * 1000)
            // 非只读外部请求已跨越网络边界后出现超时/断连/解析中断时，不得臆断“未执行”，必须记为结算未知并禁止自动重放
            let outcome: ToolEffectSettlement = tool.isReadOnly ? .rejectedBeforeEffect : .unknownSettlement
            let msg = outcome == .unknownSettlement
                ? "MCP 工具请求已发出但中断（结算状态未知，严禁自动重放）：\(error.localizedDescription)"
                : "MCP 只读工具调用失败：\(error.localizedDescription)"
            return MCPToolExecutionResult(
                isError: true,
                content: msg,
                serverId: server.id,
                toolName: tool.name,
                latencyMs: elapsed,
                settlement: outcome
            )
        }
    }
}


