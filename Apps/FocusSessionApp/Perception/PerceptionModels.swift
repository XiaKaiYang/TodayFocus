import Foundation

/// 感知数据采集来源
public enum PerceptionSource: String, Codable, Sendable {
    case accessibility = "辅助功能(AX)"
    case screenOCR = "视觉屏幕OCR"
    case hybrid = "混合感知"
}

/// 全天候跨 App 学习活动记录片段
public struct AppStudyActivitySegment: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var startedAt: Date
    public var endedAt: Date
    public var durationSeconds: Int
    public var appName: String
    public var bundleId: String
    public var windowTitle: String
    public var browserUrl: String?
    public var extractedText: String
    public var subject: String              // 行测/申论/考研数学/考研英语/考研政治/专业课/通用自习/娱乐分心
    public var isDistraction: Bool          // 是否为娱乐/分心
    public var inFocusSession: Bool         // 是否发生于番茄专注钟之内
    public var detectedKeywords: [String]   // 提取出的考点关键词（如 两期比重、泰勒展开等）

    public init(
        id: UUID = UUID(),
        startedAt: Date = Date(),
        endedAt: Date = Date(),
        durationSeconds: Int = 0,
        appName: String,
        bundleId: String,
        windowTitle: String,
        browserUrl: String? = nil,
        extractedText: String = "",
        subject: String = "通用自习",
        isDistraction: Bool = false,
        inFocusSession: Bool = false,
        detectedKeywords: [String] = []
    ) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.durationSeconds = durationSeconds
        self.appName = appName
        self.bundleId = bundleId
        self.windowTitle = windowTitle
        self.browserUrl = browserUrl
        self.extractedText = extractedText
        self.subject = subject
        self.isDistraction = isDistraction
        self.inFocusSession = inFocusSession
        self.detectedKeywords = detectedKeywords
    }
}

/// 系统权限状态
public struct PerceptionPermissionState: Equatable, Sendable {
    public var isAccessibilityGranted: Bool
    public var isScreenCaptureGranted: Bool

    public var isFullyReady: Bool {
        isAccessibilityGranted && isScreenCaptureGranted
    }

    public init(isAccessibilityGranted: Bool = false, isScreenCaptureGranted: Bool = false) {
        self.isAccessibilityGranted = isAccessibilityGranted
        self.isScreenCaptureGranted = isScreenCaptureGranted
    }
}
