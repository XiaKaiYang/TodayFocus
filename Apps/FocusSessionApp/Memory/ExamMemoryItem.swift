import Foundation

/// AI 个人长期记忆分类枚举
public enum PersonalMemoryCategory: String, CaseIterable, Codable, Identifiable {
    case research = "科研与论文"
    case collaborators = "关键人物与协作"
    case scheduleAndGoals = "目标与日程规划"
    case habitsAndPreferences = "工作习惯与偏好"
    case ecosystemContext = "全生态行为沉淀"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .research: return "doc.text.magnifyingglass"
        case .collaborators: return "person.2.fill"
        case .scheduleAndGoals: return "calendar.badge.clock"
        case .habitsAndPreferences: return "slider.horizontal.3"
        case .ecosystemContext: return "macwindow.on.rectangle"
        }
    }
}

/// 兼容旧引用的类型别名
public typealias ExamSubject = PersonalMemoryCategory

// MARK: - 结构化记忆文件夹与文档模型（三层渐进式记忆架构）

/// 记忆文档中的单条结构化要点（如：`Cursor`：`主力 AI 代码编辑器... | 来源：Gmail`）
public struct MemoryBulletItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var lead: String
    public var detail: String
    public var sourceRefs: [String]?
    public var editedByHuman: Bool
    public var lastVerifiedAt: Date

    private enum CodingKeys: String, CodingKey {
        case id, lead, detail, sourceRefs, editedByHuman, lastVerifiedAt
    }

    public init(
        id: UUID = UUID(),
        lead: String,
        detail: String,
        sourceRefs: [String]? = nil,
        editedByHuman: Bool = false,
        lastVerifiedAt: Date = Date()
    ) {
        self.id = id
        self.lead = lead
        self.detail = detail
        self.sourceRefs = sourceRefs
        self.editedByHuman = editedByHuman
        self.lastVerifiedAt = lastVerifiedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.lead = try c.decode(String.self, forKey: .lead)
        self.detail = try c.decode(String.self, forKey: .detail)
        self.sourceRefs = try c.decodeIfPresent([String].self, forKey: .sourceRefs)
        self.editedByHuman = try c.decodeIfPresent(Bool.self, forKey: .editedByHuman) ?? false
        self.lastVerifiedAt = try c.decodeIfPresent(Date.self, forKey: .lastVerifiedAt) ?? Date()
    }

    public var plainPreviewText: String {
        if lead.isEmpty {
            return detail
        }
        return "\(lead)：\(detail)"
    }

    /// 30 天未获人工续期或新证据复核的 AI 自学条目，仅对模型上下文隐藏而不物理删除
    public func isHiddenFromAIContext(at now: Date = Date(), maxStaleDays: Double = 30.0) -> Bool {
        !editedByHuman && now.timeIntervalSince(lastVerifiedAt) > maxStaleDays * 86_400
    }
}

/// 记忆文档中的分节（如：`主力 AI 开发工具`、`AI API 服务（多平台订阅）`）
public struct MemoryDocumentSection: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var heading: String
    public var paragraphs: [String]
    public var bullets: [MemoryBulletItem]

    public init(
        id: UUID = UUID(),
        heading: String,
        paragraphs: [String] = [],
        bullets: [MemoryBulletItem] = []
    ) {
        self.id = id
        self.heading = heading
        self.paragraphs = paragraphs
        self.bullets = bullets
    }
}

/// 单个记忆文档（对应文件夹内的卡片与点开后的完整文档）
public struct MemoryDocument: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var folderID: String
    public var title: String
    public var updatedLabel: String
    public var authorName: String
    public var sections: [MemoryDocumentSection]
    public var updatedAt: Date
    public var changeLog: [String]?

    public init(
        id: String = UUID().uuidString,
        folderID: String,
        title: String,
        updatedLabel: String = "更新于 昨天",
        authorName: String = "Today",
        sections: [MemoryDocumentSection],
        updatedAt: Date = Date(),
        changeLog: [String]? = nil
    ) {
        self.id = id
        self.folderID = folderID
        self.title = title
        self.updatedLabel = updatedLabel
        self.authorName = authorName
        self.sections = sections
        self.updatedAt = updatedAt
        self.changeLog = changeLog
    }

    /// 用于二级文件夹卡片的连续预览文本
    public var cardPreviewSnippet: String {
        var parts: [String] = []
        for section in sections {
            if !section.heading.isEmpty {
                let firstBullets = section.bullets.map { $0.plainPreviewText }.joined(separator: " ")
                let paraText = section.paragraphs.joined(separator: " ")
                let body = [paraText, firstBullets].filter { !$0.isEmpty }.joined(separator: " ")
                parts.append("\(section.heading) \(body)")
            } else {
                let paraText = section.paragraphs.joined(separator: " ")
                let firstBullets = section.bullets.map { $0.plainPreviewText }.joined(separator: " ")
                parts.append([paraText, firstBullets].filter { !$0.isEmpty }.joined(separator: " "))
            }
        }
        return parts.joined(separator: "\n")
    }
}

/// 记忆文件夹图标类型
public enum MemoryFolderIconKind: String, Codable, Equatable, Sendable {
    case voiceNote
    case folder
    case dailyMemory
}

/// 记忆文件夹（对应一级页面「全部」下方的双列网格卡片）
public struct MemoryFolder: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var iconKind: MemoryFolderIconKind
    public var sortOrder: Int

    public init(
        id: String,
        title: String,
        iconKind: MemoryFolderIconKind = .folder,
        sortOrder: Int
    ) {
        self.id = id
        self.title = title
        self.iconKind = iconKind
        self.sortOrder = sortOrder
    }
}

/// 顶部个人认知画像卡片模型
public struct UserMemoryPortrait: Codable, Equatable, Sendable {
    public var title: String
    public var updatedLabel: String
    public var summaryParagraphs: [String]
    public var fullDocument: MemoryDocument

    public init(
        title: String,
        updatedLabel: String,
        summaryParagraphs: [String],
        fullDocument: MemoryDocument
    ) {
        self.title = title
        self.updatedLabel = updatedLabel
        self.summaryParagraphs = summaryParagraphs
        self.fullDocument = fullDocument
    }
}

/// AI 个人长期上下文记忆卡片（兼容既有存储与测试接口）
public struct ExamMemoryItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var subject: String
    public var topic: String
    public var coreConcept: String
    public var trapAndMistake: String
    public var masteryLevel: Double
    public var reviewCount: Int
    public var nextReviewDate: Date
    public var isPinned: Bool
    public var isArchived: Bool
    public var createdAt: Date
    public var updatedAt: Date
    public var editedByHuman: Bool
    public var lastVerifiedAt: Date

    private enum CodingKeys: String, CodingKey {
        case id, subject, topic, coreConcept, trapAndMistake, masteryLevel
        case reviewCount, nextReviewDate, isPinned, isArchived, createdAt, updatedAt
        case editedByHuman, lastVerifiedAt
    }

    public init(
        id: UUID = UUID(),
        subject: String,
        topic: String,
        coreConcept: String,
        trapAndMistake: String,
        masteryLevel: Double = 0.85,
        reviewCount: Int = 1,
        nextReviewDate: Date = Date(),
        isPinned: Bool = false,
        isArchived: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        editedByHuman: Bool = false,
        lastVerifiedAt: Date? = nil
    ) {
        self.id = id
        self.subject = subject
        self.topic = topic
        self.coreConcept = coreConcept
        self.trapAndMistake = trapAndMistake
        self.masteryLevel = max(0.0, min(1.0, masteryLevel))
        self.reviewCount = max(1, reviewCount)
        self.nextReviewDate = nextReviewDate
        self.isPinned = isPinned
        self.isArchived = isArchived
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.editedByHuman = editedByHuman
        self.lastVerifiedAt = lastVerifiedAt ?? updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.subject = try c.decode(String.self, forKey: .subject)
        self.topic = try c.decode(String.self, forKey: .topic)
        self.coreConcept = try c.decode(String.self, forKey: .coreConcept)
        self.trapAndMistake = try c.decode(String.self, forKey: .trapAndMistake)
        self.masteryLevel = try c.decodeIfPresent(Double.self, forKey: .masteryLevel) ?? 0.85
        self.reviewCount = try c.decodeIfPresent(Int.self, forKey: .reviewCount) ?? 1
        self.nextReviewDate = try c.decodeIfPresent(Date.self, forKey: .nextReviewDate) ?? Date()
        self.isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        self.isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        let fallbackDate = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        self.createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? fallbackDate
        self.updatedAt = fallbackDate
        self.editedByHuman = try c.decodeIfPresent(Bool.self, forKey: .editedByHuman) ?? false
        self.lastVerifiedAt = try c.decodeIfPresent(Date.self, forKey: .lastVerifiedAt) ?? fallbackDate
    }

    public var isDueForReview: Bool {
        isPinned || masteryLevel >= 0.88
    }

    /// 超过 30 天未获人工续期或新证据复核的 AI 自动沉淀记忆，仅对 AI 提示视图隐藏，不在存储中物理删库
    public func isHiddenFromAIContext(at now: Date = Date(), maxStaleDays: Double = 30.0) -> Bool {
        isArchived || (!isPinned && !editedByHuman && now.timeIntervalSince(lastVerifiedAt) > maxStaleDays * 86_400)
    }

    public var masteryLevelDescription: String {
        if masteryLevel >= 0.90 {
            return "核心长期共识"
        } else if masteryLevel >= 0.75 {
            return "多源高频印证"
        } else if masteryLevel >= 0.50 {
            return "阶段性上下文"
        } else {
            return "待确认线索"
        }
    }
}

// MARK: - 通用记忆生命周期状态机、只增不改事件日志与睡眠学习报告（第1、3、9章）

/// 记忆与事项实体的通用生命周期状态（替代针对单一项目名的硬编码过滤）
public enum MemoryLifecycleStatus: String, Codable, Equatable, Sendable {
    case active
    case snoozed
    case archived
    case rejected
}

/// 只增不改（Append-only）的记忆演化审计事件条目（支持事件溯源状态重放、归因与回滚）
public struct MemoryEventLogEntry: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var timestamp: Date
    public var eventType: String
    public var entityKeyword: String
    public var summary: String
    public var source: String
    public var previousValue: String?
    public var newValue: String?
    // 结构化重放载荷（支持从 JSONL 确定性重建状态）
    public var folderID: String?
    public var documentTitle: String?
    public var sectionHeading: String?
    public var lead: String?
    public var detail: String?
    public var lifecycleStatus: MemoryLifecycleStatus?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        eventType: String,
        entityKeyword: String,
        summary: String,
        source: String,
        previousValue: String? = nil,
        newValue: String? = nil,
        folderID: String? = nil,
        documentTitle: String? = nil,
        sectionHeading: String? = nil,
        lead: String? = nil,
        detail: String? = nil,
        lifecycleStatus: MemoryLifecycleStatus? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.eventType = eventType
        self.entityKeyword = entityKeyword
        self.summary = summary
        self.source = source
        self.previousValue = previousValue
        self.newValue = newValue
        self.folderID = folderID
        self.documentTitle = documentTitle
        self.sectionHeading = sectionHeading
        self.lead = lead
        self.detail = detail
        self.lifecycleStatus = lifecycleStatus
    }
}

/// 睡眠学习（Sleep Learning，第9章 9.3.3 节）周期整理报告
public struct MemorySleepConsolidationReport: Codable, Equatable, Sendable {
    public var snapshotVersionId: String
    public var mergedDuplicatesCount: Int
    public var prunedArchivedCount: Int
    public var resolvedConflictsCount: Int
    public var hiddenExpiredCount: Int
    public var regressionGatePassed: Bool
    public var gateMessage: String
    public var timestamp: Date

    private enum CodingKeys: String, CodingKey {
        case snapshotVersionId, mergedDuplicatesCount, prunedArchivedCount
        case resolvedConflictsCount, hiddenExpiredCount, regressionGatePassed, gateMessage, timestamp
    }

    public init(
        snapshotVersionId: String = UUID().uuidString,
        mergedDuplicatesCount: Int,
        prunedArchivedCount: Int,
        resolvedConflictsCount: Int,
        hiddenExpiredCount: Int = 0,
        regressionGatePassed: Bool = true,
        gateMessage: String = "通过边界集与保留集验证",
        timestamp: Date = Date()
    ) {
        self.snapshotVersionId = snapshotVersionId
        self.mergedDuplicatesCount = mergedDuplicatesCount
        self.prunedArchivedCount = prunedArchivedCount
        self.resolvedConflictsCount = resolvedConflictsCount
        self.hiddenExpiredCount = hiddenExpiredCount
        self.regressionGatePassed = regressionGatePassed
        self.gateMessage = gateMessage
        self.timestamp = timestamp
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.snapshotVersionId = try c.decodeIfPresent(String.self, forKey: .snapshotVersionId) ?? UUID().uuidString
        self.mergedDuplicatesCount = try c.decodeIfPresent(Int.self, forKey: .mergedDuplicatesCount) ?? 0
        self.prunedArchivedCount = try c.decodeIfPresent(Int.self, forKey: .prunedArchivedCount) ?? 0
        self.resolvedConflictsCount = try c.decodeIfPresent(Int.self, forKey: .resolvedConflictsCount) ?? 0
        self.hiddenExpiredCount = try c.decodeIfPresent(Int.self, forKey: .hiddenExpiredCount) ?? 0
        self.regressionGatePassed = try c.decodeIfPresent(Bool.self, forKey: .regressionGatePassed) ?? true
        self.gateMessage = try c.decodeIfPresent(String.self, forKey: .gateMessage) ?? ""
        self.timestamp = try c.decodeIfPresent(Date.self, forKey: .timestamp) ?? Date()
    }
}

/// 按单次改动持久化的版本快照（支持跨重启逐次精准回滚，第1章 1.3 节 最小 diff + 可回滚）
public struct MemoryMutationRevision: Codable, Identifiable, Equatable, Sendable {
    public var id: String { revisionId }
    public var revisionId: String
    public var timestamp: Date
    public var operation: String
    public var summary: String
    public var affectedEntity: String
    public var documentsSnapshot: [MemoryDocument]
    public var memoriesSnapshot: [ExamMemoryItem]
    public var portraitSnapshot: UserMemoryPortrait
    public var lifecycleRegistrySnapshot: [String: MemoryLifecycleStatus]

    public init(
        revisionId: String = "rev-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(6).lowercased())",
        timestamp: Date = Date(),
        operation: String,
        summary: String,
        affectedEntity: String,
        documentsSnapshot: [MemoryDocument],
        memoriesSnapshot: [ExamMemoryItem],
        portraitSnapshot: UserMemoryPortrait,
        lifecycleRegistrySnapshot: [String: MemoryLifecycleStatus]
    ) {
        self.revisionId = revisionId
        self.timestamp = timestamp
        self.operation = operation
        self.summary = summary
        self.affectedEntity = affectedEntity
        self.documentsSnapshot = documentsSnapshot
        self.memoriesSnapshot = memoriesSnapshot
        self.portraitSnapshot = portraitSnapshot
        self.lifecycleRegistrySnapshot = lifecycleRegistrySnapshot
    }
}

/// nanobot / dream-log 启发：记忆单次变更 Diff 对比分析模型
public struct MemoryRevisionDiff: Codable, Identifiable, Equatable, Sendable {
    public var id: String { revisionId }
    public var revisionId: String
    public var timestamp: Date
    public var operation: String
    public var summary: String
    public var affectedEntity: String

    public var addedDocumentTitles: [String]
    public var removedDocumentTitles: [String]
    public var modifiedDocumentTitles: [String]

    public var addedMemoryTopics: [String]
    public var removedMemoryTopics: [String]

    public var isPortraitModified: Bool
    public var lifecycleChanges: [String]

    public init(
        revisionId: String,
        timestamp: Date,
        operation: String,
        summary: String,
        affectedEntity: String,
        addedDocumentTitles: [String] = [],
        removedDocumentTitles: [String] = [],
        modifiedDocumentTitles: [String] = [],
        addedMemoryTopics: [String] = [],
        removedMemoryTopics: [String] = [],
        isPortraitModified: Bool = false,
        lifecycleChanges: [String] = []
    ) {
        self.revisionId = revisionId
        self.timestamp = timestamp
        self.operation = operation
        self.summary = summary
        self.affectedEntity = affectedEntity
        self.addedDocumentTitles = addedDocumentTitles
        self.removedDocumentTitles = removedDocumentTitles
        self.modifiedDocumentTitles = modifiedDocumentTitles
        self.addedMemoryTopics = addedMemoryTopics
        self.removedMemoryTopics = removedMemoryTopics
        self.isPortraitModified = isPortraitModified
        self.lifecycleChanges = lifecycleChanges
    }

    public var totalChangesCount: Int {
        addedDocumentTitles.count + removedDocumentTitles.count + modifiedDocumentTitles.count +
        addedMemoryTopics.count + removedMemoryTopics.count + (isPortraitModified ? 1 : 0) + lifecycleChanges.count
    }

    public var formattedSummary: String {
        var parts: [String] = []
        if !addedDocumentTitles.isEmpty { parts.append("+\(addedDocumentTitles.count) 篇文档") }
        if !modifiedDocumentTitles.isEmpty { parts.append("~\(modifiedDocumentTitles.count) 篇文档变动") }
        if !removedDocumentTitles.isEmpty { parts.append("-\(removedDocumentTitles.count) 篇文档") }
        if !addedMemoryTopics.isEmpty { parts.append("+\(addedMemoryTopics.count) 条记忆") }
        if !removedMemoryTopics.isEmpty { parts.append("-\(removedMemoryTopics.count) 条记忆") }
        if isPortraitModified { parts.append("~画像变更") }
        if !lifecycleChanges.isEmpty { parts.append("\(lifecycleChanges.count) 项状态变动") }
        return parts.isEmpty ? "无结构变动（元数据刷新）" : parts.joined(separator: "，")
    }
}

/// 事件日志重放结果与一致性核验报告
public struct EventReplayResult: Equatable, Sendable {
    public let eventsProcessed: Int
    public let reconstructedLifecycleCount: Int
    public let reconstructedArchivedCount: Int
    public let reconstructedDocumentsCount: Int
    public let reconstructedMemoriesCount: Int
    public let isConsistentWithLiveState: Bool
    public let detail: String

    public init(
        eventsProcessed: Int,
        reconstructedLifecycleCount: Int,
        reconstructedArchivedCount: Int,
        reconstructedDocumentsCount: Int,
        reconstructedMemoriesCount: Int,
        isConsistentWithLiveState: Bool,
        detail: String
    ) {
        self.eventsProcessed = eventsProcessed
        self.reconstructedLifecycleCount = reconstructedLifecycleCount
        self.reconstructedArchivedCount = reconstructedArchivedCount
        self.reconstructedDocumentsCount = reconstructedDocumentsCount
        self.reconstructedMemoriesCount = reconstructedMemoriesCount
        self.isConsistentWithLiveState = isConsistentWithLiveState
        self.detail = detail
    }
}

// MARK: - 提议者—审核者（Proposer-Reviewer）与工具风险确认门禁模型（第1、3、4章）

public enum ToolRiskLevel: String, Codable, Equatable, Sendable {
    case low
    case medium
    case high
}

public enum ToolApprovalStatus: String, Codable, Equatable, Sendable {
    case pending
    case inFlight = "in_flight"
    case unknownSettlement = "unknown_settlement"
    case approved
    case rejected
}

/// 高风险工具事前审批记录（Constrain 执行层护栏 + CAS 修订绑定 + Unknown Settlement 人工对账）
public struct PendingToolApproval: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var toolName: String
    public var riskLevel: ToolRiskLevel
    public var summary: String
    public var argumentsJSON: String
    public var impactDescription: String
    public var createdAt: Date
    public var status: ToolApprovalStatus
    public var contextIsTainted: Bool
    public var targetRevisionID: String?
    public var expiresAt: Date?
    public var settlementNote: String?

    private enum CodingKeys: String, CodingKey {
        case id, toolName, riskLevel, summary, argumentsJSON, impactDescription
        case createdAt, status, contextIsTainted, targetRevisionID, expiresAt, settlementNote
    }

    public init(
        id: UUID = UUID(),
        toolName: String,
        riskLevel: ToolRiskLevel,
        summary: String,
        argumentsJSON: String,
        impactDescription: String,
        createdAt: Date = Date(),
        status: ToolApprovalStatus = .pending,
        contextIsTainted: Bool = false,
        targetRevisionID: String? = nil,
        expiresAt: Date? = nil,
        settlementNote: String? = nil
    ) {
        self.id = id
        self.toolName = toolName
        self.riskLevel = riskLevel
        self.summary = summary
        self.argumentsJSON = argumentsJSON
        self.impactDescription = impactDescription
        self.createdAt = createdAt
        self.status = status
        self.contextIsTainted = contextIsTainted
        self.targetRevisionID = targetRevisionID
        self.expiresAt = expiresAt ?? createdAt.addingTimeInterval(7 * 86_400)
        self.settlementNote = settlementNote
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.toolName = try c.decode(String.self, forKey: .toolName)
        self.riskLevel = try c.decode(ToolRiskLevel.self, forKey: .riskLevel)
        self.summary = try c.decode(String.self, forKey: .summary)
        self.argumentsJSON = try c.decode(String.self, forKey: .argumentsJSON)
        self.impactDescription = try c.decode(String.self, forKey: .impactDescription)
        let created = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.createdAt = created
        self.status = try c.decodeIfPresent(ToolApprovalStatus.self, forKey: .status) ?? .pending
        self.contextIsTainted = try c.decodeIfPresent(Bool.self, forKey: .contextIsTainted) ?? false
        self.targetRevisionID = try c.decodeIfPresent(String.self, forKey: .targetRevisionID)
        self.expiresAt = try c.decodeIfPresent(Date.self, forKey: .expiresAt) ?? created.addingTimeInterval(7 * 86_400)
        self.settlementNote = try c.decodeIfPresent(String.self, forKey: .settlementNote)
    }

    public func isExpired(at now: Date = Date()) -> Bool {
        expiresAt.map { now >= $0 } ?? false
    }
}

/// 记忆写入审核结论（由独立 Reviewer 产出）
public struct MemoryReviewDecision: Codable, Equatable, Sendable {
    public var approved: Bool
    public var requiresHumanApproval: Bool
    public var conflictDetected: Bool
    public var reason: String
    public var sanitizedDetail: String
    public var existingConflictingDetail: String?
    public var reviewerKind: String

    public init(
        approved: Bool,
        requiresHumanApproval: Bool = false,
        conflictDetected: Bool = false,
        reason: String,
        sanitizedDetail: String,
        existingConflictingDetail: String? = nil,
        reviewerKind: String = "deterministic_reviewer"
    ) {
        self.approved = approved
        self.requiresHumanApproval = requiresHumanApproval
        self.conflictDetected = conflictDetected
        self.reason = reason
        self.sanitizedDetail = sanitizedDetail
        self.existingConflictingDetail = existingConflictingDetail
        self.reviewerKind = reviewerKind
    }
}

/// 待人工确认的冲突记忆写入提案
public struct PendingMemoryReviewItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var folderID: String
    public var documentTitle: String
    public var sectionHeading: String
    public var lead: String
    public var proposedDetail: String
    public var existingDetail: String?
    public var source: String
    public var reviewReason: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        folderID: String,
        documentTitle: String,
        sectionHeading: String,
        lead: String,
        proposedDetail: String,
        existingDetail: String? = nil,
        source: String,
        reviewReason: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.folderID = folderID
        self.documentTitle = documentTitle
        self.sectionHeading = sectionHeading
        self.lead = lead
        self.proposedDetail = proposedDetail
        self.existingDetail = existingDetail
        self.source = source
        self.reviewReason = reviewReason
        self.createdAt = createdAt
    }
}


