import Foundation
import Combine
import NaturalLanguage

/// 扫描阶段由 LLM 判定需要新增或更新入库的记忆候选条目
public struct ScannedMemoryCandidate: Codable, Equatable, Sendable {
    public var shouldStore: Bool
    public var folderID: String
    public var documentTitle: String
    public var sectionHeading: String
    public var lead: String
    public var detail: String
    public var source: String
    public var reason: String?

    public init(
        shouldStore: Bool = true,
        folderID: String,
        documentTitle: String,
        sectionHeading: String,
        lead: String,
        detail: String,
        source: String,
        reason: String? = nil
    ) {
        self.shouldStore = shouldStore
        self.folderID = folderID
        self.documentTitle = documentTitle
        self.sectionHeading = sectionHeading
        self.lead = lead
        self.detail = detail
        self.source = source
        self.reason = reason
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.shouldStore = (try? c.decode(Bool.self, forKey: .shouldStore)) ?? true
        self.folderID = (try? c.decode(String.self, forKey: .folderID)) ?? "projects"
        self.documentTitle = (try? c.decode(String.self, forKey: .documentTitle)) ?? "智能扫描增量记忆"
        self.sectionHeading = (try? c.decode(String.self, forKey: .sectionHeading)) ?? "最新扫描沉淀"
        self.lead = (try? c.decode(String.self, forKey: .lead)) ?? ""
        self.detail = (try? c.decode(String.self, forKey: .detail)) ?? ""
        self.source = (try? c.decode(String.self, forKey: .source)) ?? "AI 06:00 晨间扫描"
        self.reason = try? c.decodeIfPresent(String.self, forKey: .reason)
    }
}

/// AI 个人长期记忆与每日记忆持久化中枢
@MainActor
public final class ExamMemoryStore: ObservableObject {
    public static let shared = ExamMemoryStore()

    @Published public private(set) var memories: [ExamMemoryItem] = []
    @Published public private(set) var diaries: [DailyStudyDiary] = []
    @Published public private(set) var activities: [AppStudyActivitySegment] = []
    @Published public private(set) var folders: [MemoryFolder] = []
    @Published public private(set) var documents: [MemoryDocument] = []
    @Published public private(set) var userPortrait: UserMemoryPortrait
    @Published public var selectedSubjectFilter: String? = nil

    /// 通用实体生命周期状态表（key 为小写归一化实体词；默认空表，通过对话、工具或 UI 动态登记）
    @Published public private(set) var entityLifecycleRegistry: [String: MemoryLifecycleStatus] = [:]

    /// 只增不改（Append-only）的记忆演化审计事件流（第1章 1.3 节 & 第3章 3.1.2 节）
    @Published public private(set) var eventLog: [MemoryEventLogEntry] = []

    /// 持久化按单次改动版本快照列表（支持跨重启逐次精准回滚，最多保留 30 个版本）
    @Published public private(set) var mutationRevisions: [MemoryMutationRevision] = []

    /// 独立 Reviewer 拦截的待人工审批冲突记忆提案
    @Published public private(set) var pendingMemoryReviews: [PendingMemoryReviewItem] = []

    /// 最近一次睡眠学习（Sleep Learning）整理报告
    @Published public private(set) var lastSleepReport: MemorySleepConsolidationReport? = nil

    /// 用户撤回/删除内容的归一化指纹黑名单（AGH user-revoked：禁止 AI 重复提案已撤回内容）
    @Published public private(set) var revokedContentHashes: Set<String> = []

    private let memoriesFileName = "ai_personal_context_memories.json"
    private let diariesFileName = "daily_memories_v3.json"
    private let activitiesFileName = "daily_app_activities.json"
    private let documentsFileName = "memory_folder_documents_v1.json"
    private let portraitFileName = "user_memory_portrait_v1.json"
    private let lifecycleFileName = "memory_entity_lifecycle_v1.json"
    private let eventLogFileName = "memory_append_only_events_v1.jsonl"
    private let revisionsFileName = "memory_revisions_v1.json"
    private let pendingReviewsFileName = "pending_memory_reviews_v1.json"
    private let revokedHashesFileName = "memory_revoked_hashes_v1.json"

    private let customDirectory: URL?

    private var storageDirectory: URL? {
        if let customDirectory {
            try? FileManager.default.createDirectory(at: customDirectory, withIntermediateDirectories: true)
            return customDirectory
        }
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = appSupport.appendingPathComponent("TodayFocus", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public init(directory: URL? = nil) {
        self.customDirectory = directory
        self.folders = Self.defaultFolders()
        self.userPortrait = Self.defaultUserPortrait()
        loadData()
        seedSampleDataIfEmpty()
        seedFolderDocumentsIfEmpty()
        sanitizeArchivedProjectsState()
    }

    // MARK: - Persistence

    public func loadData() {
        guard let dir = storageDirectory else { return }
        let memURL = dir.appendingPathComponent(memoriesFileName)
        if let data = try? Data(contentsOf: memURL),
           let loaded = try? JSONDecoder().decode([ExamMemoryItem].self, from: data) {
            self.memories = loaded
        }

        let diaryURL = dir.appendingPathComponent(diariesFileName)
        if let data = try? Data(contentsOf: diaryURL),
           let loaded = try? JSONDecoder().decode([DailyStudyDiary].self, from: data) {
            self.diaries = loaded
        }

        let actURL = dir.appendingPathComponent(activitiesFileName)
        if let data = try? Data(contentsOf: actURL),
           let loaded = try? JSONDecoder().decode([AppStudyActivitySegment].self, from: data) {
            self.activities = loaded
        }

        let docURL = dir.appendingPathComponent(documentsFileName)
        if let data = try? Data(contentsOf: docURL),
           let loaded = try? JSONDecoder().decode([MemoryDocument].self, from: data),
           !loaded.isEmpty {
            self.documents = loaded
        }

        let portraitURL = dir.appendingPathComponent(portraitFileName)
        if let data = try? Data(contentsOf: portraitURL),
           let loaded = try? JSONDecoder().decode(UserMemoryPortrait.self, from: data) {
            self.userPortrait = loaded
        }

        let lifecycleURL = dir.appendingPathComponent(lifecycleFileName)
        if let data = try? Data(contentsOf: lifecycleURL),
           let loaded = try? JSONDecoder().decode([String: MemoryLifecycleStatus].self, from: data) {
            self.entityLifecycleRegistry = loaded
        }

        let revURL = dir.appendingPathComponent(revisionsFileName)
        if let data = try? Data(contentsOf: revURL),
           let loaded = try? JSONDecoder().decode([MemoryMutationRevision].self, from: data) {
            self.mutationRevisions = loaded
        }

        let pendingURL = dir.appendingPathComponent(pendingReviewsFileName)
        if let data = try? Data(contentsOf: pendingURL),
           let loaded = try? JSONDecoder().decode([PendingMemoryReviewItem].self, from: data) {
            self.pendingMemoryReviews = loaded
        }

        let revokedURL = dir.appendingPathComponent(revokedHashesFileName)
        if let data = try? Data(contentsOf: revokedURL),
           let loaded = try? JSONDecoder().decode(Set<String>.self, from: data) {
            self.revokedContentHashes = loaded
        }

        let eventURL = dir.appendingPathComponent(eventLogFileName)
        if let rawText = try? String(contentsOf: eventURL, encoding: .utf8) {
            let decoder = JSONDecoder()
            let entries = rawText
                .split(separator: "\n")
                .compactMap { line -> MemoryEventLogEntry? in
                    guard let lineData = line.data(using: .utf8) else { return nil }
                    return try? decoder.decode(MemoryEventLogEntry.self, from: lineData)
                }
            self.eventLog = entries
        }
    }

    public func saveData() {
        guard let dir = storageDirectory else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted

        let memURL = dir.appendingPathComponent(memoriesFileName)
        if let data = try? encoder.encode(memories) {
            try? data.write(to: memURL, options: .atomic)
        }

        let diaryURL = dir.appendingPathComponent(diariesFileName)
        if let data = try? encoder.encode(diaries) {
            try? data.write(to: diaryURL, options: .atomic)
        }

        let actURL = dir.appendingPathComponent(activitiesFileName)
        if let data = try? encoder.encode(activities) {
            try? data.write(to: actURL, options: .atomic)
        }

        let docURL = dir.appendingPathComponent(documentsFileName)
        if let data = try? encoder.encode(documents) {
            try? data.write(to: docURL, options: .atomic)
        }

        let portraitURL = dir.appendingPathComponent(portraitFileName)
        if let data = try? encoder.encode(userPortrait) {
            try? data.write(to: portraitURL, options: .atomic)
        }

        let lifecycleURL = dir.appendingPathComponent(lifecycleFileName)
        if let data = try? encoder.encode(entityLifecycleRegistry) {
            try? data.write(to: lifecycleURL, options: .atomic)
        }

        let revURL = dir.appendingPathComponent(revisionsFileName)
        if let data = try? encoder.encode(mutationRevisions) {
            try? data.write(to: revURL, options: .atomic)
        }

        let pendingURL = dir.appendingPathComponent(pendingReviewsFileName)
        if let data = try? encoder.encode(pendingMemoryReviews) {
            try? data.write(to: pendingURL, options: .atomic)
        }

        let revokedURL = dir.appendingPathComponent(revokedHashesFileName)
        if let data = try? encoder.encode(revokedContentHashes) {
            try? data.write(to: revokedURL, options: .atomic)
        }
    }

    /// 在状态变更前记录单次变更版本快照（持久化存储，重启后依然可按单次改动精确回滚）
    @discardableResult
    public func recordMutationRevision(operation: String, summary: String, affectedEntity: String) -> MemoryMutationRevision {
        let rev = MemoryMutationRevision(
            operation: operation,
            summary: PerceptionExclusionManager.shared.sanitizeSensitiveText(summary),
            affectedEntity: affectedEntity,
            documentsSnapshot: documents,
            memoriesSnapshot: memories,
            portraitSnapshot: userPortrait,
            lifecycleRegistrySnapshot: entityLifecycleRegistry
        )
        mutationRevisions.insert(rev, at: 0)
        if mutationRevisions.count > 30 {
            mutationRevisions.removeLast(mutationRevisions.count - 30)
        }
        return rev
    }

    /// 回滚至指定的单次历史版本（同时在 Append-only 事件流记录回滚事件）
    @discardableResult
    public func rollbackToRevision(id revisionId: String) -> Bool {
        guard let idx = mutationRevisions.firstIndex(where: { $0.revisionId == revisionId }) else {
            return false
        }
        let targetRev = mutationRevisions[idx]
        self.documents = targetRev.documentsSnapshot
        self.memories = targetRev.memoriesSnapshot
        self.userPortrait = targetRev.portraitSnapshot
        self.entityLifecycleRegistry = targetRev.lifecycleRegistrySnapshot
        mutationRevisions.removeSubrange(0...idx)

        appendMemoryEvent(
            eventType: "rollback_revision",
            entityKeyword: targetRev.affectedEntity,
            summary: "已回滚版本 \(targetRev.revisionId)（\(targetRev.operation): \(targetRev.summary)）",
            source: "版本回滚控制",
            newValue: targetRev.revisionId
        )
        saveData()
        return true
    }

    /// 回滚最近一次变更版本
    @discardableResult
    public func rollbackLastRevision() -> Bool {
        guard let latest = mutationRevisions.first else { return false }
        return rollbackToRevision(id: latest.revisionId)
    }

    /// 计算版本快照与当前（或其前驱）之间的详细变更 Diff（nanobot / dream-log 启发）
    public func diff(for revision: MemoryMutationRevision, compareWithCurrent: Bool = true) -> MemoryRevisionDiff {
        let currentDocs = self.documents
        let currentMems = self.memories
        let currentPortrait = self.userPortrait
        let currentLifecycle = self.entityLifecycleRegistry

        let snapDocs = revision.documentsSnapshot
        let snapMems = revision.memoriesSnapshot
        let snapPortrait = revision.portraitSnapshot
        let snapLifecycle = revision.lifecycleRegistrySnapshot

        let currentDocMap = Dictionary(uniqueKeysWithValues: currentDocs.map { ($0.id, $0) })
        let snapDocMap = Dictionary(uniqueKeysWithValues: snapDocs.map { ($0.id, $0) })

        var addedTitles: [String] = []
        var removedTitles: [String] = []
        var modifiedTitles: [String] = []

        for (id, snapDoc) in snapDocMap {
            if let curr = currentDocMap[id] {
                if curr.title != snapDoc.title || curr.sections != snapDoc.sections {
                    modifiedTitles.append(snapDoc.title)
                }
            } else {
                addedTitles.append(snapDoc.title)
            }
        }
        for (id, currDoc) in currentDocMap where snapDocMap[id] == nil {
            removedTitles.append(currDoc.title)
        }

        let currentMemMap = Dictionary(uniqueKeysWithValues: currentMems.map { ($0.id, $0) })
        let snapMemMap = Dictionary(uniqueKeysWithValues: snapMems.map { ($0.id, $0) })
        var addedMems: [String] = []
        var removedMems: [String] = []

        for (id, snapMem) in snapMemMap where currentMemMap[id] == nil {
            addedMems.append(snapMem.topic)
        }
        for (id, currMem) in currentMemMap where snapMemMap[id] == nil {
            removedMems.append(currMem.topic)
        }

        let portraitModified = (snapPortrait.summaryParagraphs != currentPortrait.summaryParagraphs || snapPortrait.title != currentPortrait.title)

        var lifecycleChanges: [String] = []
        for (key, snapStatus) in snapLifecycle {
            if let currStatus = currentLifecycle[key], currStatus != snapStatus {
                lifecycleChanges.append("\(key): \(currStatus.rawValue) ➔ \(snapStatus.rawValue)")
            }
        }

        return MemoryRevisionDiff(
            revisionId: revision.revisionId,
            timestamp: revision.timestamp,
            operation: revision.operation,
            summary: revision.summary,
            affectedEntity: revision.affectedEntity,
            addedDocumentTitles: addedTitles,
            removedDocumentTitles: removedTitles,
            modifiedDocumentTitles: modifiedTitles,
            addedMemoryTopics: addedMems,
            removedMemoryTopics: removedMems,
            isPortraitModified: portraitModified,
            lifecycleChanges: lifecycleChanges
        )
    }

    /// 只增不改（Append-only）追加记忆演化事件（单行 JSONL 追加写，携带结构化载荷用于状态重放）
    public func appendMemoryEvent(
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
        let sanitizedSummary = PerceptionExclusionManager.shared.sanitizeSensitiveText(summary)
        let sanitizedDetail = detail.map { PerceptionExclusionManager.shared.sanitizeSensitiveText($0) }
        let entry = MemoryEventLogEntry(
            eventType: eventType,
            entityKeyword: entityKeyword,
            summary: sanitizedSummary,
            source: source,
            previousValue: previousValue,
            newValue: newValue,
            folderID: folderID,
            documentTitle: documentTitle,
            sectionHeading: sectionHeading,
            lead: lead,
            detail: sanitizedDetail,
            lifecycleStatus: lifecycleStatus
        )
        eventLog.append(entry)
        if eventLog.count > 1000 {
            eventLog.removeFirst(eventLog.count - 1000)
        }
        guard let dir = storageDirectory,
              let lineData = try? JSONEncoder().encode(entry),
              var lineStr = String(data: lineData, encoding: .utf8) else { return }
        lineStr += "\n"
        let eventURL = dir.appendingPathComponent(eventLogFileName)
        if let handle = try? FileHandle(forWritingTo: eventURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            if let data = lineStr.data(using: .utf8) {
                try? handle.write(contentsOf: data)
            }
        } else {
            try? lineStr.write(to: eventURL, atomically: true, encoding: .utf8)
        }
    }

    /// 判断文本是否命中任何处于 archived / rejected 状态的实体（通用状态机，替代硬编码）
    public func isTextMatchingArchivedEntity(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        let lower = text.lowercased()
        for (kw, status) in entityLifecycleRegistry where (status == .archived || status == .rejected) {
            if !kw.isEmpty && lower.contains(kw) {
                return true
            }
        }
        return false
    }

    /// 更新实体在生命周期注册表中的状态，记录可回滚版本并写入 Append-only 事件流
    public func setEntityLifecycleStatus(
        keyword: String,
        status: MemoryLifecycleStatus,
        reason: String,
        source: String = "用户状态变更"
    ) {
        let cleanKW = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanKW.isEmpty else { return }
        recordMutationRevision(
            operation: "lifecycle_change",
            summary: "将实体「\(cleanKW)」置为 \(status.rawValue)",
            affectedEntity: cleanKW
        )
        let oldStatus = entityLifecycleRegistry[cleanKW]?.rawValue
        entityLifecycleRegistry[cleanKW] = status
        appendMemoryEvent(
            eventType: "lifecycle_change",
            entityKeyword: cleanKW,
            summary: reason,
            source: source,
            previousValue: oldStatus,
            newValue: status.rawValue,
            lifecycleStatus: status
        )
        if status == .archived || status == .rejected {
            sanitizeArchivedProjectsState()
        } else {
            saveData()
        }
    }

    // MARK: - 事件溯源状态重放（Event-Sourced Replay，第1章 1.3 节 只增不改）

    /// 从 Append-only 事件流确定性重放重建生命周期与关键文档状态（非破坏性核验，可选应用至当前状态）
    @discardableResult
    public func rebuildStateFromEventLog(applyToLiveState: Bool = false) -> EventReplayResult {
        var replayedRegistry: [String: MemoryLifecycleStatus] = [:]
        var replayedDocs: [MemoryDocument] = Self.starterDocumentsTemplate()

        for entry in eventLog {
            switch entry.eventType {
            case "lifecycle_change":
                let kw = entry.entityKeyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if !kw.isEmpty {
                    if let st = entry.lifecycleStatus ?? entry.newValue.flatMap({ MemoryLifecycleStatus(rawValue: $0) }) {
                        replayedRegistry[kw] = st
                    }
                }
            case "memory_upsert", "consultant_memory_upsert":
                guard let docTitle = entry.documentTitle, !docTitle.isEmpty,
                      let detailText = entry.detail, !detailText.isEmpty else { continue }
                let folder = entry.folderID ?? "projects"
                let heading = entry.sectionHeading ?? "事件重放增量"
                let lead = entry.lead ?? entry.entityKeyword
                let bullet = MemoryBulletItem(lead: lead, detail: detailText)
                if let idx = replayedDocs.firstIndex(where: { $0.title.caseInsensitiveCompare(docTitle) == .orderedSame }) {
                    if let secIdx = replayedDocs[idx].sections.firstIndex(where: { $0.heading == heading }) {
                        if !lead.isEmpty, let bIdx = replayedDocs[idx].sections[secIdx].bullets.firstIndex(where: { $0.lead == lead }) {
                            replayedDocs[idx].sections[secIdx].bullets[bIdx] = bullet
                        } else {
                            replayedDocs[idx].sections[secIdx].bullets.insert(bullet, at: 0)
                        }
                    } else {
                        replayedDocs[idx].sections.append(MemoryDocumentSection(heading: heading, bullets: [bullet]))
                    }
                    replayedDocs[idx].updatedAt = entry.timestamp
                } else {
                    replayedDocs.insert(MemoryDocument(
                        id: "replay-\(UUID().uuidString.prefix(8).lowercased())",
                        folderID: folder,
                        title: docTitle,
                        updatedLabel: "重放重建",
                        authorName: "Today",
                        sections: [MemoryDocumentSection(heading: heading, bullets: [bullet])],
                        updatedAt: entry.timestamp
                    ), at: 0)
                }
            case "document_deleted":
                if let docTitle = entry.documentTitle {
                    replayedDocs.removeAll { $0.title == docTitle || $0.id == docTitle }
                }
            default:
                break
            }
        }

        // 若生命周期存在归档/拒绝实体，重放阶段同步执行净化过滤
        let archivedKWs = replayedRegistry.filter { $0.value == .archived || $0.value == .rejected }.map(\.key)
        if !archivedKWs.isEmpty {
            replayedDocs.removeAll { doc in
                archivedKWs.contains { doc.title.lowercased().contains($0) || doc.id.lowercased().contains($0) }
            }
        }

        if applyToLiveState {
            recordMutationRevision(operation: "event_replay_restore", summary: "从事件日志重放恢复状态", affectedEntity: "system")
            self.entityLifecycleRegistry = replayedRegistry
            if !replayedDocs.isEmpty {
                self.documents = replayedDocs
            }
            sanitizeArchivedProjectsState()
            saveData()
        }

        let liveArchived = Set(entityLifecycleRegistry.filter { $0.value == .archived || $0.value == .rejected }.map(\.key))
        let replayedArchived = Set(replayedRegistry.filter { $0.value == .archived || $0.value == .rejected }.map(\.key))
        let consistent = (liveArchived == replayedArchived) || (eventLog.isEmpty && liveArchived.isEmpty)

        return EventReplayResult(
            eventsProcessed: eventLog.count,
            reconstructedLifecycleCount: replayedRegistry.count,
            reconstructedArchivedCount: replayedArchived.count,
            reconstructedDocumentsCount: replayedDocs.count,
            reconstructedMemoriesCount: memories.count,
            isConsistentWithLiveState: consistent,
            detail: consistent
                ? "事件流重放与实时状态一致（已处理 \(eventLog.count) 条事件，归档实体 \(replayedArchived.count) 个）"
                : "事件流重放发现差异（日志归档 \(replayedArchived.count) vs 实时归档 \(liveArchived.count)）"
        )
    }

    public func verifyEventLogConsistency() -> EventReplayResult {
        rebuildStateFromEventLog(applyToLiveState: false)
    }

    // MARK: - Folder & Document Operations

    /// 获取某个文件夹下的所有记忆文档（含每日记忆动态映射）
    public func documents(in folderID: String) -> [MemoryDocument] {
        if folderID == "daily-memories" {
            let customDocs = documents.filter { $0.folderID == folderID }
            let diaryDocs = dailyMemoryDocuments()
            return customDocs + diaryDocs
        }
        return documents.filter { $0.folderID == folderID }
    }

    /// 文件夹内的文档项数
    public func itemCount(for folderID: String) -> Int {
        documents(in: folderID).count
    }

    /// 将每日记忆（含今天实时聚合与 22:00 晚报归档）转换为统一文档卡片
    private func dailyMemoryDocuments() -> [MemoryDocument] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        var allDiaries: [DailyStudyDiary] = []

        if let todayDiary = liveOrRecordedDiary(for: today) {
            allDiaries.append(todayDiary)
        }
        for d in diaries where !calendar.isDate(d.date, inSameDayAs: today) {
            allDiaries.append(d)
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"

        return allDiaries.map { diary in
            let isToday = calendar.isDateInToday(diary.date)
            let isYesterday = calendar.isDateInYesterday(diary.date)
            let slug = formatter.string(from: diary.date)
            let updatedText = isToday ? "更新于 今天" : (isYesterday ? "更新于 昨天" : "更新于 \(slug)")

            var sections: [MemoryDocumentSection] = [
                MemoryDocumentSection(
                    heading: "当日记忆摘要",
                    paragraphs: [diary.aiReviewReport],
                    bullets: []
                )
            ]

            if !diary.breakthroughKeypoints.isEmpty {
                sections.append(
                    MemoryDocumentSection(
                        heading: "关键进展与推进节点",
                        bullets: diary.breakthroughKeypoints.map { point in
                            MemoryBulletItem(lead: "核心进展", detail: "\(point) | 来源：Today 感知与晚报归档")
                        }
                    )
                )
            }

            if !diary.subjectMinutes.isEmpty {
                let sorted = diary.subjectMinutes.sorted { $0.value > $1.value }
                sections.append(
                    MemoryDocumentSection(
                        heading: "时间轨迹分布",
                        bullets: sorted.map { item in
                            MemoryBulletItem(lead: item.key, detail: "累计投入 \(item.value) 分钟 | 来源：Device")
                        }
                    )
                )
            }

            return MemoryDocument(
                id: "daily-\(slug)",
                folderID: "daily-memories",
                title: isToday ? "today-memory (\(slug))" : "daily-memory-\(slug)",
                updatedLabel: updatedText,
                authorName: "Today",
                sections: sections,
                updatedAt: diary.createdAt
            )
        }
    }

    /// 新增记忆文档到指定文件夹
    public func addDocument(
        folderID: String,
        title: String,
        sectionHeading: String,
        contentText: String,
        sourceTag: String
    ) {
        let lines = contentText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let isUserManualSource = sourceTag.isEmpty || sourceTag == "Device" || sourceTag.contains("手动")
        let bullets: [MemoryBulletItem] = lines.map { line in
            let cleaned = line.replacingOccurrences(of: "^[•\\-\\*]\\s*", with: "", options: .regularExpression)
            if let colonRange = cleaned.range(of: "：") ?? cleaned.range(of: ":") {
                let lead = String(cleaned[..<colonRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                var detail = String(cleaned[colonRange.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !sourceTag.isEmpty && !detail.contains("来源：") {
                    detail += " | 来源：\(sourceTag)"
                }
                if isUserManualSource {
                    clearRevocationHashes(lead: lead, detail: detail)
                }
                return MemoryBulletItem(lead: lead, detail: detail, editedByHuman: isUserManualSource, lastVerifiedAt: Date())
            } else {
                let detail = (!sourceTag.isEmpty && !cleaned.contains("来源："))
                    ? "\(cleaned) | 来源：\(sourceTag)"
                    : cleaned
                if isUserManualSource {
                    clearRevocationHashes(lead: "", detail: detail)
                }
                return MemoryBulletItem(lead: "", detail: detail, editedByHuman: isUserManualSource, lastVerifiedAt: Date())
            }
        }

        let section = MemoryDocumentSection(
            heading: sectionHeading.isEmpty ? "核心记忆条目" : sectionHeading,
            paragraphs: bullets.isEmpty ? [contentText] : [],
            bullets: bullets
        )

        let doc = MemoryDocument(
            folderID: folderID,
            title: title,
            updatedLabel: "更新于 刚刚",
            authorName: "Today",
            sections: [section],
            updatedAt: Date()
        )
        recordMutationRevision(operation: "add_document", summary: "新增文档「\(title)」", affectedEntity: title)
        documents.insert(doc, at: 0)
        appendMemoryEvent(
            eventType: "memory_upsert",
            entityKeyword: title,
            summary: "新增记忆文档「\(title)」",
            source: sourceTag.isEmpty ? "手动录入" : sourceTag,
            newValue: contentText,
            folderID: folderID,
            documentTitle: title,
            sectionHeading: section.heading,
            lead: bullets.first?.lead ?? title,
            detail: bullets.first?.detail ?? contentText
        )
        saveData()
    }

    /// 删除指定记忆文档（支持按 id 或 title 匹配，自动留存可回滚版本并写入撤回指纹防重提）
    public func deleteDocument(id: String) {
        guard let target = documents.first(where: { $0.id == id || $0.title == id }) else { return }
        recordMutationRevision(operation: "delete_document", summary: "删除文档「\(target.title)」", affectedEntity: target.title)
        for sec in target.sections {
            for b in sec.bullets {
                recordRevocationHashes(lead: b.lead, detail: b.detail)
            }
        }
        documents.removeAll { $0.id == id || $0.title == id }
        appendMemoryEvent(
            eventType: "document_deleted",
            entityKeyword: target.title,
            summary: "删除记忆文档「\(target.title)」（已登记内容撤回保护）",
            source: "文档删除",
            previousValue: target.title,
            documentTitle: target.title
        )
        saveData()
    }

    private func recordRevocationHashes(lead: String, detail: String) {
        for hash in MemoryProposalReviewer.candidateRevocationHashes(lead: lead, detail: detail) {
            revokedContentHashes.insert(hash)
        }
    }

    private func clearRevocationHashes(lead: String, detail: String) {
        for hash in MemoryProposalReviewer.candidateRevocationHashes(lead: lead, detail: detail) {
            revokedContentHashes.remove(hash)
        }
    }

    internal func clearRevocationHashesForTesting(lead: String = "", detail: String) {
        clearRevocationHashes(lead: lead, detail: detail)
        saveData()
    }

    /// 将 06:00 / 22:00 / 参谋提炼的增量记忆经 Proposer-Reviewer 双路审校后去重合并入库（冲突或人类编辑条目进入待确认队列）
    @discardableResult
    public func upsertScannedMemoryCandidates(
        _ candidates: [ScannedMemoryCandidate],
        bypassReviewer: Bool = false,
        userExclusions: [String]? = nil,
        allowOverwriteHumanEdits: Bool = false
    ) -> Int {
        let validFolderIDs: Set<String> = [
            "voice-notes", "work", "projects", "people", "life",
            "interests", "goals", "finance", "about-user",
            "assistant-persona", "daily-memories"
        ]
        let activeExclusions = userExclusions ?? []
        var approvedCandidates: [ScannedMemoryCandidate] = []
        var queuedReviewCount = 0

        for candidate in candidates {
            guard candidate.shouldStore else { continue }
            let cleanDetail = candidate.detail.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanTitle = candidate.documentTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanDetail.isEmpty, !cleanTitle.isEmpty else { continue }

            if bypassReviewer {
                if !allowOverwriteHumanEdits {
                    let hashes = MemoryProposalReviewer.candidateRevocationHashes(lead: candidate.lead, detail: cleanDetail)
                    if hashes.contains(where: { revokedContentHashes.contains($0) }) {
                        continue
                    }
                }
                approvedCandidates.append(candidate)
                continue
            }

            let decision = MemoryProposalReviewer.reviewSynchronously(
                candidate: candidate,
                existingDocuments: documents,
                lifecycleRegistry: entityLifecycleRegistry,
                userExclusionKeywords: activeExclusions,
                revokedContentHashes: revokedContentHashes
            )
            if decision.approved {
                approvedCandidates.append(candidate)
            } else if decision.requiresHumanApproval {
                let duplicatePending = pendingMemoryReviews.contains { existing in
                    existing.documentTitle.caseInsensitiveCompare(cleanTitle) == .orderedSame &&
                    existing.lead.caseInsensitiveCompare(candidate.lead) == .orderedSame &&
                    existing.proposedDetail == cleanDetail
                }
                if !duplicatePending {
                    let pendingItem = PendingMemoryReviewItem(
                        folderID: candidate.folderID,
                        documentTitle: cleanTitle,
                        sectionHeading: candidate.sectionHeading.isEmpty ? "AI 扫描增量沉淀" : candidate.sectionHeading,
                        lead: candidate.lead,
                        proposedDetail: cleanDetail,
                        existingDetail: decision.existingConflictingDetail,
                        source: candidate.source,
                        reviewReason: decision.reason
                    )
                    pendingMemoryReviews.insert(pendingItem, at: 0)
                    queuedReviewCount += 1
                    appendMemoryEvent(
                        eventType: "memory_review_queued",
                        entityKeyword: candidate.lead.isEmpty ? cleanTitle : candidate.lead,
                        summary: "记忆写入进入人工复核队列：\(decision.reason)",
                        source: candidate.source.isEmpty ? "Proposer-Reviewer" : candidate.source,
                        previousValue: decision.existingConflictingDetail,
                        newValue: cleanDetail
                    )
                }
            }
        }

        if approvedCandidates.isEmpty {
            if queuedReviewCount > 0 { saveData() }
            return 0
        }

        recordMutationRevision(
            operation: "upsert_memories",
            summary: "增量更新 \(approvedCandidates.count) 条记忆候选（\(approvedCandidates.first?.documentTitle ?? "")）",
            affectedEntity: approvedCandidates.first?.documentTitle ?? "memory"
        )
        var updatedOrAddedCount = 0

        for candidate in approvedCandidates {
            let cleanDetail = PerceptionExclusionManager.shared.sanitizeSensitiveText(
                candidate.detail.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            let cleanTitle = candidate.documentTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanDetail.isEmpty, !cleanTitle.isEmpty else { continue }

            let rawFolder = candidate.folderID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let folderID: String
            if validFolderIDs.contains(rawFolder) {
                folderID = rawFolder
            } else if rawFolder.contains("research") || rawFolder.contains("project") {
                folderID = "projects"
            } else if rawFolder.contains("goal") || rawFolder.contains("exam") {
                folderID = "goals"
            } else if rawFolder.contains("person") || rawFolder.contains("people") || rawFolder.contains("collab") {
                folderID = "people"
            } else if rawFolder.contains("work") {
                folderID = "work"
            } else {
                folderID = "projects"
            }

            let cleanLead = candidate.lead.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanHeading = candidate.sectionHeading.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "AI 扫描增量沉淀"
                : candidate.sectionHeading.trimmingCharacters(in: .whitespacesAndNewlines)
            let sourceText = candidate.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "AI 晨间感知扫描"
                : candidate.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let initialRefs = MemoryProposalReviewer.extractSourceCitations(from: cleanDetail)
            let defaultFormattedDetail = cleanDetail.contains("来源：")
                ? cleanDetail
                : "\(cleanDetail) | 来源：\(sourceText)"

            var newBullet = MemoryBulletItem(
                lead: cleanLead,
                detail: defaultFormattedDetail,
                sourceRefs: initialRefs.isEmpty ? [sourceText] : initialRefs
            )
            var previousDetailValue: String?
            let changeTimestamp = Self.changeLogTimestampString()

            if let docIndex = documents.firstIndex(where: {
                $0.title.caseInsensitiveCompare(cleanTitle) == .orderedSame ||
                $0.id.caseInsensitiveCompare(cleanTitle) == .orderedSame
            }) {
                var doc = documents[docIndex]
                // 检查是否已存在完全一致的条目
                let alreadyExactMatch = doc.sections.contains { sec in
                    sec.bullets.contains { b in
                        b.lead == cleanLead && b.detail == defaultFormattedDetail
                    }
                }
                if alreadyExactMatch { continue }

                var actionVerb = "新增"
                if let secIdx = doc.sections.firstIndex(where: { $0.heading == cleanHeading }) {
                    if !cleanLead.isEmpty,
                       let bulletIdx = doc.sections[secIdx].bullets.firstIndex(where: { $0.lead == cleanLead }) {
                        let oldBullet = doc.sections[secIdx].bullets[bulletIdx]
                        if oldBullet.editedByHuman && !allowOverwriteHumanEdits {
                            continue
                        }
                        previousDetailValue = oldBullet.detail
                        let merged = MemoryProposalReviewer.mergePreservedSourceDetail(
                            newDetail: cleanDetail,
                            newSource: sourceText,
                            existingDetail: oldBullet.detail,
                            existingSourceRefs: oldBullet.sourceRefs
                        )
                        newBullet = MemoryBulletItem(
                            id: oldBullet.id,
                            lead: cleanLead,
                            detail: merged.formattedDetail,
                            sourceRefs: merged.mergedRefs,
                            editedByHuman: allowOverwriteHumanEdits ? oldBullet.editedByHuman : false,
                            lastVerifiedAt: Date()
                        )
                        doc.sections[secIdx].bullets[bulletIdx] = newBullet
                        actionVerb = "更新"
                    } else {
                        doc.sections[secIdx].bullets.insert(newBullet, at: 0)
                        Self.compactOversizedBullets(&doc.sections[secIdx].bullets, timestamp: changeTimestamp)
                    }
                } else if !doc.sections.isEmpty {
                    if !cleanLead.isEmpty,
                       let bulletIdx = doc.sections[0].bullets.firstIndex(where: { $0.lead == cleanLead }) {
                        let oldBullet = doc.sections[0].bullets[bulletIdx]
                        if oldBullet.editedByHuman && !allowOverwriteHumanEdits {
                            continue
                        }
                        previousDetailValue = oldBullet.detail
                        let merged = MemoryProposalReviewer.mergePreservedSourceDetail(
                            newDetail: cleanDetail,
                            newSource: sourceText,
                            existingDetail: oldBullet.detail,
                            existingSourceRefs: oldBullet.sourceRefs
                        )
                        newBullet = MemoryBulletItem(
                            id: oldBullet.id,
                            lead: cleanLead,
                            detail: merged.formattedDetail,
                            sourceRefs: merged.mergedRefs,
                            editedByHuman: allowOverwriteHumanEdits ? oldBullet.editedByHuman : false,
                            lastVerifiedAt: Date()
                        )
                        doc.sections[0].bullets[bulletIdx] = newBullet
                        actionVerb = "更新"
                    } else {
                        doc.sections[0].bullets.insert(newBullet, at: 0)
                        Self.compactOversizedBullets(&doc.sections[0].bullets, timestamp: changeTimestamp)
                    }
                } else {
                    doc.sections = [MemoryDocumentSection(heading: cleanHeading, bullets: [newBullet])]
                }

                // 应用层自动记账 Change Log（绝不由 LLM 伪造，最多保留最近 20 条变更记录）
                var logs = doc.changeLog ?? []
                let leadLabel = cleanLead.isEmpty ? "正文" : cleanLead
                logs.insert("[\(changeTimestamp)] \(actionVerb)「\(leadLabel)」(来源：\(sourceText))", at: 0)
                if logs.count > 20 {
                    logs.removeLast(logs.count - 20)
                }
                doc.changeLog = logs
                doc.updatedLabel = "更新于 今天"
                doc.updatedAt = Date()
                documents[docIndex] = doc
                updatedOrAddedCount += 1
            } else {
                let leadLabel = cleanLead.isEmpty ? "初始条目" : cleanLead
                let newDoc = MemoryDocument(
                    id: "scan-\(UUID().uuidString.prefix(8).lowercased())",
                    folderID: folderID,
                    title: cleanTitle,
                    updatedLabel: "更新于 今天",
                    authorName: "Today",
                    sections: [
                        MemoryDocumentSection(
                            heading: cleanHeading,
                            bullets: [newBullet]
                        )
                    ],
                    updatedAt: Date(),
                    changeLog: ["[\(changeTimestamp)] 创建文档并写入「\(leadLabel)」(来源：\(sourceText))"]
                )
                documents.insert(newDoc, at: 0)
                updatedOrAddedCount += 1
            }

            // 同步更新或插入到个人长期记忆条目列表 (memories)
            let memoryTopic = cleanLead.isEmpty ? cleanTitle : "\(cleanTitle) · \(cleanLead)"
            let mappedSubject: String
            switch folderID {
            case "projects", "work":
                mappedSubject = PersonalMemoryCategory.research.rawValue
            case "people":
                mappedSubject = PersonalMemoryCategory.collaborators.rawValue
            case "goals":
                mappedSubject = PersonalMemoryCategory.scheduleAndGoals.rawValue
            case "life":
                mappedSubject = PersonalMemoryCategory.habitsAndPreferences.rawValue
            default:
                mappedSubject = PersonalMemoryCategory.ecosystemContext.rawValue
            }
            if let memIdx = memories.firstIndex(where: { $0.topic == memoryTopic }) {
                if !memories[memIdx].editedByHuman || allowOverwriteHumanEdits {
                    memories[memIdx].coreConcept = cleanDetail
                    memories[memIdx].trapAndMistake = "来源：\(sourceText)"
                    memories[memIdx].updatedAt = Date()
                    memories[memIdx].lastVerifiedAt = Date()
                }
            } else {
                let item = ExamMemoryItem(
                    subject: mappedSubject,
                    topic: memoryTopic,
                    coreConcept: cleanDetail,
                    trapAndMistake: "来源：\(sourceText)",
                    masteryLevel: 0.92,
                    reviewCount: 1,
                    nextReviewDate: Date(),
                    isPinned: folderID == "projects" || folderID == "goals",
                    editedByHuman: false,
                    lastVerifiedAt: Date()
                )
                memories.insert(item, at: 0)
            }

            appendMemoryEvent(
                eventType: "memory_upsert",
                entityKeyword: cleanLead.isEmpty ? cleanTitle : cleanLead,
                summary: cleanDetail,
                source: sourceText,
                previousValue: previousDetailValue,
                newValue: newBullet.detail,
                folderID: folderID,
                documentTitle: cleanTitle,
                sectionHeading: cleanHeading,
                lead: cleanLead,
                detail: newBullet.detail
            )
        }

        if updatedOrAddedCount > 0 || queuedReviewCount > 0 {
            saveData()
        }
        return updatedOrAddedCount
    }

    /// 批准一条冲突待确认记忆写入并立即应用到记忆库（人工确认允许覆盖并解除同类撤回保护）
    @discardableResult
    public func approvePendingMemoryReview(id reviewID: UUID) -> Bool {
        guard let idx = pendingMemoryReviews.firstIndex(where: { $0.id == reviewID }) else { return false }
        let item = pendingMemoryReviews[idx]
        pendingMemoryReviews.remove(at: idx)
        clearRevocationHashes(lead: item.lead, detail: item.proposedDetail)
        let candidate = ScannedMemoryCandidate(
            shouldStore: true,
            folderID: item.folderID,
            documentTitle: item.documentTitle,
            sectionHeading: item.sectionHeading,
            lead: item.lead,
            detail: item.proposedDetail,
            source: item.source
        )
        let applied = upsertScannedMemoryCandidates([candidate], bypassReviewer: true, allowOverwriteHumanEdits: true)
        saveData()
        return applied > 0
    }

    /// 将异步独立 LLM Reviewer 或外部校验发现的冲突/待确认记忆入人工队列并留存事件流
    public func enqueuePendingMemoryReview(
        candidate: ScannedMemoryCandidate,
        reason: String,
        existingDetail: String? = nil
    ) {
        let cleanTitle = candidate.documentTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDetail = candidate.detail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, !cleanDetail.isEmpty else { return }

        let duplicate = pendingMemoryReviews.contains { existing in
            existing.documentTitle.caseInsensitiveCompare(cleanTitle) == .orderedSame &&
            existing.lead.caseInsensitiveCompare(candidate.lead) == .orderedSame &&
            existing.proposedDetail == cleanDetail
        }
        guard !duplicate else { return }

        let pendingItem = PendingMemoryReviewItem(
            folderID: candidate.folderID,
            documentTitle: cleanTitle,
            sectionHeading: candidate.sectionHeading.isEmpty ? "AI 扫描增量沉淀" : candidate.sectionHeading,
            lead: candidate.lead,
            proposedDetail: cleanDetail,
            existingDetail: existingDetail,
            source: candidate.source,
            reviewReason: reason
        )
        pendingMemoryReviews.insert(pendingItem, at: 0)
        appendMemoryEvent(
            eventType: "memory_review_queued",
            entityKeyword: candidate.lead.isEmpty ? cleanTitle : candidate.lead,
            summary: "记忆写入进入人工复核队列：\(reason)",
            source: candidate.source.isEmpty ? "Proposer-Reviewer" : candidate.source,
            previousValue: existingDetail,
            newValue: cleanDetail
        )
        saveData()
    }

    /// 记录被独立 Reviewer 或用户否决的提案（保留负面结果，防止后续轮次重复提出已证伪/否决项，第9章 9.3.1 节）
    public func recordRejectedMemoryProposal(candidate: ScannedMemoryCandidate, reason: String) {
        let kw = candidate.lead.isEmpty ? candidate.documentTitle : candidate.lead
        appendMemoryEvent(
            eventType: "memory_review_rejected",
            entityKeyword: kw,
            summary: "拒绝写入「\(candidate.detail)」：\(reason)",
            source: candidate.source.isEmpty ? "Independent Reviewer" : candidate.source,
            newValue: candidate.detail
        )
        saveData()
    }

    /// 获取最近被拒绝的记忆/动作负面结果摘要，供 `<agent_status>` 避坑与提议前去重过滤（第9章 9.3.1 节）
    public func recentNegativeOutcomeKeywords(limit: Int = 8) -> [String] {
        let rejected = eventLog
            .filter { $0.eventType == "memory_review_rejected" || $0.eventType == "tool_approval_rejected" }
            .suffix(max(1, limit))
        return Array(Set(rejected.map(\.entityKeyword).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })).sorted()
    }

    /// 拒绝一条冲突待确认记忆写入并记录到撤回指纹黑名单与事件流（禁止 AI 反复提案同一内容）
    public func rejectPendingMemoryReview(id reviewID: UUID) {
        guard let idx = pendingMemoryReviews.firstIndex(where: { $0.id == reviewID }) else { return }
        let item = pendingMemoryReviews[idx]
        pendingMemoryReviews.remove(at: idx)
        recordRevocationHashes(lead: item.lead, detail: item.proposedDetail)
        appendMemoryEvent(
            eventType: "memory_review_rejected",
            entityKeyword: item.lead.isEmpty ? item.documentTitle : item.lead,
            summary: "用户拒绝写入并加入撤回黑名单：\(item.proposedDetail)",
            source: "人工复核拒绝"
        )
        saveData()
    }

    // MARK: - Consultant Real-time Memory Synchronization

    /// 针对特定项目/论文/关键词进行状态实时归档或修正，同时保留可回滚版本、写入 Append-only 事件流并同步文档库、肖像与记忆条目
    @discardableResult
    public func archiveOrUpdateProjectStatus(
        keyword: String,
        newStatusLead: String,
        newStatusDetail: String,
        source: String = "参谋对话实时校准"
    ) -> Int {
        var updatedCount = 0
        let lowerKW = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lowerKW.isEmpty else { return 0 }

        recordMutationRevision(
            operation: "archive_or_update_project",
            summary: "修正/归档「\(keyword)」-> \(newStatusLead)",
            affectedEntity: lowerKW
        )
        appendMemoryEvent(
            eventType: "archive_or_update_project",
            entityKeyword: lowerKW,
            summary: "\(newStatusLead): \(newStatusDetail)",
            source: source,
            newValue: newStatusDetail
        )

        // 1. 更新 documents 中的条目
        for docIndex in 0..<documents.count {
            var docModified = false
            for secIndex in 0..<documents[docIndex].sections.count {
                for bIndex in 0..<documents[docIndex].sections[secIndex].bullets.count {
                    let b = documents[docIndex].sections[secIndex].bullets[bIndex]
                    if b.lead.lowercased().contains(lowerKW) || b.detail.lowercased().contains(lowerKW) {
                        documents[docIndex].sections[secIndex].bullets[bIndex] = MemoryBulletItem(
                            lead: newStatusLead.isEmpty ? b.lead : newStatusLead,
                            detail: "\(newStatusDetail) | 来源：\(source)"
                        )
                        docModified = true
                        updatedCount += 1
                    }
                }
            }
            if docModified {
                documents[docIndex].updatedLabel = "更新于 刚刚"
                documents[docIndex].updatedAt = Date()
            }
        }

        // 2. 更新 memories 长期记忆条目
        for memIndex in 0..<memories.count {
            let m = memories[memIndex]
            if m.topic.lowercased().contains(lowerKW) || m.coreConcept.lowercased().contains(lowerKW) {
                memories[memIndex].coreConcept = newStatusDetail
                memories[memIndex].trapAndMistake = "状态更新：\(newStatusDetail) | 来源：\(source)"
                memories[memIndex].updatedAt = Date()
                updatedCount += 1
            }
        }

        // 3. 若该实体在生命周期注册表中为 archived / rejected，执行统一清理
        if entityLifecycleRegistry[lowerKW] == .archived || entityLifecycleRegistry[lowerKW] == .rejected {
            sanitizeArchivedProjectsState()
            return max(1, updatedCount)
        }

        var portraitModified = false
        let updatedParagraphs = userPortrait.summaryParagraphs
        var updatedDoc = userPortrait.fullDocument
        for secIdx in 0..<updatedDoc.sections.count {
            for bIdx in 0..<updatedDoc.sections[secIdx].bullets.count {
                let b = updatedDoc.sections[secIdx].bullets[bIdx]
                if b.lead.lowercased().contains(lowerKW) || b.detail.lowercased().contains(lowerKW) {
                    updatedDoc.sections[secIdx].bullets[bIdx] = MemoryBulletItem(
                        lead: newStatusLead.isEmpty ? b.lead : newStatusLead,
                        detail: "\(newStatusDetail) | 来源：\(source)"
                    )
                    portraitModified = true
                    updatedCount += 1
                }
            }
        }

        if portraitModified {
            self.userPortrait = UserMemoryPortrait(
                title: userPortrait.title,
                updatedLabel: "更新于 刚刚",
                summaryParagraphs: updatedParagraphs,
                fullDocument: updatedDoc
            )
        }

        // 4. 若之前未在任何文档中找到，主动在 projects 中插入一条明确归档记录
        if updatedCount == 0 {
            _ = upsertScannedMemoryCandidates([
                ScannedMemoryCandidate(
                    shouldStore: true,
                    folderID: "projects",
                    documentTitle: "\(keyword) 状态归档",
                    sectionHeading: "项目状态更新",
                    lead: newStatusLead.isEmpty ? keyword : newStatusLead,
                    detail: "\(newStatusDetail) | 来源：\(source)",
                    source: source
                )
            ], bypassReviewer: true)
            updatedCount += 1
        } else {
            saveData()
        }

        return updatedCount
    }

    /// 参谋对话中由 AI 提炼出的增量记忆或状态变更经审校后入库
    @discardableResult
    public func recordConsultantMemory(
        folderID: String,
        documentTitle: String,
        sectionHeading: String,
        lead: String,
        detail: String,
        source: String = "参谋对话实时沉淀"
    ) -> Int {
        return upsertScannedMemoryCandidates([
            ScannedMemoryCandidate(
                shouldStore: true,
                folderID: folderID,
                documentTitle: documentTitle,
                sectionHeading: sectionHeading,
                lead: lead,
                detail: detail,
                source: source
            )
        ])
    }

    /// 通用生命周期清理：依据 entityLifecycleRegistry 中所有处于 .archived / .rejected 状态的实体，从文档库、肖像与记忆库中净化（替代单一项目硬编码）
    public func sanitizeArchivedProjectsState() {
        var needsSave = false

        // 1. 从 documents 中移除命中已归档实体的文档与条目
        let docCountBefore = documents.count
        documents.removeAll { isTextMatchingArchivedEntity($0.title) || isTextMatchingArchivedEntity($0.id) }
        if documents.count != docCountBefore { needsSave = true }

        for docIndex in 0..<documents.count {
            for secIndex in 0..<documents[docIndex].sections.count {
                let initialPCount = documents[docIndex].sections[secIndex].paragraphs.count
                documents[docIndex].sections[secIndex].paragraphs.removeAll { isTextMatchingArchivedEntity($0) }
                if documents[docIndex].sections[secIndex].paragraphs.count != initialPCount { needsSave = true }

                let initialBCount = documents[docIndex].sections[secIndex].bullets.count
                documents[docIndex].sections[secIndex].bullets.removeAll {
                    isTextMatchingArchivedEntity($0.lead) || isTextMatchingArchivedEntity($0.detail)
                }
                if documents[docIndex].sections[secIndex].bullets.count != initialBCount { needsSave = true }
            }
        }

        // 2. 从 userPortrait 中移除命中已归档实体的段落与条目
        var portraitModified = false
        var updatedParagraphs = userPortrait.summaryParagraphs
        let pCountBefore = updatedParagraphs.count
        updatedParagraphs.removeAll { isTextMatchingArchivedEntity($0) }
        if updatedParagraphs.count != pCountBefore { portraitModified = true }

        var updatedDoc = userPortrait.fullDocument
        for secIdx in 0..<updatedDoc.sections.count {
            let pCount = updatedDoc.sections[secIdx].paragraphs.count
            updatedDoc.sections[secIdx].paragraphs.removeAll { isTextMatchingArchivedEntity($0) }
            if updatedDoc.sections[secIdx].paragraphs.count != pCount { portraitModified = true }

            let bCount = updatedDoc.sections[secIdx].bullets.count
            updatedDoc.sections[secIdx].bullets.removeAll {
                isTextMatchingArchivedEntity($0.lead) || isTextMatchingArchivedEntity($0.detail)
            }
            if updatedDoc.sections[secIdx].bullets.count != bCount { portraitModified = true }
        }

        if portraitModified {
            self.userPortrait = UserMemoryPortrait(
                title: userPortrait.title,
                updatedLabel: "更新于 今天",
                summaryParagraphs: updatedParagraphs,
                fullDocument: updatedDoc
            )
            needsSave = true
        }

        // 3. 从 memories 中移除命中已归档实体的条目
        let memCountBefore = memories.count
        memories.removeAll {
            isTextMatchingArchivedEntity($0.topic) ||
            isTextMatchingArchivedEntity($0.coreConcept) ||
            isTextMatchingArchivedEntity($0.subject)
        }
        if memories.count != memCountBefore {
            needsSave = true
        }

        if needsSave {
            saveData()
        }
    }

    // MARK: - BM25 稀疏 + 目录混合检索与渐进式披露（第3章 3.2.3/3.2.4/3.3.2 节）

    /// 将查询或文档文本切分为英文/数字词元与中文双字/单字 N-gram 词元
    nonisolated public static func tokenizeForBM25(_ text: String) -> [String] {
        let lower = text.lowercased()
        var tokens: [String] = []

        // 1. 提取英文与数字连续串
        if let alnumRegex = try? NSRegularExpression(pattern: #"[a-z0-9_.\-]{2,}"#) {
            let matches = alnumRegex.matches(in: lower, range: NSRange(lower.startIndex..., in: lower))
            for m in matches {
                if let r = Range(m.range, in: lower) {
                    tokens.append(String(lower[r]))
                }
            }
        }

        // 2. 提取连续中文字符并构造 bigram + unigram
        let cjkScalars = lower.unicodeScalars.filter { scalar in
            (0x4E00...0x9FFF).contains(scalar.value)
        }
        let cjkChars = cjkScalars.map { Character($0) }
        for ch in cjkChars {
            tokens.append(String(ch))
        }
        if cjkChars.count >= 2 {
            for i in 0..<(cjkChars.count - 1) {
                tokens.append(String([cjkChars[i], cjkChars[i + 1]]))
            }
        }
        return tokens
    }

    nonisolated private static func changeLogTimestampString(date: Date = Date()) -> String {
        let f = DateFormatter()
        f.calendar = AppTimeConfiguration.beijingCalendar
        f.timeZone = AppTimeConfiguration.beijingTimeZone
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: date)
    }

    private static func compactOversizedBullets(_ bullets: inout [MemoryBulletItem], timestamp: String, maxEntries: Int = 25) {
        guard bullets.count > maxEntries else { return }
        let keepHead = 22
        let tailSlice = bullets[keepHead...]
        let mergedLeads = tailSlice.prefix(5).map { $0.lead.isEmpty ? String($0.detail.prefix(20)) : $0.lead }.joined(separator: "、")
        let archiveBullet = MemoryBulletItem(
            lead: "历史条目归并 (\(timestamp))",
            detail: "已合并 \(tailSlice.count) 条早期历史记录：\(mergedLeads) | 来源：System Compaction"
        )
        bullets = Array(bullets.prefix(keepHead)) + [archiveBullet]
    }

    /// 跨语种同义改写扩展（借鉴 Linger 无向量多路改写 RRF，支持中文提问召回英文技术文档/反之亦然）
    nonisolated public static func expandQueryVariants(_ query: String) -> [String] {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return [] }

        let pairs: [(String, [String])] = [
            ("并发", ["concurrency", "async", "actor", "多线程"]),
            ("concurrency", ["并发", "多线程", "异步"]),
            ("架构", ["architecture", "design", "系统设计"]),
            ("architecture", ["架构", "系统设计"]),
            ("邮件", ["email", "gmail", "mail", "inbox"]),
            ("email", ["邮件", "邮箱", "收件箱"]),
            ("gmail", ["邮件", "email", "inbox"]),
            ("日历", ["calendar", "schedule", "meeting"]),
            ("会议", ["meeting", "standup", "calendar"]),
            ("专注", ["focus", "session", "timer"]),
            ("论文", ["paper", "manuscript", "revision", "proof"]),
            ("审稿", ["review", "revision", "decision", "manuscript"]),
            ("记忆", ["memory", "wiki", "knowledge"]),
            ("预算", ["budget", "pricing", "cost", "quote"])
        ]

        let lower = clean.lowercased()
        var variants: [String] = [clean]
        var crossLangTerms: [String] = []

        for (needle, synonyms) in pairs where lower.contains(needle) {
            for s in synonyms.prefix(3) {
                if !crossLangTerms.contains(s) {
                    crossLangTerms.append(s)
                }
            }
        }

        if !crossLangTerms.isEmpty {
            variants.append("\(clean) \(crossLangTerms.joined(separator: " "))")
            variants.append(crossLangTerms.joined(separator: " "))
        }

        return Array(variants.prefix(4))
    }

    /// 基于多路同义改写 BM25 + 端侧 Dense 语义相似度的 RRF 混合检索（第3章 3.2.2/3.2.4 节）
    public func searchRelevantDocuments(query: String, topK: Int = 6) -> [MemoryDocument] {
        let activeDocs = documents.filter { doc in
            !isTextMatchingArchivedEntity(doc.title) && !isTextMatchingArchivedEntity(doc.id)
        }
        guard !activeDocs.isEmpty else { return [] }

        let variants = Self.expandQueryVariants(query)
        let primaryTokens = Self.tokenizeForBM25(query)
        guard !primaryTokens.isEmpty else {
            return Array(activeDocs.sorted { $0.updatedAt > $1.updatedAt }.prefix(topK))
        }

        let k1 = 1.5
        let b = 0.75
        let docTokenLists: [[String]] = activeDocs.map { doc in
            let logsText = (doc.changeLog ?? []).prefix(3).joined(separator: " ")
            let body = "\(doc.folderID) \(doc.title) \(doc.cardPreviewSnippet) \(logsText)"
            return Self.tokenizeForBM25(body)
        }
        let avgDocLen = max(1.0, Double(docTokenLists.reduce(0) { $0 + $1.count }) / Double(activeDocs.count))
        let nDocs = Double(activeDocs.count)
        let now = Date()
        let cleanQueryLower = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        func computeBM25Scores(for variantQuery: String) -> [Double] {
            let vTokens = Set(Self.tokenizeForBM25(variantQuery))
            guard !vTokens.isEmpty else { return [Double](repeating: 0, count: activeDocs.count) }
            var dfMap: [String: Int] = [:]
            for tokens in docTokenLists {
                let tSet = Set(tokens)
                for qt in vTokens where tSet.contains(qt) {
                    dfMap[qt, default: 0] += 1
                }
            }
            return docTokenLists.map { tokens in
                let docLen = Double(max(1, tokens.count))
                var tfMap: [String: Int] = [:]
                for t in tokens { tfMap[t, default: 0] += 1 }
                var score = 0.0
                for qt in vTokens {
                    let tf = Double(tfMap[qt] ?? 0)
                    guard tf > 0 else { continue }
                    let df = Double(dfMap[qt] ?? 0)
                    let idf = log(1.0 + (nDocs - df + 0.5) / (df + 0.5))
                    let numerator = tf * (k1 + 1.0)
                    let denominator = tf + k1 * (1.0 - b + b * (docLen / avgDocLen))
                    score += idf * (numerator / denominator)
                }
                return score
            }
        }

        let variantScoreLists = variants.map { computeBM25Scores(for: $0) }
        let expandedDenseQuery = variants.last ?? query
        let denseScores: [Double?] = activeDocs.map { doc in
            let docText = "\(doc.title) \(doc.cardPreviewSnippet)"
            let docHasCJK = docText.unicodeScalars.contains { $0.value >= 0x4E00 && $0.value <= 0x9FFF }
            let effectiveDenseQuery = docHasCJK ? query : expandedDenseQuery
            return Self.denseSemanticSimilarity(
                query: effectiveDenseQuery,
                text: docText
            )
        }

        let rrfK = 20.0
        var rrfScores = [Double](repeating: 0.0, count: activeDocs.count)

        for (vIdx, scores) in variantScoreLists.enumerated() {
            let weight = (vIdx == 0) ? 1.0 : 0.65
            let maxVarBM25 = max(1e-6, scores.max() ?? 0.0)
            let sortedIndices = scores.indices.filter { scores[$0] > 0 }.sorted { scores[$0] > scores[$1] }
            for (rank, docIdx) in sortedIndices.enumerated() {
                rrfScores[docIdx] += weight / (rrfK + Double(rank + 1))
                rrfScores[docIdx] += (scores[docIdx] / maxVarBM25) * (vIdx == 0 ? 0.025 : 0.022 * weight)
            }
        }

        let denseSortedIndices = denseScores.indices
            .filter { (denseScores[$0] ?? 0) >= 0.48 }
            .sorted { (denseScores[$0] ?? 0) > (denseScores[$1] ?? 0) }
        for (rank, docIdx) in denseSortedIndices.enumerated() {
            rrfScores[docIdx] += 0.55 / (rrfK + Double(rank + 1))
            if let d = denseScores[docIdx] {
                rrfScores[docIdx] += min(1.0, max(0.0, d)) * 0.010
            }
        }

        var scoredDocs: [(doc: MemoryDocument, score: Double)] = []
        for (idx, doc) in activeDocs.enumerated() {
            let exactTitleBonus: Double = (!cleanQueryLower.isEmpty && doc.title.lowercased().contains(cleanQueryLower)) ? 0.05 : 0.0
            let ageDays = max(0.0, now.timeIntervalSince(doc.updatedAt) / 86400.0)
            let recencyBoost = (1.0 / (1.0 + ageDays * 0.1)) * 0.0005
            let folderBoost: Double = (doc.folderID == "projects" || doc.folderID == "goals" || doc.folderID == "work") ? 0.0003 : 0.0001
            let totalScore = rrfScores[idx] + exactTitleBonus + recencyBoost + folderBoost
            scoredDocs.append((doc, totalScore))
        }

        scoredDocs.sort { lhs, rhs in
            if abs(lhs.score - rhs.score) > 1e-6 {
                return lhs.score > rhs.score
            }
            return lhs.doc.updatedAt > rhs.doc.updatedAt
        }
        return Array(scoredDocs.prefix(max(1, topK)).map(\.doc))
    }

    /// 端侧稠密语义余弦相似度计算（使用 Apple NaturalLanguage 内置句向量/词向量，失败时安全降级为 nil）
    nonisolated public static func denseSemanticSimilarity(query: String, text: String) -> Double? {
        let cleanQ = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanT = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanQ.isEmpty, !cleanT.isEmpty else { return nil }
        let hasCJK = (cleanQ + cleanT).unicodeScalars.contains { $0.value >= 0x4E00 && $0.value <= 0x9FFF }
        let lang: NLLanguage = hasCJK ? .simplifiedChinese : .english
        guard let embedding = NLEmbedding.sentenceEmbedding(for: lang) ?? NLEmbedding.wordEmbedding(for: lang) else {
            return nil
        }
        let dist = embedding.distance(between: cleanQ, and: String(cleanT.prefix(400)), distanceType: .cosine)
        guard dist.isFinite, dist <= 2.0 else { return nil }
        return max(0.0, 1.0 - dist)
    }

    /// 渐进式披露（Progressive Disclosure）记忆摘要：常驻目录树索引 + 按需召回最相关文档细节（第1章 1.3 节 & 第3章 3.3.2 节）
    public func buildProgressiveMemoryDigest(query: String = "", maxDocs: Int = 8) -> String {
        let activeDocs = documents.filter { doc in
            !isTextMatchingArchivedEntity(doc.title) && !isTextMatchingArchivedEntity(doc.id)
        }
        guard !activeDocs.isEmpty else {
            return "当前记忆库暂无文档"
        }

        // 1. 顶层文件夹目录概览（轻量常驻）
        var folderCounts: [String: Int] = [:]
        for d in activeDocs {
            folderCounts[d.folderID, default: 0] += 1
        }
        let directoryHeader = folderCounts
            .sorted { $0.key < $1.key }
            .map { "\($0.key)(\($0.value)篇)" }
            .joined(separator: "、")

        // 2. 按查询混合检索 Top-K 相关文档（过滤超 30 天未复核且非人类编辑的过期 AI 条目）
        let now = Date()
        var omittedExpiredCount = 0
        let selectedDocs = searchRelevantDocuments(query: query, topK: maxDocs)
        let docLines = selectedDocs.compactMap { doc -> String? in
            let activeBullets = doc.sections
                .flatMap { $0.bullets }
                .filter { b in
                    guard !isTextMatchingArchivedEntity(b.lead), !isTextMatchingArchivedEntity(b.detail) else {
                        return false
                    }
                    if b.isHiddenFromAIContext(at: now) {
                        omittedExpiredCount += 1
                        return false
                    }
                    return true
                }
            let bulletLeads = activeBullets
                .prefix(4)
                .map { b in b.lead.isEmpty ? String(b.detail.prefix(35)) : "\(b.lead)(\(b.detail.prefix(28)))" }
                .joined(separator: "；")
            let allBullets = doc.sections.flatMap { $0.bullets }
            let fallbackParagraph = doc.sections.first?.paragraphs.first(where: { !isTextMatchingArchivedEntity($0) })
            let fallbackSnippet = fallbackParagraph ?? (allBullets.isEmpty ? (doc.sections.first?.heading ?? "") : "")
            let summaryPart = bulletLeads.isEmpty
                ? String(fallbackSnippet.replacingOccurrences(of: "\n", with: " ").prefix(80))
                : bulletLeads
            guard !summaryPart.isEmpty else { return nil }
            return "- [\(doc.folderID)] 文档《\(doc.title)》: \(summaryPart)"
        }.joined(separator: "\n")

        let omissionNotice = omittedExpiredCount > 0
            ? "\n[注：另有 \(omittedExpiredCount) 条超 30 天未复核的自动条目已对模型视图隐藏，保留于本地记忆库待人工续期]"
            : ""
        return "[记忆目录索引: \(directoryHeader)]\n\(docLines)\(omissionNotice)"
    }

    /// 轻量级仅目录索引（供 `<agent_status>` 状态栏渐进式披露使用，仅暴露文件夹与标题而不注入长正文）
    public func documentDirectoryIndex(maxItems: Int = 10) -> String {
        let activeDocs = documents.filter { doc in
            !isTextMatchingArchivedEntity(doc.title) && !isTextMatchingArchivedEntity(doc.id)
        }
        guard !activeDocs.isEmpty else { return "暂无记忆文档" }
        return activeDocs.prefix(max(1, maxItems))
            .map { "[\($0.folderID)] \($0.title)" }
            .joined(separator: "、")
    }

    // MARK: - 睡眠学习（Sleep Learning，第9章 9.3.3 节：快照 -> 整合去重 -> 冲突消解 -> 修剪 -> 可回滚）

    /// 执行离线睡眠学习周期：持久化单次快照 -> 合并重复条目 -> 修剪已归档实体 -> 自动化回归门禁验证（失败自动回滚）
    @discardableResult
    public func performSleepLearningConsolidation(runRegressionGate: Bool = true) -> MemorySleepConsolidationReport {
        let rev = recordMutationRevision(
            operation: "sleep_consolidation",
            summary: "22:00 睡眠学习整合与修剪",
            affectedEntity: "system"
        )

        var mergedDuplicates = 0
        var prunedArchived = 0
        var resolvedConflicts = 0
        var hiddenExpired = 0

        // Step 1: 修剪所有处于 archived / rejected 的实体
        let docsBefore = documents.count
        let memsBefore = memories.count
        sanitizeArchivedProjectsState()
        prunedArchived += max(0, (docsBefore - documents.count) + (memsBefore - memories.count))

        // Step 2: 合并同一文档内同 lead 的重复或演进条目（绝对保护 editedByHuman 人类修改条目）
        for docIdx in 0..<documents.count {
            for secIdx in 0..<documents[docIdx].sections.count {
                let originalBullets = documents[docIdx].sections[secIdx].bullets
                var seenLeads: [String: Int] = [:]
                var deduplicated: [MemoryBulletItem] = []

                for b in originalBullets {
                    let normLead = b.lead.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    let normDetail = b.detail.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !normLead.isEmpty, let existingIdx = seenLeads[normLead] {
                        let existingBullet = deduplicated[existingIdx]
                        if b.editedByHuman && !existingBullet.editedByHuman {
                            // 人类修改过的条目永远优先保留，取代旧的 AI 条目
                            deduplicated[existingIdx] = b
                            resolvedConflicts += 1
                        } else if existingBullet.detail == normDetail {
                            mergedDuplicates += 1
                        } else {
                            // 同一主语出现新旧不同描述，保留靠前（更新）或人工修改条目并计入冲突消解
                            resolvedConflicts += 1
                        }
                    } else {
                        if !normLead.isEmpty {
                            seenLeads[normLead] = deduplicated.count
                        }
                        deduplicated.append(b)
                    }
                }
                documents[docIdx].sections[secIdx].bullets = deduplicated
            }
        }

        // Step 3: 合并 memories 中同名 topic 的重复卡片；对 >30 天未复核的 AI 条目仅做掌握度衰减与视图隐藏，保留原文供人工续期/删除
        let now = Date()
        var seenTopics = Set<String>()
        var cleanMemories: [ExamMemoryItem] = []
        for var item in memories {
            let key = item.topic.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if seenTopics.contains(key) {
                mergedDuplicates += 1
                continue
            }
            seenTopics.insert(key)

            let ageDays = now.timeIntervalSince(item.lastVerifiedAt) / 86400.0
            if !item.isPinned && !item.editedByHuman && ageDays > 30.0 {
                item.masteryLevel = max(0.15, item.masteryLevel - 0.15)
                if item.isHiddenFromAIContext(at: now) {
                    hiddenExpired += 1
                }
                if ageDays > 90.0 && item.masteryLevel <= 0.25 {
                    // AGH 视图隐藏原则：超期低掌握条目仅标记 isArchived（对 AI 上下文隐藏），保留在存储供人工续期或彻底删除
                    if !item.isArchived {
                        item.isArchived = true
                        prunedArchived += 1
                    }
                }
            }
            cleanMemories.append(item)
        }
        memories = cleanMemories

        // Step 4: 夜间 Dreaming 主动触达规则整合（在主共享库巩固时将累计 >= 2 次的反馈线索晋升为调度规则）
        if self === ExamMemoryStore.shared {
            _ = ProactiveRuleEngine.shared.runDreamingConsolidation(now: now)
        }

        // Step 5: 自动化回归门禁验证（第9章 9.3.3 节：Sleep Learning 提交前必须过 Boundary + Retention 门禁）
        var gatePassed = true
        var gateMsg = "已跳过回归门禁（测试模式）"
        if runRegressionGate {
            let regReport = AgentRegressionEvaluator.shared.runFullSuite(targetStore: self, persistReport: false)
            gatePassed = regReport.passedAllGates
            if gatePassed {
                gateMsg = "通过回归门禁（边界集 \(regReport.boundaryPassed)/\(regReport.boundaryTotal) · 保留集 \(regReport.retentionPassed)/\(regReport.retentionTotal)）"
            } else {
                let failedNames = regReport.results.filter { !$0.passed }.map(\.name).joined(separator: "；")
                gateMsg = "回归门禁未通过并已自动回滚至 \(rev.revisionId)：\(failedNames)"
                _ = rollbackToRevision(id: rev.revisionId)
                let failedReport = MemorySleepConsolidationReport(
                    snapshotVersionId: rev.revisionId,
                    mergedDuplicatesCount: mergedDuplicates,
                    prunedArchivedCount: prunedArchived,
                    resolvedConflictsCount: resolvedConflicts,
                    hiddenExpiredCount: hiddenExpired,
                    regressionGatePassed: false,
                    gateMessage: gateMsg,
                    timestamp: Date()
                )
                lastSleepReport = failedReport
                return failedReport
            }
        }

        let report = MemorySleepConsolidationReport(
            snapshotVersionId: rev.revisionId,
            mergedDuplicatesCount: mergedDuplicates,
            prunedArchivedCount: prunedArchived,
            resolvedConflictsCount: resolvedConflicts,
            hiddenExpiredCount: hiddenExpired,
            regressionGatePassed: gatePassed,
            gateMessage: gateMsg,
            timestamp: Date()
        )
        lastSleepReport = report
        appendMemoryEvent(
            eventType: "sleep_learning_consolidation",
            entityKeyword: "system",
            summary: "merged=\(mergedDuplicates), pruned=\(prunedArchived), hidden=\(hiddenExpired), resolved=\(resolvedConflicts), gate=\(gatePassed)",
            source: "22:00 睡眠学习周期",
            newValue: rev.revisionId
        )
        saveData()
        return report
    }

    /// 一键回滚最近一次睡眠学习整理（基于持久化版本链，重启后依然有效）
    @discardableResult
    public func rollbackLastConsolidation() -> Bool {
        if let sleepRev = mutationRevisions.first(where: { $0.operation == "sleep_consolidation" }) {
            return rollbackToRevision(id: sleepRev.revisionId)
        }
        return rollbackLastRevision()
    }

    // MARK: - Memory Operations (Legacy Compatibility)

    public func addMemory(
        subject: String,
        topic: String,
        coreConcept: String,
        trapAndMistake: String,
        isPinned: Bool = false,
        masteryLevel: Double = 0.90,
        updatedAt: Date = Date()
    ) {
        let item = ExamMemoryItem(
            subject: subject,
            topic: topic,
            coreConcept: coreConcept,
            trapAndMistake: trapAndMistake,
            masteryLevel: masteryLevel,
            reviewCount: 1,
            nextReviewDate: Date(),
            isPinned: isPinned,
            createdAt: updatedAt,
            updatedAt: updatedAt
        )
        memories.insert(item, at: 0)

        // 同步沉淀至对应文件夹文档
        let folderID: String
        switch subject {
        case PersonalMemoryCategory.research.rawValue:
            folderID = "projects"
        case PersonalMemoryCategory.collaborators.rawValue:
            folderID = "people"
        case PersonalMemoryCategory.scheduleAndGoals.rawValue:
            folderID = "goals"
        case PersonalMemoryCategory.habitsAndPreferences.rawValue:
            folderID = "life"
        default:
            folderID = "interests"
        }
        addDocument(
            folderID: folderID,
            title: topic,
            sectionHeading: subject,
            contentText: "\(topic)：\(coreConcept)",
            sourceTag: trapAndMistake.replacingOccurrences(of: "来源：", with: "")
        )
        saveData()
    }

    public func togglePin(id: UUID) {
        guard let index = memories.firstIndex(where: { $0.id == id }) else { return }
        memories[index].isPinned.toggle()
        memories[index].updatedAt = Date()
        saveData()
    }

    public func markReviewed(id: UUID) {
        guard let index = memories.firstIndex(where: { $0.id == id }) else { return }
        var item = memories[index]
        item.reviewCount += 1
        item.masteryLevel = min(1.0, max(0.85, item.masteryLevel + 0.08))
        item.updatedAt = Date()
        item.nextReviewDate = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
        memories[index] = item
        saveData()
    }

    public func markFuzzyReviewed(id: UUID) {
        guard let index = memories.firstIndex(where: { $0.id == id }) else { return }
        var item = memories[index]
        item.reviewCount = max(1, item.reviewCount)
        item.masteryLevel = 0.72
        item.updatedAt = Date()
        memories[index] = item
        saveData()
    }

    public var averageMasteryLevel: Double {
        guard !memories.isEmpty else { return 0.0 }
        let total = memories.reduce(0.0) { $0 + $1.masteryLevel }
        return total / Double(memories.count)
    }

    @discardableResult
    public func extractMemoriesFromWorkspace() -> Int {
        var candidates: [(subject: String, topic: String, coreConcept: String, trapAndMistake: String, isPinned: Bool)] = [
            (
                subject: PersonalMemoryCategory.ecosystemContext.rawValue,
                topic: "专注时段工作流偏好：先收拢高频外部信息，再进入深度专注块",
                coreConcept: "结合近期跨软件活跃度与日程习惯，优先在晨间完成日程与邮件筛选，留出完整不受打扰的时间推进主线任务。",
                trapAndMistake: "来源：本机跨软件时间分布画像",
                isPinned: false
            ),
            (
                subject: PersonalMemoryCategory.habitsAndPreferences.rawValue,
                topic: "信息降噪规则：自动隔离娱乐推送与低优先营销通知",
                coreConcept: "非核心工作流的推送、促销或长期静默通知应降噪隔离，避免打断当前专注块。",
                trapAndMistake: "来源：智能降噪与提醒事项审计",
                isPinned: false
            )
        ]

        for mail in GmailBridgeService.shared.recentGmailItems.prefix(3) {
            let mailTopic = "邮件上下文：\(mail.subject)"
            let mailDetail = "发件人：\(mail.sender)。核心摘要：\(mail.snippet)\(mail.extractedDeadline != nil ? "（识别到关键节点：\(mail.extractedDeadline!)）" : "")"
            candidates.append((
                subject: mail.category == .academic ? PersonalMemoryCategory.research.rawValue : PersonalMemoryCategory.scheduleAndGoals.rawValue,
                topic: mailTopic,
                coreConcept: mailDetail,
                trapAndMistake: "来源：Gmail 自动扫描 (\(GmailBridgeService.shared.gmailAddress))",
                isPinned: mail.category == .academic
            ))
        }

        var addedCount = 0
        for candidate in candidates {
            let exists = memories.contains { $0.topic == candidate.topic }
            if !exists {
                let item = ExamMemoryItem(
                    subject: candidate.subject,
                    topic: candidate.topic,
                    coreConcept: candidate.coreConcept,
                    trapAndMistake: candidate.trapAndMistake,
                    masteryLevel: 0.92,
                    reviewCount: 2,
                    nextReviewDate: Date(),
                    isPinned: candidate.isPinned
                )
                memories.insert(item, at: 0)
                addedCount += 1
            }
        }
        if addedCount > 0 {
            saveData()
        }
        return addedCount
    }

    public func resetReview(id: UUID) {
        guard let index = memories.firstIndex(where: { $0.id == id }) else { return }
        var item = memories[index]
        item.isPinned = false
        item.masteryLevel = 0.45
        item.updatedAt = Date()
        memories[index] = item
        saveData()
    }

    public func updateMemory(
        id: UUID,
        subject: String,
        topic: String,
        coreConcept: String,
        trapAndMistake: String
    ) {
        guard let index = memories.firstIndex(where: { $0.id == id }) else { return }
        var item = memories[index]
        item.subject = subject
        item.topic = topic
        item.coreConcept = coreConcept
        item.trapAndMistake = trapAndMistake
        item.editedByHuman = true
        item.isArchived = false
        item.updatedAt = Date()
        item.lastVerifiedAt = Date()
        memories[index] = item
        clearRevocationHashes(lead: topic, detail: coreConcept)
        saveData()
    }

    public func deleteMemory(id: UUID) {
        guard let target = memories.first(where: { $0.id == id }) else { return }
        recordMutationRevision(operation: "delete_memory", summary: "撤回记忆「\(target.topic)」", affectedEntity: target.topic)
        recordRevocationHashes(lead: target.topic, detail: target.coreConcept)
        memories.removeAll { $0.id == id }
        appendMemoryEvent(
            eventType: "memory_revoked",
            entityKeyword: target.topic,
            summary: "用户撤回记忆「\(target.topic)」并记入防重提黑名单",
            source: "人工撤回删除",
            previousValue: target.coreConcept
        )
        saveData()
    }

    /// 人工续期单条记忆（重置 30 天复核有效期并解除隐藏，恢复对模型可见）
    public func renewMemory(id: UUID, now: Date = Date()) {
        guard let index = memories.firstIndex(where: { $0.id == id }) else { return }
        var item = memories[index]
        item.isArchived = false
        item.lastVerifiedAt = now
        item.updatedAt = now
        item.masteryLevel = max(0.88, item.masteryLevel)
        memories[index] = item
        appendMemoryEvent(
            eventType: "memory_renewed",
            entityKeyword: item.topic,
            summary: "人工续期记忆「\(item.topic)」，重置 30 天复核有效期",
            source: "人工续期"
        )
        saveData()
    }

    /// 人工修改文档内某一条 Bullet（打上 editedByHuman 免疫锁，AI 自动扫描禁止覆写）
    public func updateDocumentBullet(
        documentID: String,
        bulletID: UUID,
        newLead: String,
        newDetail: String
    ) {
        guard let docIdx = documents.firstIndex(where: { $0.id == documentID || $0.title == documentID }) else { return }
        var doc = documents[docIdx]
        var modified = false
        for secIdx in 0..<doc.sections.count {
            if let bIdx = doc.sections[secIdx].bullets.firstIndex(where: { $0.id == bulletID }) {
                var b = doc.sections[secIdx].bullets[bIdx]
                b.lead = newLead.trimmingCharacters(in: .whitespacesAndNewlines)
                b.detail = newDetail.trimmingCharacters(in: .whitespacesAndNewlines)
                b.editedByHuman = true
                b.lastVerifiedAt = Date()
                doc.sections[secIdx].bullets[bIdx] = b
                clearRevocationHashes(lead: b.lead, detail: b.detail)
                modified = true
                break
            }
        }
        guard modified else { return }
        var logs = doc.changeLog ?? []
        logs.insert("[\(Self.changeLogTimestampString())] 人工编辑「\(newLead.isEmpty ? "正文" : newLead)」(编辑免疫锁)", at: 0)
        if logs.count > 20 { logs.removeLast(logs.count - 20) }
        doc.changeLog = logs
        doc.updatedAt = Date()
        doc.updatedLabel = "更新于 今天"
        documents[docIdx] = doc
        saveData()
    }

    /// 人工撤回/删除文档内某一条 Bullet（写入内容指纹黑名单，禁止 AI 再次提议相同条目）
    public func deleteDocumentBullet(documentID: String, bulletID: UUID) {
        guard let docIdx = documents.firstIndex(where: { $0.id == documentID || $0.title == documentID }) else { return }
        var doc = documents[docIdx]
        var removedBullet: MemoryBulletItem?
        for secIdx in 0..<doc.sections.count {
            if let bIdx = doc.sections[secIdx].bullets.firstIndex(where: { $0.id == bulletID }) {
                removedBullet = doc.sections[secIdx].bullets.remove(at: bIdx)
                break
            }
        }
        guard let bullet = removedBullet else { return }
        recordMutationRevision(operation: "delete_bullet", summary: "撤回条目「\(bullet.lead.isEmpty ? bullet.detail : bullet.lead)」", affectedEntity: doc.title)
        recordRevocationHashes(lead: bullet.lead, detail: bullet.detail)
        documents[docIdx] = doc
        appendMemoryEvent(
            eventType: "memory_bullet_revoked",
            entityKeyword: bullet.lead.isEmpty ? doc.title : bullet.lead,
            summary: "用户撤回条目并记入防重提黑名单：\(bullet.detail)",
            source: "人工撤回条目",
            previousValue: bullet.detail,
            documentTitle: doc.title,
            lead: bullet.lead
        )
        saveData()
    }

    /// 人工续期文档内单条条目（恢复对 AI 上下文可见并刷新 30 天复核日期）
    public func renewDocumentBullet(documentID: String, bulletID: UUID, now: Date = Date()) {
        guard let docIdx = documents.firstIndex(where: { $0.id == documentID || $0.title == documentID }) else { return }
        var doc = documents[docIdx]
        for secIdx in 0..<doc.sections.count {
            if let bIdx = doc.sections[secIdx].bullets.firstIndex(where: { $0.id == bulletID }) {
                doc.sections[secIdx].bullets[bIdx].lastVerifiedAt = now
                documents[docIdx] = doc
                saveData()
                return
            }
        }
    }

    // MARK: - Diary & Activity Operations

    public func recordSessionCompleted(intention: String, durationMinutes: Int, date: Date = Date()) {
        guard durationMinutes > 0 else { return }
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: date)

        let matchedSubject: String
        let normalized = intention.lowercased()
        if normalized.contains("行测") || normalized.contains("言语") || normalized.contains("资料") || normalized.contains("数资") || normalized.contains("判断") || normalized.contains("常识") {
            matchedSubject = "行测"
        } else if normalized.contains("申论") || normalized.contains("公文") || normalized.contains("大作文") {
            matchedSubject = "申论"
        } else if normalized.contains("论文") || normalized.contains("实验") || normalized.contains("latex") || normalized.contains("科研") || normalized.contains("开发") {
            matchedSubject = "科研与开发"
        } else {
            matchedSubject = "通用专注"
        }

        if var diary = diary(for: startOfDay) {
            diary.totalFocusMinutes += durationMinutes
            diary.sessionCount += 1
            diary.subjectMinutes[matchedSubject, default: 0] += durationMinutes
            let newScore = min(100, 60 + (diary.totalFocusMinutes / 6))
            diary.efficiencyScore = max(diary.efficiencyScore, newScore)
            saveDiary(diary)
        } else {
            let initialScore = min(100, 60 + (durationMinutes / 6))
            let newDiary = DailyStudyDiary(
                date: startOfDay,
                totalFocusMinutes: durationMinutes,
                sessionCount: 1,
                subjectMinutes: [matchedSubject: durationMinutes],
                efficiencyScore: initialScore,
                diaryTitle: "今日记忆：开启 \(matchedSubject) 专注推进",
                aiReviewReport: "今日开启了【\(matchedSubject)】深度专注，累计投入 \(durationMinutes) 分钟，已同步归入每日记忆轨迹。",
                breakthroughKeypoints: ["完成了「\(intention)」深度专注"],
                tomorrowActionPlan: ["延续今日 \(matchedSubject) 核心节点推进"],
                createdAt: date
            )
            saveDiary(newDiary)
        }
    }

    public func recordActivitySegment(_ segment: AppStudyActivitySegment) {
        activities.insert(segment, at: 0)
        if activities.count > 2000 {
            activities.removeLast()
        }
        saveData()

        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: segment.startedAt)
        let durationMinutes = segment.durationSeconds / 60
        guard durationMinutes > 0 else { return }

        if var existingDiary = diary(for: startOfDay) {
            if segment.subject != "娱乐分心" {
                existingDiary.subjectMinutes[segment.subject, default: 0] += durationMinutes
                if !segment.windowTitle.isEmpty && !existingDiary.breakthroughKeypoints.contains(segment.windowTitle) {
                    existingDiary.breakthroughKeypoints.append(segment.windowTitle)
                }
                saveDiary(existingDiary)
            }
        }
    }

    public func activities(for date: Date) -> [AppStudyActivitySegment] {
        let calendar = Calendar.current
        return activities.filter { calendar.isDate($0.startedAt, inSameDayAs: date) }
    }

    public func regenerateDiary(for date: Date) async {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: date)
        let currentDiary = diary(for: startOfDay)
        let totalMins = currentDiary?.totalFocusMinutes ?? 0
        let sessions = currentDiary?.sessionCount ?? (totalMins > 0 ? max(1, totalMins / 30) : 0)
        var subjects = currentDiary?.subjectMinutes ?? [:]

        let dayActivities = activities(for: startOfDay)
        var materialsStudied: [String] = []
        var distractionCount = 0

        for act in dayActivities {
            if act.isDistraction {
                distractionCount += 1
            } else {
                let mins = act.durationSeconds / 60
                if mins > 0 {
                    subjects[act.subject, default: 0] += mins
                }
                if !act.windowTitle.isEmpty && !materialsStudied.contains(act.windowTitle) {
                    materialsStudied.append(act.windowTitle)
                }
            }
        }

        var breakthroughs = currentDiary?.breakthroughKeypoints ?? []
        for mat in materialsStudied.prefix(6) where !breakthroughs.contains(mat) {
            breakthroughs.append(mat)
        }

        let newDiary = await ExamMemoryAIService.shared.generateDailyDiary(
            for: startOfDay,
            totalMinutes: totalMins,
            sessionsCount: sessions,
            subjectMinutes: subjects,
            completedTaskTitles: breakthroughs,
            distractionCount: distractionCount
        )
        saveDiary(newDiary)
        _ = performSleepLearningConsolidation()
    }

    public func dueMemories(for subject: String? = nil, now: Date = Date()) -> [ExamMemoryItem] {
        memories.filter { item in
            guard !item.isHiddenFromAIContext(at: now), item.isDueForReview else { return false }
            if let subject = subject, !subject.isEmpty {
                return item.subject == subject
            }
            return true
        }
    }

    /// 返回当前允许注入模型上下文的活跃记忆（剔除已归档或超 30 天未复核的自动条目）
    public func memoriesForAIContext(at now: Date = Date()) -> [ExamMemoryItem] {
        memories.filter { !$0.isHiddenFromAIContext(at: now) }
    }

    public var filteredMemories: [ExamMemoryItem] {
        if let filter = selectedSubjectFilter, !filter.isEmpty {
            return memories.filter { $0.subject == filter }
        }
        return memories
    }

    public func diary(for date: Date) -> DailyStudyDiary? {
        let calendar = Calendar.current
        return diaries.first { calendar.isDate($0.date, inSameDayAs: date) }
    }

    public func liveOrRecordedDiary(for date: Date) -> DailyStudyDiary? {
        let calendar = Calendar.current
        let normalizedDate = calendar.startOfDay(for: date)
        if let existing = diary(for: normalizedDate) {
            return existing
        }
        guard calendar.isDateInToday(normalizedDate) else {
            return nil
        }

        let todayActs = activities(for: normalizedDate)
        var subjectMap: [String: Int] = [:]
        var studiedTitles: [String] = []
        var distractionCount = 0

        for act in todayActs {
            if act.isDistraction {
                distractionCount += 1
            } else {
                let mins = max(1, act.durationSeconds / 60)
                subjectMap[act.subject, default: 0] += mins
                if !act.windowTitle.isEmpty && !studiedTitles.contains(act.windowTitle) {
                    studiedTitles.append(act.windowTitle)
                }
            }
        }

        let totalMins = subjectMap.values.reduce(0, +)
        let sessions = totalMins > 0 ? max(1, totalMins / 35) : 0
        let score = totalMins > 0 ? min(98, max(72, 75 + (totalMins / 10) - distractionCount * 3)) : 82

        let title: String
        let reportText: String
        if totalMins > 0, let topSubject = subjectMap.max(by: { $0.value < $1.value })?.key {
            title = "今日记忆：\(topSubject)推进与上下文沉淀"
            reportText = "今日累计记录 \(totalMins) 分钟工作与研读（涵盖 \(subjectMap.keys.joined(separator: "、"))）。每晚 22:00 夜间晚报生成时，系统会自动将当天的核心进展归档至此。"
        } else {
            title = "今日记忆：等待首轮专注轨迹写入"
            reportText = "今日暂未采集到足够的专注时段数据。开启一次专注计时或刷新早晚报感知后，系统将实时汇总当天轨迹并自动沉淀至此。"
        }

        let keypoints = studiedTitles.isEmpty
            ? ["通过实时本地数据源建立本日专注基线", "将高频干扰与重要待办拆分为清晰清单"]
            : Array(studiedTitles.prefix(4))

        let plans = studiedTitles.isEmpty
            ? ["启动一个 25–45 分钟核心深度专注块", "在工作台完成当晚睡眠学习整合与轨迹复盘"]
            : ["延续今日「\(studiedTitles.first ?? "核心任务")」推进并完成阶段验收", "睡前复盘本日记忆变更与回归验证状态"]

        return DailyStudyDiary(
            date: normalizedDate,
            totalFocusMinutes: totalMins,
            sessionCount: sessions,
            subjectMinutes: subjectMap.isEmpty ? ["深度专注": 0] : subjectMap,
            efficiencyScore: score,
            diaryTitle: title,
            aiReviewReport: reportText,
            breakthroughKeypoints: keypoints,
            tomorrowActionPlan: plans,
            createdAt: Date()
        )
    }

    public func saveDiary(_ diary: DailyStudyDiary) {
        let calendar = Calendar.current
        if let index = diaries.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: diary.date) }) {
            diaries[index] = diary
        } else {
            diaries.insert(diary, at: 0)
        }
        saveData()
    }

    // MARK: - 默认通用个人画像与文件夹体系种子数据

    private static func defaultFolders() -> [MemoryFolder] {
        [
            MemoryFolder(id: "voice-notes", title: "录音笔记", iconKind: .voiceNote, sortOrder: 1),
            MemoryFolder(id: "work", title: "Work", iconKind: .folder, sortOrder: 2),
            MemoryFolder(id: "projects", title: "Projects", iconKind: .folder, sortOrder: 3),
            MemoryFolder(id: "people", title: "People", iconKind: .folder, sortOrder: 4),
            MemoryFolder(id: "life", title: "Life", iconKind: .folder, sortOrder: 5),
            MemoryFolder(id: "interests", title: "Interests", iconKind: .folder, sortOrder: 6),
            MemoryFolder(id: "goals", title: "Goals", iconKind: .folder, sortOrder: 7),
            MemoryFolder(id: "finance", title: "Finance", iconKind: .folder, sortOrder: 8),
            MemoryFolder(id: "about-user", title: "关于我", iconKind: .folder, sortOrder: 9),
            MemoryFolder(id: "assistant-persona", title: "Today 的角色设定", iconKind: .folder, sortOrder: 10),
            MemoryFolder(id: "daily-memories", title: "每日记忆", iconKind: .folder, sortOrder: 11)
        ]
    }

    private static func defaultUserPortrait() -> UserMemoryPortrait {
        let hostName = ProcessInfo.processInfo.hostName
        let machineDesc = hostName.isEmpty ? "macOS 个人电脑" : hostName
        let p1 = "这份个人记忆档案用于沉淀你的长期工作流、在研项目、日程偏好与协作网络。所有画像条目均来自本地设备行为轨迹、授权数据源感知与你在对话中的显式校准。"
        let p2 = "当前运行环境为 \(machineDesc)（macOS），系统会在晨间与夜间自动抽取经审校的高价值事实并保留版本快照，支持随时修订、归档或精确回滚。"

        let doc = MemoryDocument(
            id: "portrait-user-profile",
            folderID: "about-user",
            title: "个人工作流与基础画像",
            updatedLabel: "初始化模板",
            authorName: "Today",
            sections: [
                MemoryDocumentSection(
                    heading: "摘要",
                    paragraphs: [p1, p2]
                ),
                MemoryDocumentSection(
                    heading: "运行环境与感知来源",
                    bullets: [
                        MemoryBulletItem(lead: "当前设备", detail: "\(machineDesc)（macOS 本地运行与加密存储） | 来源：Device"),
                        MemoryBulletItem(lead: "上下文演化规则", detail: "仅追加实时感知事实，拒绝无依据臆测与已归档项目复活 | 来源：Harness Policy")
                    ]
                )
            ]
        )

        return UserMemoryPortrait(
            title: "个人工作流与基础画像",
            updatedLabel: "初始化模板",
            summaryParagraphs: [p1, p2],
            fullDocument: doc
        )
    }

    /// 标准通用初始文档模板（不包含任何个人私密硬编码，供首次冷启动与事件溯源重放共用）
    public static func starterDocumentsTemplate() -> [MemoryDocument] {
        let workDoc = MemoryDocument(
            id: "workspace-workflow",
            folderID: "work",
            title: "workspace-workflow",
            updatedLabel: "初始化模板",
            authorName: "Today",
            sections: [
                MemoryDocumentSection(
                    heading: "工作区与开发习惯",
                    bullets: [
                        MemoryBulletItem(lead: "晨晚节律", detail: "晨间由 AI 工具逐步按需调取本地日历、邮件与活跃目录汇总简报，夜间执行睡眠学习整合与回归验证 | 来源：System Rule"),
                        MemoryBulletItem(lead: "隐私隔离边界", detail: "密码管理器、银行财务窗口及用户敏感屏蔽词会自动跳过屏幕视觉采集并脱敏存储 | 来源：Security Policy")
                    ]
                )
            ]
        )

        let projectsDoc = MemoryDocument(
            id: "active-projects-index",
            folderID: "projects",
            title: "active-projects-index",
            updatedLabel: "初始化模板",
            authorName: "Today",
            sections: [
                MemoryDocumentSection(
                    heading: "活跃工程索引",
                    bullets: [
                        MemoryBulletItem(lead: "自动发现机制", detail: "首次开启工作区扫描后，将自动识别最近修改的本地代码库、文稿与课程资料并写入此处 | 来源：Workspace Scanner")
                    ]
                )
            ]
        )

        let goalsDoc = MemoryDocument(
            id: "focus-goals-baseline",
            folderID: "goals",
            title: "focus-goals-baseline",
            updatedLabel: "初始化模板",
            authorName: "Today",
            sections: [
                MemoryDocumentSection(
                    heading: "周期目标基线",
                    bullets: [
                        MemoryBulletItem(lead: "聚焦原则", detail: "每天聚焦少数关键里程碑，减少多任务切换损耗 | 来源：System Rule")
                    ]
                )
            ]
        )

        let lifeDoc = MemoryDocument(
            id: "focus-habits-and-rhythm",
            folderID: "life",
            title: "focus-habits-and-rhythm",
            updatedLabel: "初始化模板",
            authorName: "Today",
            sections: [
                MemoryDocumentSection(
                    heading: "作息与专注偏好",
                    bullets: [
                        MemoryBulletItem(lead: "视觉分心辅助", detail: "当视觉监工触发误判时，使用“我在查资料”纠偏后将自动沉淀至边界回归集 | 来源：Vision Harness")
                    ]
                )
            ]
        )

        let aboutUserDoc = Self.defaultUserPortrait().fullDocument

        let personaDoc = MemoryDocument(
            id: "today-assistant-persona",
            folderID: "assistant-persona",
            title: "today-assistant-persona",
            updatedLabel: "初始化模板",
            authorName: "Today",
            sections: [
                MemoryDocumentSection(
                    heading: "Today 协作准则与安全契约",
                    bullets: [
                        MemoryBulletItem(lead: "按需披露原则", detail: "对话与简报生成时仅按目录索引按需检索事实，不向模型注入无关长上下文 | 来源：Harness Architecture"),
                        MemoryBulletItem(lead: "写前审校与审批", detail: "高风险动作及冲突记忆覆盖必须经过 Reviewer 与人工显式批准后方可执行 | 来源：Harness Architecture"),
                        MemoryBulletItem(lead: "早晚双简报机制", detail: "定时与手动触发简报严格基于真实传感器工具链，绝不编造虚构进展 | 来源：System Rule")
                    ]
                )
            ]
        )

        return [
            workDoc,
            projectsDoc,
            goalsDoc,
            lifeDoc,
            aboutUserDoc,
            personaDoc
        ]
    }

    private func seedFolderDocumentsIfEmpty() {
        guard documents.isEmpty else { return }
        documents = Self.starterDocumentsTemplate()
        saveData()
    }

    private func seedSampleDataIfEmpty() {
        guard memories.isEmpty else { return }

        let memory1 = ExamMemoryItem(
            subject: PersonalMemoryCategory.ecosystemContext.rawValue,
            topic: "多源感知与按需记忆工作流已就绪",
            coreConcept: "支持从本地文件系统、Apple 日历/提醒事项、邮件与专注视觉轨道中按需检索事实，并通过 Proposer-Reviewer 审核后安全入库。",
            trapAndMistake: "来源：TodayFocus 初始化引导记忆",
            masteryLevel: 0.90,
            reviewCount: 1,
            nextReviewDate: Date(),
            isPinned: true
        )

        let memory2 = ExamMemoryItem(
            subject: PersonalMemoryCategory.habitsAndPreferences.rawValue,
            topic: "高风险写入审批与单次版本回滚保护",
            coreConcept: "冲突记忆写入、项目归档及外部 MCP 写工具均进入待审批队列，所有记忆变更保留可跨重启恢复的持久化版本快照。",
            trapAndMistake: "来源：Agent Harness 安全基线",
            masteryLevel: 0.90,
            reviewCount: 1,
            nextReviewDate: Date(),
            isPinned: false
        )

        memories = [memory1, memory2]
        saveData()
    }
}
