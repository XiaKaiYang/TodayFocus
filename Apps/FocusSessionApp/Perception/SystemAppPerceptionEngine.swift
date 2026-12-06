import Foundation
import Combine
#if os(macOS)
import AppKit
import ApplicationServices

/// 全天候跨 App 学习感知中枢（GhostOS 架构）
@MainActor
public final class SystemAppPerceptionEngine: ObservableObject {
    public static let shared = SystemAppPerceptionEngine()

    @Published public private(set) var currentActivity: AppStudyActivitySegment?
    @Published public private(set) var recentActivities: [AppStudyActivitySegment] = []
    @Published public private(set) var permissionState = PerceptionPermissionState()
    @Published public var isPerceptionEnabled: Bool = true

    /// 实时识别到的潜在错题与考点（汇入点 3：可一键存入考点记忆中枢）
    @Published public private(set) var detectedExamConcepts: [ExamMemoryItem] = []

    /// 当前专注时段标记（用于标记是否发生在番茄钟专注期间）
    public var activeFocusSessionStartedAt: Date?
    public var activeFocusIntention: String?

    /// 关联的屏蔽器协调器（弱引用避免循环依赖）
    weak var blockerCoordinator: BlockerCoordinator?

    private var sampleTimer: Timer?
    private var workspaceObserver: NSObjectProtocol?
    private var appActiveObserver: NSObjectProtocol?
    private var isSampling = false

    private init() {
        refreshPermissionState()
    }

    // MARK: - 引擎启动与生命周期

    public func start() {
        guard workspaceObserver == nil else { return }

        refreshPermissionState()

        // 1. 监听系统前台应用切换事件（响应毫秒级）
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.sampleCurrentActiveWindow()
            }
        }

        // 2. 监听自身 App 激活事件（从系统设置切回时即时刷新权限状态）
        appActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshPermissionState()
            }
        }

        // 3. 启动周期心跳调度器（每 15 秒轮询一次，检测同一应用内的窗口切换或翻页）
        sampleTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.sampleCurrentActiveWindow()
            }
        }

        // 立即执行首次采样
        Task {
            await sampleCurrentActiveWindow()
        }
    }

    public func stop() {
        if let observer = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            workspaceObserver = nil
        }
        if let observer = appActiveObserver {
            NotificationCenter.default.removeObserver(observer)
            appActiveObserver = nil
        }
        sampleTimer?.invalidate()
        sampleTimer = nil
        commitCurrentActivity()
    }

    public func refreshPermissionState() {
        permissionState = PerceptionPermissionState(
            isAccessibilityGranted: AXWindowTextExtractor.isAccessibilityTrusted(),
            isScreenCaptureGranted: VisionTextRecognizer.isScreenCaptureTrusted()
        )
    }

    // MARK: - 核心多模态感知逻辑

    public func sampleCurrentActiveWindow() async {
        guard isPerceptionEnabled, !isSampling else { return }
        isSampling = true
        defer { isSampling = false }

        refreshPermissionState()

        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return }
        let appName = frontApp.localizedName ?? "未知"
        let bundleId = frontApp.bundleIdentifier ?? ""

        // 1. 忽略 TodayFocus 本身
        if bundleId == Bundle.main.bundleIdentifier {
            return
        }

        // 2. 隐私敏感黑名单安全过滤（1Password、银行、钱包等）
        if PerceptionExclusionManager.shared.isSensitiveExcluded(appName: appName, bundleId: bundleId) {
            return
        }

        // 3. 联动屏蔽器（Blocker）评估
        if let blocker = blockerCoordinator {
            try? blocker.evaluateApp(named: appName, runningApplication: frontApp)
        }

        // 4. Tier 1: 辅助功能 (AX) 文本抽取
        let axContext = AXWindowTextExtractor.extractFrontmostWindowContext(maxCharacters: 4000)
        let rawWindowTitle = axContext?.windowTitle ?? ""
        let windowTitle = PerceptionExclusionManager.shared.sanitizeSensitiveText(rawWindowTitle)
        let browserUrl = axContext?.browserUrl
        var extractedText = PerceptionExclusionManager.shared.sanitizeSensitiveText(axContext?.fullText ?? "")

        // 5. Tier 2: 若 AX 抽取内容极少（< 30字符，如自绘画布、网课视频、扫描PDF），降级调用屏幕 OCR
        if extractedText.count < 30 && permissionState.isScreenCaptureGranted {
            let ocrText = await VisionTextRecognizer.captureAndRecognizeActiveWindow(maxCharacters: 2000)
            if !ocrText.isEmpty {
                extractedText = PerceptionExclusionManager.shared.sanitizeSensitiveText(ocrText)
            }
        }

        // 6. 智能科目推断与分心识别
        let inference = PerceptionExclusionManager.shared.inferExamSubject(
            appName: appName,
            windowTitle: windowTitle,
            text: extractedText,
            url: browserUrl
        )

        let now = Date()

        // 7. 会话片段切片与合并
        if var current = currentActivity,
           current.appName == appName,
           current.windowTitle == windowTitle || (windowTitle.isEmpty && !current.windowTitle.isEmpty) {
            // 同一任务/窗口续期
            current.endedAt = now
            current.durationSeconds = max(1, Int(now.timeIntervalSince(current.startedAt)))
            if !extractedText.isEmpty && current.extractedText.count < extractedText.count {
                current.extractedText = extractedText
            }
            if let url = browserUrl, current.browserUrl == nil {
                current.browserUrl = url
            }
            currentActivity = current
        } else {
            // 切换了应用或窗口：先提交上一个活动片段
            commitCurrentActivity()

            let isInFocus = activeFocusSessionStartedAt != nil

            let newSegment = AppStudyActivitySegment(
                startedAt: now,
                endedAt: now,
                durationSeconds: 1,
                appName: appName,
                bundleId: bundleId,
                windowTitle: windowTitle,
                browserUrl: browserUrl,
                extractedText: extractedText,
                subject: inference.subject,
                isDistraction: inference.isDistraction,
                inFocusSession: isInFocus,
                detectedKeywords: inference.keywords
            )
            currentActivity = newSegment
        }

        // 8. 实时探测考点与错题（汇入点 3）
        detectExamConceptIfPresent(appName: appName, title: windowTitle, text: extractedText, subject: inference.subject)
    }

    private func commitCurrentActivity() {
        guard let activity = currentActivity, activity.durationSeconds >= 5 else {
            currentActivity = nil
            return
        }

        // 存入近期活动列表（内存保留最近 50 条）
        recentActivities.insert(activity, at: 0)
        if recentActivities.count > 50 {
            recentActivities.removeLast()
        }

        // 汇入点 2：持久化存入 ExamMemoryStore
        ExamMemoryStore.shared.recordActivitySegment(activity)

        currentActivity = nil
    }

    // MARK: - 汇入点 1：专注时段学习材料摘要生成

    /// 获取特定时间区间（如当前专注时段）内捕获到的学习软件与材料综述
    public func activitiesSummaryForInterval(from startDate: Date, to endDate: Date = Date()) -> String {
        var segments = recentActivities.filter { $0.startedAt >= startDate && $0.endedAt <= endDate }
        if let current = currentActivity, current.startedAt >= startDate {
            segments.insert(current, at: 0)
        }

        guard !segments.isEmpty else {
            return ""
        }

        var lines: [String] = []
        var appDurations: [String: Int] = [:]
        var studiedMaterials: [String] = []

        for seg in segments {
            appDurations[seg.appName, default: 0] += seg.durationSeconds
            if !seg.windowTitle.isEmpty && !studiedMaterials.contains(seg.windowTitle) {
                studiedMaterials.append(seg.windowTitle)
            }
        }

        // 生成简述
        let topApps = appDurations.sorted(by: { $0.value > $1.value }).prefix(3)
        let appsSummary = topApps.map { "\($0.key)(\(max(1, $0.value / 60))分钟)" }.joined(separator: "、")
        lines.append("【学习软件投入】：\(appsSummary)")

        if !studiedMaterials.isEmpty {
            let materialsSummary = studiedMaterials.prefix(3).joined(separator: "；")
            lines.append("【核心研读资料】：\(materialsSummary)")
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - 汇入点 3：自动探测错题与秒杀考点（两阶段结构化提取 + 质量门禁）

    nonisolated public static func extractStructuredExamConcept(
        appName: String,
        title: String,
        text: String,
        subject: String
    ) -> ExamMemoryItem? {
        guard subject != "娱乐分心", subject != "通用自习" else { return nil }
        let sanitized = PerceptionExclusionManager.shared.sanitizeSensitiveText(text)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard sanitized.count > 40 else { return nil }

        let triggerKeywords = ["解析", "【答案】", "易错", "错因", "思维陷阱", "秒杀", "题眼"]
        guard triggerKeywords.contains(where: { sanitized.contains($0) }) else { return nil }

        let lines = sanitized
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 4 }

        guard !lines.isEmpty else { return nil }

        let sopMarkers = ["秒杀", "破局", "题眼", "【答案】", "解析", "公式", "技巧"]
        let trapMarkers = ["错因", "易错", "陷阱", "注意", "误选", "坑"]

        let sopLines = lines.filter { line in sopMarkers.contains { line.contains($0) } }
        let trapLines = lines.filter { line in trapMarkers.contains { line.contains($0) } }

        let coreBody: String
        if !sopLines.isEmpty {
            coreBody = String(sopLines.prefix(2).joined(separator: "；").prefix(180))
        } else {
            coreBody = String(lines.prefix(3).joined(separator: " ").prefix(180))
        }

        let trapBody: String
        if !trapLines.isEmpty {
            trapBody = String(trapLines.prefix(2).joined(separator: "；").prefix(160))
        } else {
            let topicLabel = title.isEmpty ? "\(appName) - \(subject)研读考点" : title
            trapBody = "在研读【\(topicLabel)】时识别到易错警示，建议结合做题笔记查漏补缺。 | 来源：\(appName)"
        }

        let topicName = title.isEmpty ? "\(appName) - \(subject)研读考点" : title
        return ExamMemoryItem(
            subject: subject,
            topic: topicName,
            coreConcept: "【实时捕获破局点】：\(coreBody)",
            trapAndMistake: trapBody,
            masteryLevel: 0.2,
            reviewCount: 0,
            nextReviewDate: Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        )
    }

    private func detectExamConceptIfPresent(appName: String, title: String, text: String, subject: String) {
        guard let candidate = Self.extractStructuredExamConcept(
            appName: appName,
            title: title,
            text: text,
            subject: subject
        ) else { return }

        // 避免重复检测已存在的考点
        if detectedExamConcepts.contains(where: { $0.topic == candidate.topic }) { return }

        detectedExamConcepts.insert(candidate, at: 0)
        if detectedExamConcepts.count > 10 {
            detectedExamConcepts.removeLast()
        }
    }

    /// 采纳并一键录入该考点至正式考点记忆库
    public func acceptDetectedConcept(_ item: ExamMemoryItem) {
        ExamMemoryStore.shared.addMemory(
            subject: item.subject,
            topic: item.topic,
            coreConcept: item.coreConcept,
            trapAndMistake: item.trapAndMistake
        )
        detectedExamConcepts.removeAll { $0.id == item.id }
    }

    /// 忽略该考点
    public func dismissDetectedConcept(_ id: UUID) {
        detectedExamConcepts.removeAll { $0.id == id }
    }
}
#endif
