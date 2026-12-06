import Foundation

/// 屏幕专注研判结果
public struct FocusVerdict: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public let isFocused: Bool
    public let confidence: Double
    public let currentActivity: String
    public let reasoning: String
    public var timestamp: Date
    public var periodStartDate: Date?
    public var periodEndDate: Date?
    public var durationSeconds: Double?

    public init(
        id: UUID = UUID(),
        isFocused: Bool,
        confidence: Double,
        currentActivity: String,
        reasoning: String,
        timestamp: Date = Date(),
        periodStartDate: Date? = nil,
        periodEndDate: Date? = nil,
        durationSeconds: Double? = nil
    ) {
        self.id = id
        self.isFocused = isFocused
        self.confidence = confidence
        self.currentActivity = currentActivity
        self.reasoning = reasoning
        self.timestamp = timestamp
        self.periodStartDate = periodStartDate
        self.periodEndDate = periodEndDate
        self.durationSeconds = durationSeconds
    }

    enum CodingKeys: String, CodingKey {
        case id
        case isFocused
        case confidence
        case currentActivity
        case reasoning
        case timestamp
        case periodStartDate
        case periodEndDate
        case durationSeconds
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(UUID.self, forKey: .id)) ?? UUID()
        self.isFocused = try container.decode(Bool.self, forKey: .isFocused)
        self.confidence = try container.decode(Double.self, forKey: .confidence)
        self.currentActivity = try container.decode(String.self, forKey: .currentActivity)
        self.reasoning = try container.decode(String.self, forKey: .reasoning)
        self.timestamp = try container.decodeIfPresent(Date.self, forKey: .timestamp) ?? Date()
        self.periodStartDate = try container.decodeIfPresent(Date.self, forKey: .periodStartDate)
        self.periodEndDate = try container.decodeIfPresent(Date.self, forKey: .periodEndDate)
        self.durationSeconds = try container.decodeIfPresent(Double.self, forKey: .durationSeconds)
    }
}

/// 待判定的截图快照队列项（按时间节点严格排队，不丢帧）
public struct AIVisionSnapshotItem: Sendable {
    public let id: UUID
    public let timestamp: Date
    public let jpegData: Data
    public let targetGoal: String

    public init(id: UUID = UUID(), timestamp: Date = Date(), jpegData: Data, targetGoal: String) {
        self.id = id
        self.timestamp = timestamp
        self.jpegData = jpegData
        self.targetGoal = targetGoal
    }
}

/// 大模型引擎类型
public enum AIEngineType: String, CaseIterable, Identifiable {
    case local
    case cloud

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .local:
            return "🖥️ 本地部署 (Ollama / 离线)"
        case .cloud:
            return "☁️ 云端 API (OpenAI / 高精度)"
        }
    }
}

/// 云端服务商预设
public enum CloudProviderPreset: String, CaseIterable, Identifiable {
    case openai = "OpenAI"
    case aliyun = "阿里云百炼 (Qwen)"
    case siliconflow = "SiliconFlow (硅基流动)"
    case custom = "自定义 (兼容 OpenAI)"

    public var id: String { rawValue }

    public var defaultBaseURL: String {
        switch self {
        case .openai:
            return "https://api.openai.com/v1"
        case .aliyun:
            return "https://dashscope.aliyuncs.com/compatible-mode/v1"
        case .siliconflow:
            return "https://api.siliconflow.cn/v1"
        case .custom:
            return "https://api.openai.com/v1"
        }
    }

    public var defaultModel: String {
        switch self {
        case .openai:
            return "gpt-4o-mini"
        case .aliyun:
            return "qwen-vl-plus"
        case .siliconflow:
            return "Qwen/Qwen2.5-VL-7B-Instruct"
        case .custom:
            return "gpt-4o-mini"
        }
    }
}

/// 连接检测状态
public enum AIConnectionState: Equatable {
    case idle
    case checking
    case success(message: String)
    case failure(message: String)
}

/// 视觉专注误判/边界反馈样本（第1章 1.3 节 边界集 + 第7章 7.5.3 轨迹前缀边界评估）
public struct AIVisionBoundaryCase: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var verdictId: UUID
    public var targetGoal: String
    public var originalActivity: String
    public var originalReasoning: String
    public var userCorrectionNote: String
    public var expectedIsFocused: Bool
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        verdictId: UUID,
        targetGoal: String,
        originalActivity: String,
        originalReasoning: String,
        userCorrectionNote: String,
        expectedIsFocused: Bool = true,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.verdictId = verdictId
        self.targetGoal = targetGoal
        self.originalActivity = originalActivity
        self.originalReasoning = originalReasoning
        self.userCorrectionNote = userCorrectionNote
        self.expectedIsFocused = expectedIsFocused
        self.createdAt = createdAt
    }
}

/// 视觉专注可观测性与 Pass^k 可靠性指标（第7章 7.2.2 & 7.8 节）
public struct AIVisionObservabilityMetrics: Codable, Equatable, Sendable {
    public var totalEvaluations: Int
    public var fastPathCacheHits: Int
    public var vlmRemoteCalls: Int
    public var falsePositiveCorrections: Int
    public var singleStepFocusRate: Double
    public var passPower5Reliability: Double

    public init(
        totalEvaluations: Int = 0,
        fastPathCacheHits: Int = 0,
        vlmRemoteCalls: Int = 0,
        falsePositiveCorrections: Int = 0,
        singleStepFocusRate: Double = 1.0,
        passPower5Reliability: Double = 1.0
    ) {
        self.totalEvaluations = totalEvaluations
        self.fastPathCacheHits = fastPathCacheHits
        self.vlmRemoteCalls = vlmRemoteCalls
        self.falsePositiveCorrections = falsePositiveCorrections
        self.singleStepFocusRate = singleStepFocusRate
        self.passPower5Reliability = passPower5Reliability
    }
}

