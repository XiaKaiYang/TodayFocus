import Foundation
import Combine
#if os(macOS)
import AppKit
#endif

/// 牌组精细统计模型
public struct AnkiDeckStat: Identifiable, Equatable {
    public var id: String { name }
    public let name: String
    public let totalCards: Int
    public let dueCards: Int
    public let newCards: Int

    public init(name: String, totalCards: Int, dueCards: Int, newCards: Int) {
        self.name = name
        self.totalCards = totalCards
        self.dueCards = dueCards
        self.newCards = newCards
    }
}

/// AnkiConnect 本地 API 桥接服务
/// 官方插件代码：2055492159，默认端口 8765
@MainActor
public final class AnkiConnectBridgeService: ObservableObject {
    public static let shared = AnkiConnectBridgeService()

    @Published public private(set) var isConnected: Bool = false
    @Published public private(set) var version: Int = 0
    @Published public private(set) var deckNames: [String] = []
    @Published public private(set) var deckStats: [AnkiDeckStat] = []
    @Published public private(set) var totalCardCount: Int = 0
    @Published public private(set) var dueCardCount: Int = 0
    @Published public private(set) var reviewedTodayCount: Int = 0
    @Published public private(set) var dueCardSnippets: [String] = []
    @Published public private(set) var lastSyncDate: Date? = nil
    @Published public private(set) var lastErrorMessage: String? = nil
    @Published public private(set) var isSyncing: Bool = false

    private var heartbeatTimer: Timer? = nil
    #if os(macOS)
    private var appActiveObserver: Any? = nil
    #endif

    public var hostURLString: String {
        get {
            UserDefaults.standard.string(forKey: "TodayFocus.AnkiConnect.Host") ?? "http://127.0.0.1:8765"
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "TodayFocus.AnkiConnect.Host")
        }
    }

    private init() {
        Task {
            _ = await testAndSync()
        }
        setupAutoHeartbeat()
    }

    private func setupAutoHeartbeat() {
        // 定期心跳探测（每 25 秒自动检查与同步一次，若用户中途打开 Anki 立即自动连通）
        heartbeatTimer?.invalidate()
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 25.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                _ = await self?.syncIfNeeded(maxAgeSeconds: 20)
            }
        }

        #if os(macOS)
        appActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                _ = await self?.syncIfNeeded(maxAgeSeconds: 10)
            }
        }
        #endif
    }

    /// 发起 AnkiConnect JSON-RPC 请求，支持 127.0.0.1 与 localhost 自动双回退
    public func invoke(action: String, params: [String: Any]? = nil) async throws -> Any? {
        let primaryHost = hostURLString
        let fallbackHost = primaryHost.contains("127.0.0.1")
            ? primaryHost.replacingOccurrences(of: "127.0.0.1", with: "localhost")
            : "http://127.0.0.1:8765"

        do {
            return try await executeSingleRPC(action: action, params: params, host: primaryHost)
        } catch {
            if fallbackHost != primaryHost {
                return try await executeSingleRPC(action: action, params: params, host: fallbackHost)
            }
            throw error
        }
    }

    private func executeSingleRPC(action: String, params: [String: Any]?, host: String) async throws -> Any? {
        guard let url = URL(string: host) else {
            throw NSError(domain: "AnkiConnect", code: 400, userInfo: [NSLocalizedDescriptionKey: "无效的 AnkiConnect 地址: \(host)"])
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 3.5

        var payload: [String: Any] = [
            "action": action,
            "version": 6
        ]
        if let params = params {
            payload["params"] = params
        }

        let requestData = try JSONSerialization.data(withJSONObject: payload)
        request.httpBody = requestData

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw NSError(domain: "AnkiConnect", code: 500, userInfo: [NSLocalizedDescriptionKey: "AnkiConnect HTTP 状态码异常"])
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "AnkiConnect", code: 501, userInfo: [NSLocalizedDescriptionKey: "返回数据不是有效 JSON"])
        }

        if let error = json["error"] as? String, !error.isEmpty {
            throw NSError(domain: "AnkiConnect", code: 502, userInfo: [NSLocalizedDescriptionKey: error])
        }

        return json["result"]
    }

    /// 测试连接并同步牌组与卡片概览、详细牌组统计与今日待复习错题切片
    public func testAndSync() async -> (success: Bool, message: String) {
        guard !isSyncing else { return (isConnected, "同步进行中...") }
        isSyncing = true
        defer { isSyncing = false }

        do {
            guard let verResult = try await invoke(action: "version") as? Int else {
                throw NSError(domain: "AnkiConnect", code: 503, userInfo: [NSLocalizedDescriptionKey: "未能获取 AnkiConnect 版本号"])
            }
            self.version = verResult

            let decks = (try? await invoke(action: "deckNames")) as? [String] ?? []
            self.deckNames = decks

            let totalCards = (try? await invoke(action: "findCards", params: ["query": ""])) as? [Any] ?? []
            self.totalCardCount = totalCards.count

            let dueCardIDs = (try? await invoke(action: "findCards", params: ["query": "is:due"])) as? [Int] ?? []
            self.dueCardCount = dueCardIDs.count

            let reviewedCards = (try? await invoke(action: "findCards", params: ["query": "rated:1"])) as? [Any] ?? []
            self.reviewedTodayCount = reviewedCards.count

            // 1. 同步各核心牌组的精细统计
            var statsList: [AnkiDeckStat] = []
            for d in decks where d != "Default" && d != "默认" && d != "临时预览" {
                let deckDue = (try? await invoke(action: "findCards", params: ["query": "deck:\"\(d)\" is:due"])) as? [Any] ?? []
                let deckTotal = (try? await invoke(action: "findCards", params: ["query": "deck:\"\(d)\""])) as? [Any] ?? []
                let deckNew = (try? await invoke(action: "findCards", params: ["query": "deck:\"\(d)\" is:new"])) as? [Any] ?? []
                if !deckTotal.isEmpty {
                    statsList.append(AnkiDeckStat(
                        name: d,
                        totalCards: deckTotal.count,
                        dueCards: deckDue.count,
                        newCards: deckNew.count
                    ))
                }
            }
            self.deckStats = statsList.sorted { ($0.dueCards, $0.totalCards) > ($1.dueCards, $1.totalCards) }

            // 2. 提取今日待复习错题具体切片（供参谋与早晚报提炼具体题目，不再仅仅展示冷冰冰的数字）
            var snippets: [String] = []
            if !dueCardIDs.isEmpty {
                let sampleIDs = Array(dueCardIDs.prefix(5))
                if let cardsInfo = (try? await invoke(action: "cardsInfo", params: ["cards": sampleIDs])) as? [[String: Any]] {
                    for card in cardsInfo {
                        let deckName = (card["deckName"] as? String) ?? "未分类"
                        let fields = (card["fields"] as? [String: [String: Any]]) ?? [:]
                        let rawSummary = (fields["Summary"]?["value"] as? String) ?? ""
                        let rawFront = (fields["Front"]?["value"] as? String) ?? ""
                        let rawMaterial = (fields["Material"]?["value"] as? String) ?? ""

                        var snippet = ""
                        if !rawSummary.isEmpty {
                            snippet = Self.stripHTMLTags(rawSummary)
                        } else if !rawFront.isEmpty {
                            snippet = Self.stripHTMLTags(rawFront)
                        } else if !rawMaterial.isEmpty {
                            snippet = Self.stripHTMLTags(rawMaterial)
                        }

                        if !snippet.isEmpty {
                            let cleanSnippet = String(snippet.prefix(70))
                            snippets.append("• [\(deckName)] \(cleanSnippet)")
                        }
                    }
                }
            }
            self.dueCardSnippets = snippets

            self.isConnected = true
            self.lastSyncDate = Date()
            self.lastErrorMessage = nil

            let summary = "连接成功（AnkiConnect v\(verResult)）！检测到 \(decks.count) 个牌组，共 \(totalCards.count) 张卡片，今日待复习 \(dueCardIDs.count) 张，今日已复习 \(reviewedCards.count) 张。"
            return (true, summary)
        } catch {
            self.isConnected = false
            self.lastErrorMessage = error.localizedDescription
            return (false, "无法连接到 AnkiConnect (\(hostURLString))。请确保 Anki 已在后台运行，且已安装 AnkiConnect 插件（代码 2055492159）。错误: \(error.localizedDescription)")
        }
    }

    /// 检查并在 Anki 未运行或未连通时自动唤醒后台启动 Anki
    @discardableResult
    public func launchAnkiIfNeeded() async -> Bool {
        #if os(macOS)
        let isRunning = NSWorkspace.shared.runningApplications.contains { app in
            app.bundleIdentifier == "net.ankiweb.dtop" || (app.localizedName?.lowercased().contains("anki") ?? false)
        }

        if !isRunning {
            let ankiURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "net.ankiweb.dtop")
                ?? URL(fileURLWithPath: "/Applications/Anki.app")

            if FileManager.default.fileExists(atPath: ankiURL.path) {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = false // 静默后台拉起，不抢夺当前焦点
                config.addsToRecentItems = false

                do {
                    _ = try await NSWorkspace.shared.openApplication(at: ankiURL, configuration: config)
                    print("[AnkiConnectBridgeService] 扫描检测到 Anki 未启动，已自动在后台唤醒，等待 AnkiConnect 端口就绪...")

                    // 轮询等待 AnkiConnect 插件服务（8765 端口）启动完成（最多 6 秒，每次 0.5s）
                    for _ in 0..<12 {
                        try? await Task.sleep(nanoseconds: 500_000_000)
                        let res = await testAndSync()
                        if res.success {
                            print("[AnkiConnectBridgeService] Anki 自动启动并完成数据同步！")
                            return true
                        }
                    }
                } catch {
                    print("[AnkiConnectBridgeService] 自动启动 Anki 失败: \(error.localizedDescription)")
                }
            }
        } else if !isConnected {
            // 已在后台运行但尚未同步，立刻发起一次连接尝试
            let res = await testAndSync()
            return res.success
        }
        #endif
        return isConnected
    }

    /// 若未连接或数据超过指定时长，自动发起同步；可配置在未开启时自动后台唤醒
    @discardableResult
    public func syncIfNeeded(maxAgeSeconds: TimeInterval = 30, autoLaunchIfClosed: Bool = false) async -> Bool {
        if isConnected, let last = lastSyncDate, Date().timeIntervalSince(last) < maxAgeSeconds {
            return true
        }
        if autoLaunchIfClosed && !isConnected {
            _ = await launchAnkiIfNeeded()
            if isConnected { return true }
        }
        let res = await testAndSync()
        if !res.success && autoLaunchIfClosed {
            _ = await launchAnkiIfNeeded()
        }
        return res.success
    }

    /// 获取供每日晨晚报与参谋 LLM 使用的高密度上下文摘要
    public func briefingContextSummary() -> String {
        guard isConnected else {
            return "Anki 备考与错题：当前未探测到后台 Anki 运行或尚未连接。状态：若已打开 Anki，系统会在几秒内心跳自动识别（或在生态中心点击 Anki 测试连通）。"
        }

        var text = "Anki 备考与错题状态：已直连本地 AnkiConnect (v\(version))！\n"
        text += "- 牌组总览：共 \(deckNames.count) 个牌组、\(totalCardCount) 张卡片。\n"

        if !deckStats.isEmpty {
            let deckSummaryList = deckStats.prefix(6).map { stat in
                if stat.dueCards > 0 {
                    return "\(stat.name) (\(stat.totalCards)卡 · 待复习 \(stat.dueCards)卡)"
                } else {
                    return "\(stat.name) (\(stat.totalCards)卡)"
                }
            }.joined(separator: "、")
            text += "- 重点备考牌组分布：\(deckSummaryList)。\n"
        }

        text += "- 今日复习概况：待复习卡片 \(dueCardCount) 张，今日已复习学完 \(reviewedTodayCount) 张。\n"

        if !dueCardSnippets.isEmpty {
            text += "- 今日待攻坚错题切片（可精准向用户报告）：\n"
            for snip in dueCardSnippets.prefix(3) {
                text += "  \(snip)\n"
            }
        }

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripHTMLTags(_ str: String) -> String {
        str.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
