import Foundation
import Combine
#if os(macOS)
import AppKit
import ApplicationServices
import ScreenCaptureKit
import Vision
#endif

/// 微信监听到的单条消息模型
public struct WeChatObservedMessage: Identifiable, Sendable, Codable {
    public let id: UUID
    public let chatTitle: String
    public let text: String
    public let timestamp: Date

    public init(id: UUID = UUID(), chatTitle: String, text: String, timestamp: Date = Date()) {
        self.id = id
        self.chatTitle = chatTitle
        self.text = text
        self.timestamp = timestamp
    }
}

/// 一次微信窗口捕获尝试（诊断用，仅环境变量开启时落盘）
private struct WeChatCaptureAttempt {
    let windowWidth: CGFloat
    let windowHeight: CGFloat
    let windowTitle: String?
    let result: WeChatCaptureResult
    let observations: [WeChatOCRObservation]
}

/// 微信本地连接、聊天感知与离线解密服务
@MainActor
public final class WeChatBridgeService: ObservableObject {
    public static let shared = WeChatBridgeService()

    /// 持久化 key（保持与旧版本兼容）
    private enum StorageKey {
        static let recentMessages = "TodayFocus.WeChat.RecentCapturedMessages"
        static let lastContact = "TodayFocus.WeChat.LastCapturedContact"
        static let monitoringEnabled = "TodayFocus.WeChat.MonitoringEnabled"
        static let savedKeyHex = "TodayFocus.WeChat.SavedKeyHex"
    }

    /// 可信聊天快照的最大有效期：超过一天的历史会话不再生成今日待办
    private static let snapshotMaxAge: TimeInterval = 24 * 60 * 60

    @Published public private(set) var isInstalled: Bool = false
    @Published public private(set) var appPath: String = ""
    @Published public private(set) var detectedUserAccount: String? = nil
    @Published public private(set) var messageDbSizeMB: Double = 0.0
    @Published public private(set) var lastDbModified: Date? = nil

    // 全自动无感智能感知状态 (ScreenCaptureKit + Neural Engine OCR)
    @Published public private(set) var isScreenCaptureGranted: Bool = false
    @Published public private(set) var isAccessibilityGranted: Bool = false
    @Published public var isMonitoringEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isMonitoringEnabled, forKey: StorageKey.monitoringEnabled)
            if isMonitoringEnabled {
                startMonitoring()
            } else {
                stopMonitoring()
            }
        }
    }
    @Published public private(set) var lastCapturedContact: String? = nil
    @Published public private(set) var recentCapturedMessages: [WeChatObservedMessage] = []
    /// 最近一次窗口 OCR 的判定结果（诊断用；非聊天界面不会覆盖可信快照）
    @Published public private(set) var lastCaptureResult: WeChatCaptureResult? = nil

    // SQLCipher 离线解密状态
    @Published public var savedRawKeyHex: String {
        didSet {
            UserDefaults.standard.set(savedRawKeyHex, forKey: StorageKey.savedKeyHex)
        }
    }
    @Published public private(set) var isDecryptedDbAvailable: Bool = false
    @Published public private(set) var decryptedDbPath: String? = nil

    /// 最近一次「可信聊天」快照；非聊天界面（公众号文章/通讯录/设置等）不会写入这里
    private var validatedSnapshot: WeChatChatSnapshot? = nil

    private var monitorTimer: AnyCancellable?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var tickCounter: Int = 0

    private init() {
        if UserDefaults.standard.object(forKey: StorageKey.monitoringEnabled) == nil {
            self.isMonitoringEnabled = true
        } else {
            self.isMonitoringEnabled = UserDefaults.standard.bool(forKey: StorageKey.monitoringEnabled)
        }
        self.savedRawKeyHex = UserDefaults.standard.string(forKey: StorageKey.savedKeyHex) ?? ""
        loadPersistedCapture()
        checkPermissions()
        detectWeChatEnvironment()

        if isMonitoringEnabled {
            startMonitoring()
            Task { @MainActor in
                _ = await self.captureActiveWeChatContextAsync()
            }
        }
    }

    /// 读取历史捕获并做可信度校验。
    /// 旧版本会把「公众号文章正文 / UI 噪点」当成聊天消息持久化，这里在启动时直接清空，
    /// 避免脏数据再次生成「微信待办」卡片。
    private func loadPersistedCapture() {
        guard let data = UserDefaults.standard.data(forKey: StorageKey.recentMessages),
              let loaded = try? JSONDecoder().decode([WeChatObservedMessage].self, from: data),
              !loaded.isEmpty else {
            return
        }
        let loadedContact = UserDefaults.standard.string(forKey: StorageKey.lastContact)
        guard let validated = WeChatCaptureSanitizer.validatePersistedCapture(
            contact: loadedContact,
            messages: loaded.map(\.text)
        ) else {
            self.recentCapturedMessages = []
            self.lastCapturedContact = nil
            self.validatedSnapshot = nil
            UserDefaults.standard.removeObject(forKey: StorageKey.recentMessages)
            UserDefaults.standard.removeObject(forKey: StorageKey.lastContact)
            return
        }
        let latestTimestamp = loaded.map(\.timestamp).max() ?? Date()
        self.lastCapturedContact = validated.contact
        self.recentCapturedMessages = validated.messages.map {
            WeChatObservedMessage(chatTitle: validated.contact, text: $0, timestamp: latestTimestamp)
        }
        self.validatedSnapshot = WeChatChatSnapshot(
            contact: validated.contact,
            messages: validated.messages,
            capturedAt: latestTimestamp
        )
    }

    /// 当前可用于生成「微信待办」卡片的可信会话快照；没有可信聊天内容时为 nil。
    /// 卡片生成侧必须以此为准，禁止直接消费原始 OCR 行。
    public var usableChatSnapshot: WeChatChatSnapshot? {
        guard let snapshot = validatedSnapshot else { return nil }
        guard Date().timeIntervalSince(snapshot.capturedAt) <= Self.snapshotMaxAge else { return nil }
        guard snapshot.messages.count >= 2 else { return nil }
        return snapshot
    }

    public func checkPermissions() {
        #if os(macOS)
        self.isAccessibilityGranted = AXIsProcessTrusted()
        self.isScreenCaptureGranted = CGPreflightScreenCaptureAccess()
        #else
        self.isAccessibilityGranted = false
        self.isScreenCaptureGranted = false
        #endif
    }

    public func requestAccessibilityPermission() {
        #if os(macOS)
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        checkPermissions()
        #endif
    }

    public func requestScreenCapturePermission() {
        #if os(macOS)
        VisionTextRecognizer.requestScreenCapturePermission()
        checkPermissions()
        #endif
    }

    public func checkAccessibilityStatus() {
        checkPermissions()
    }

    public func detectWeChatEnvironment() {
        let fileManager = FileManager.default
        let appUrl = URL(fileURLWithPath: "/Applications/WeChat.app")
        self.isInstalled = fileManager.fileExists(atPath: appUrl.path)
        self.appPath = appUrl.path

        let xwechatFilesPath = ("~/Library/Containers/com.tencent.xinWeChat/Data/Documents/xwechat_files" as NSString).expandingTildeInPath
        if let contents = try? fileManager.contentsOfDirectory(atPath: xwechatFilesPath) {
            let userDirs = contents.filter { $0.hasPrefix("wxid_") || ($0.count > 10 && $0 != "all_users" && $0 != "Backup") }
            if let primaryUser = userDirs.first {
                self.detectedUserAccount = primaryUser
                let msgDbPath = "\(xwechatFilesPath)/\(primaryUser)/db_storage/message/message_0.db"
                if let attrs = try? fileManager.attributesOfItem(atPath: msgDbPath) {
                    if let size = attrs[.size] as? UInt64 {
                        self.messageDbSizeMB = Double(size) / (1024.0 * 1024.0)
                    }
                    self.lastDbModified = attrs[.modificationDate] as? Date
                }
            }
        }

        let outDb = ("~/Documents/TodayFocus/message_decrypted.sqlite" as NSString).expandingTildeInPath
        self.isDecryptedDbAvailable = fileManager.fileExists(atPath: outDb)
        if isDecryptedDbAvailable {
            self.decryptedDbPath = outDb
        }
    }

    // MARK: - 全自动窗口级智能感知 (ScreenCaptureKit + Apple Vision Neural Engine)

    /// 截取微信窗口 → OCR → 版面分析。
    /// 只有识别为「真实聊天会话」时才写入待办数据；公众号文章 / 通讯录 / 设置等界面一律跳过，
    /// 从而避免把文章正文、搜索框、按钮文字写成「微信待办」。
    @discardableResult
    public func captureActiveWeChatContextAsync() async -> (success: Bool, message: String) {
        #if os(macOS)
        checkPermissions()
        guard isScreenCaptureGranted else {
            return (false, "当前未开启屏幕录制权限，无法执行微信窗口截图感知。可在设置中按需开启。")
        }

        do {
            var content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            var wechatApp = content.applications.first(where: { $0.bundleIdentifier == "com.tencent.xinWeChat" })
            if wechatApp == nil {
                content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
                wechatApp = content.applications.first(where: { $0.bundleIdentifier == "com.tencent.xinWeChat" })
            }
            guard let targetApp = wechatApp else {
                return (false, "微信尚未在后台运行，请先登录并启动微信。")
            }

            var candidateWindows = content.windows.filter {
                $0.owningApplication?.processID == targetApp.processID &&
                $0.frame.width > 350 &&
                $0.frame.height > 250
            }
            if candidateWindows.isEmpty {
                let allContent = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
                candidateWindows = allContent.windows.filter {
                    $0.owningApplication?.processID == targetApp.processID &&
                    $0.frame.width > 350 &&
                    $0.frame.height > 250
                }
            }

            // 微信可能同时开着「主聊天窗口」和独立的「消息阅读 / 公众号文章」窗口。
            // 按面积从大到小逐个尝试，只有识别出可信聊天会话才采用；文章窗口一律跳过。
            let orderedWindows = candidateWindows.sorted {
                ($0.frame.width * $0.frame.height) > ($1.frame.width * $1.frame.height)
            }
            guard !orderedWindows.isEmpty else {
                return (false, "未能定位到微信主聊天窗口（窗口可能已关闭或完全最小化）。")
            }

            var attempts: [WeChatCaptureAttempt] = []
            var chatResult: (contact: String, messages: [String])? = nil
            var lastNonChatResult: WeChatCaptureResult? = nil

            for targetWin in orderedWindows.prefix(3) {
                let windowSize = CGSize(width: targetWin.frame.width, height: targetWin.frame.height)
                do {
                    let filter = SCContentFilter(desktopIndependentWindow: targetWin)
                    let config = SCStreamConfiguration()
                    config.width = Int(targetWin.frame.width)
                    config.height = Int(targetWin.frame.height)
                    config.showsCursor = false

                    let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                    // 带归一化坐标的逐行 OCR：用于区分「聊天面板 / 文章正文 / UI 外壳」
                    let recognized = await VisionTextRecognizer.recognizeLines(from: image, maxLines: 800)
                    let observations = recognized.map {
                        WeChatOCRObservation(text: $0.text, boundingBox: $0.boundingBox, confidence: $0.confidence)
                    }
                    let result = WeChatCaptureSanitizer.analyze(observations: observations, windowSize: windowSize)
                    attempts.append(
                        WeChatCaptureAttempt(
                            windowWidth: windowSize.width,
                            windowHeight: windowSize.height,
                            windowTitle: targetWin.title,
                            result: result,
                            observations: observations
                        )
                    )
                    if result.kind == .chatting, let contact = result.contact, result.messages.count >= 2 {
                        chatResult = (contact, result.messages)
                        self.lastCaptureResult = result
                        break
                    }
                    if lastNonChatResult == nil {
                        lastNonChatResult = result
                        self.lastCaptureResult = result
                    }
                } catch {
                    attempts.append(
                        WeChatCaptureAttempt(
                            windowWidth: windowSize.width,
                            windowHeight: windowSize.height,
                            windowTitle: targetWin.title,
                            result: WeChatCaptureResult(kind: .empty, contact: nil, messages: [], reason: "窗口截图失败: \(error.localizedDescription)"),
                            observations: []
                        )
                    )
                    continue
                }
            }

            self.writeDiagnosticDumpIfNeeded(attempts: attempts, chosenChat: chatResult != nil)

            if let chat = chatResult {
                let contact = chat.contact
                self.lastCapturedContact = contact
                self.recentCapturedMessages = chat.messages.map {
                    WeChatObservedMessage(chatTitle: contact, text: $0, timestamp: Date())
                }
                self.validatedSnapshot = WeChatChatSnapshot(contact: contact, messages: chat.messages, capturedAt: Date())
                if let data = try? JSONEncoder().encode(self.recentCapturedMessages) {
                    UserDefaults.standard.set(data, forKey: StorageKey.recentMessages)
                }
                UserDefaults.standard.set(contact, forKey: StorageKey.lastContact)
                return (true, "已自动感知会话「\(contact)」，提炼出 \(chat.messages.count) 条有效沟通要点！")
            }

            // 关键：非聊天界面绝不写入待办，保留上一次可信捕获，避免脏卡片
            let reason = lastNonChatResult?.reason ?? "未识别到可用窗口"
            return (false, "当前微信界面不是可用的聊天会话（\(reason)），已跳过本次感知。")
        } catch {
            return (false, "自动感知失败: \(error.localizedDescription)")
        }
        #else
        return (false, "当前系统不支持 ScreenCaptureKit")
        #endif
    }

    public func captureActiveWeChatContext() -> (success: Bool, message: String) {
        Task { @MainActor in
            _ = await self.captureActiveWeChatContextAsync()
        }
        if let snapshot = usableChatSnapshot {
            return (true, "已自动感知会话「\(snapshot.contact)」，共 \(snapshot.messages.count) 条可信对话。")
        }
        if let result = lastCaptureResult, result.kind != .chatting {
            return (false, "当前微信界面不是聊天会话（\(result.reason)），已跳过感知。")
        }
        return (true, "正在后台静默感知微信会话内容...")
    }

    public func startMonitoring() {
        stopMonitoring()

        #if os(macOS)
        // 1. 瞬时事件驱动：微信切入前台瞬时感知（延迟 0.8s 等待窗口绘制就绪）
        let activateObs = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == "com.tencent.xinWeChat" else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                Task { @MainActor in
                    _ = await self?.captureActiveWeChatContextAsync()
                }
            }
        }
        workspaceObservers.append(activateObs)

        // 2. 关键退出瞬时捕获：微信退入后台或用户切走的一瞬间（0 延迟截获对话终态！）
        // 即使微信只打开聊了 2 秒钟就关掉或切走，切出的瞬间绝对 100% 完整捕获！
        let deactivateObs = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didDeactivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == "com.tencent.xinWeChat" else { return }
            Task { @MainActor in
                _ = await self?.captureActiveWeChatContextAsync()
            }
        }
        workspaceObservers.append(deactivateObs)
        #endif

        // 3. 动态自适应频率：在前台聊天时以 3.5s 紧凑频率感知，退到后台时每 21 秒轻量心跳
        monitorTimer = Timer.publish(every: 3.5, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self = self else { return }
                #if os(macOS)
                let isWeChatFront = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.tencent.xinWeChat"
                self.tickCounter += 1
                if isWeChatFront || (self.tickCounter % 6 == 0) {
                    Task { @MainActor in
                        _ = await self.captureActiveWeChatContextAsync()
                    }
                }
                #endif
            }
    }

    public func stopMonitoring() {
        monitorTimer?.cancel()
        monitorTimer = nil
        #if os(macOS)
        for obs in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        workspaceObservers.removeAll()
        #endif
    }

    // MARK: - 诊断：OCR 原始 dump

    /// 仅当以环境变量 TODAYFOCUS_WECHAT_OCR_DUMP=1 启动时，把各候选窗口的 OCR（含 bbox）与判定结果落盘，
    /// 用于排查「公众号文章被误当成待办」类问题。正常使用不产生任何文件。
    private func writeDiagnosticDumpIfNeeded(attempts: [WeChatCaptureAttempt], chosenChat: Bool) {
        guard ProcessInfo.processInfo.environment["TODAYFOCUS_WECHAT_OCR_DUMP"] == "1" else { return }
        guard !attempts.isEmpty else { return }

        func encodedAttempt(_ attempt: WeChatCaptureAttempt) -> [String: Any] {
            let linePayload: [[String: Any]] = attempt.observations.map { obs in
                [
                    "text": obs.text,
                    "x": obs.boundingBox.minX,
                    "y": obs.boundingBox.minY,
                    "w": obs.boundingBox.width,
                    "h": obs.boundingBox.height,
                    "confidence": obs.confidence
                ]
            }
            return [
                "windowWidth": attempt.windowWidth,
                "windowHeight": attempt.windowHeight,
                "windowTitle": attempt.windowTitle ?? "",
                "resultKind": attempt.result.kind.rawValue,
                "contact": attempt.result.contact ?? "",
                "messages": attempt.result.messages,
                "reason": attempt.result.reason,
                "lines": linePayload
            ]
        }

        let chosen = attempts.first(where: { $0.result.kind == .chatting }) ?? attempts[0]
        var payload: [String: Any] = encodedAttempt(chosen)
        payload["capturedAt"] = ISO8601DateFormatter().string(from: Date())
        payload["chosenChat"] = chosenChat
        payload["attemptCount"] = attempts.count
        payload["attempts"] = attempts.map(encodedAttempt)

        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]) else { return }
        let fm = FileManager.default
        let repoDir = URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Documents/TodayFocus/tmp", isDirectory: true)
        try? fm.createDirectory(at: repoDir, withIntermediateDirectories: true)
        try? data.write(to: repoDir.appendingPathComponent("wechat-ocr-dump.json"), options: .atomic)
        // 沙盒构建兜底
        try? data.write(to: fm.temporaryDirectory.appendingPathComponent("wechat-ocr-dump.json"), options: .atomic)
    }

    // MARK: - SQLCipher 离线解密

    public func runOfflineDecryption(keyHex: String) async -> (success: Bool, message: String) {
        let trimmedKey = keyHex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedKey.count == 64 else {
            return (false, "Key 格式不正确，必须为 64 位十六进制字符串（32 字节）。")
        }
        self.savedRawKeyHex = trimmedKey

        let fallbackPath = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Tools/wechat_decrypt/wechat_decrypt.py")
            .path
        guard FileManager.default.fileExists(atPath: fallbackPath) else {
            return (false, "未找到解密工具脚本：\(fallbackPath)")
        }

        let outDir = ("~/Documents/TodayFocus" as NSString).expandingTildeInPath
        try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
        let outDb = "\(outDir)/message_decrypted.sqlite"

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = [fallbackPath, "--key", trimmedKey, "--out", outDb]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8) ?? ""
            if process.terminationStatus == 0 && output.contains("解密完成") {
                self.isDecryptedDbAvailable = true
                self.decryptedDbPath = outDb
                return (true, "解密成功！已导出明文 SQLite 数据库：\(outDb)")
            } else {
                return (false, output.isEmpty ? "解密失败，请检查 Key 是否与当前微信账号匹配。" : output)
            }
        } catch {
            return (false, "启动解密进程失败: \(error.localizedDescription)")
        }
    }

    /// 获取微信生态与聊天记录读取说明（仅暴露可信聊天快照，禁止把 OCR 噪声喂给 LLM）
    public var chatLogReadinessSummary: String {
        var summary = ""
        if let acc = detectedUserAccount {
            summary += "微信已连接（账号 \(acc.prefix(12))...），本地消息库 \(String(format: "%.1f", messageDbSizeMB)) MB。"
        } else if isInstalled {
            summary += "已检测到微信客户端。"
        }
        if let snapshot = usableChatSnapshot {
            summary += "\n已自动捕获「\(snapshot.contact)」最新 \(snapshot.messages.count) 条可信聊天消息（请以【事情为核心，绝非以人为中心】提炼待办事项、生活约定、采购或推进计划，无论来自对象、家人、朋友或同事均一视同仁，会话对象仅作为来源背景）：\n"
            for msg in snapshot.messages.prefix(12) {
                summary += "- [微信消息] \(msg)\n"
            }
        } else if let result = lastCaptureResult, result.kind != .chatting {
            summary += "\n当前微信前台不是聊天会话（\(result.reason)），未捕获任何聊天待办。\n"
        } else if isInstalled {
            summary += "\n尚未捕获到可信的微信聊天内容。\n"
        }
        if isDecryptedDbAvailable {
            summary += "\n已有离线解密 SQLite 数据库可供全量深度检索。"
        }
        return summary.isEmpty ? "未在 /Applications/WeChat.app 发现微信客户端。" : summary
    }
}
