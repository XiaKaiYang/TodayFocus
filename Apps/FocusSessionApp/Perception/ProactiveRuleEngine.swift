import Foundation
import Combine

/// 主动触达决策动作（借鉴 Linger Proactive Another Me 的三级触达决策模型）
public enum ProactiveDecisionAction: String, Codable, Equatable, Sendable {
    case tellNow = "tell_now"
    case followUpLater = "follow_up_later"
    case staySilent = "stay_silent"

    public var displayTitle: String {
        switch self {
        case .tellNow: return "立即触达"
        case .followUpLater: return "延后至活跃窗口"
        case .staySilent: return "静默记录"
        }
    }
}

/// 隐式反馈缓冲线索：单次推回仅记作 Clue，累计 >= 2 次且经夜间 Dreaming 复盘后才晋升为永久规则
public struct ProactiveClue: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var category: String
    public var desiredAction: ProactiveDecisionAction
    public var windowStartHour: Int?
    public var windowEndHour: Int?
    public var hitCount: Int
    public var sampleNotes: [String]
    public var firstSeenAt: Date
    public var lastSeenAt: Date

    public init(
        id: UUID = UUID(),
        category: String,
        desiredAction: ProactiveDecisionAction,
        windowStartHour: Int? = nil,
        windowEndHour: Int? = nil,
        hitCount: Int = 1,
        sampleNotes: [String] = [],
        firstSeenAt: Date = Date(),
        lastSeenAt: Date = Date()
    ) {
        self.id = id
        self.category = category
        self.desiredAction = desiredAction
        self.windowStartHour = windowStartHour
        self.windowEndHour = windowEndHour
        self.hitCount = hitCount
        self.sampleNotes = sampleNotes
        self.firstSeenAt = firstSeenAt
        self.lastSeenAt = lastSeenAt
    }
}

/// 生效的主动触达调度规则（支持全天候规则或按小时静默/延后时间窗规则，含 AGH 人类编辑免疫标记）
public struct ProactiveDeliveryRule: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var category: String
    public var action: ProactiveDecisionAction
    public var windowStartHour: Int?
    public var windowEndHour: Int?
    public var origin: String
    public var reason: String
    public var editedByHuman: Bool
    public var createdAt: Date
    public var updatedAt: Date

    private enum CodingKeys: String, CodingKey {
        case id, category, action, windowStartHour, windowEndHour, origin, reason, editedByHuman, createdAt, updatedAt
    }

    public init(
        id: UUID = UUID(),
        category: String,
        action: ProactiveDecisionAction,
        windowStartHour: Int? = nil,
        windowEndHour: Int? = nil,
        origin: String,
        reason: String,
        editedByHuman: Bool? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.category = category
        self.action = action
        self.windowStartHour = windowStartHour
        self.windowEndHour = windowEndHour
        self.origin = origin
        self.reason = reason
        self.editedByHuman = editedByHuman ?? (origin == "explicit_user" || origin == "human_edited")
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.category = try c.decode(String.self, forKey: .category)
        self.action = try c.decode(ProactiveDecisionAction.self, forKey: .action)
        self.windowStartHour = try c.decodeIfPresent(Int.self, forKey: .windowStartHour)
        self.windowEndHour = try c.decodeIfPresent(Int.self, forKey: .windowEndHour)
        let decodedOrigin = try c.decode(String.self, forKey: .origin)
        self.origin = decodedOrigin
        self.reason = try c.decode(String.self, forKey: .reason)
        self.editedByHuman = try c.decodeIfPresent(Bool.self, forKey: .editedByHuman) ?? (decodedOrigin == "explicit_user" || decodedOrigin == "human_edited")
        self.createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    public func matchesTimeWindow(at date: Date, calendar: Calendar = AppTimeConfiguration.beijingCalendar) -> Bool {
        guard let start = windowStartHour, let end = windowEndHour else { return true }
        let hour = calendar.component(.hour, from: date)
        if start < end {
            return hour >= start && hour < end
        } else if start > end {
            return hour >= start || hour < end
        } else {
            return hour == start
        }
    }

    public var formattedSummary: String {
        let windowText: String
        if let s = windowStartHour, let e = windowEndHour {
            windowText = String(format: "%02d:00–%02d:00", s, e)
        } else {
            windowText = "全天"
        }
        return "[\(category)] \(windowText) → \(action.displayTitle) (来源: \(origin))"
    }
}

/// 触达门禁评估结论
public struct ProactiveGateDecision: Equatable, Sendable {
    public var allowImmediateDelivery: Bool
    public var deferToMorning: Bool
    public var suppressSilently: Bool
    public var reason: String

    public init(
        allowImmediateDelivery: Bool,
        deferToMorning: Bool = false,
        suppressSilently: Bool = false,
        reason: String
    ) {
        self.allowImmediateDelivery = allowImmediateDelivery
        self.deferToMorning = deferToMorning
        self.suppressSilently = suppressSilently
        self.reason = reason
    }
}

/// 两阶段线索→规则主动触达与防打扰门控引擎（借鉴 Linger Proactive Another Me + Dreaming）
@MainActor
public final class ProactiveRuleEngine: ObservableObject {
    public static let shared = ProactiveRuleEngine()

    @Published public private(set) var clues: [ProactiveClue] = []
    @Published public private(set) var rules: [ProactiveDeliveryRule] = []
    @Published public private(set) var revokedRuleFingerprints: Set<String> = []
    @Published public private(set) var dailyDeliveryCount: Int = 0
    private var dailyDeliveryDayKey: String = ""

    private let customDirectory: URL?
    private let cluesFileName = "proactive_clues_v1.json"
    private let rulesFileName = "proactive_rules_v1.json"
    private let revokedRulesFileName = "proactive_revoked_rules_v1.json"
    private let counterFileName = "proactive_daily_counter_v1.json"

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
        load()
    }

    private func load() {
        guard let dir = storageDirectory else { return }
        let decoder = JSONDecoder()
        if let data = try? Data(contentsOf: dir.appendingPathComponent(cluesFileName)),
           let loaded = try? decoder.decode([ProactiveClue].self, from: data) {
            self.clues = loaded
        }
        if let data = try? Data(contentsOf: dir.appendingPathComponent(rulesFileName)),
           let loaded = try? decoder.decode([ProactiveDeliveryRule].self, from: data) {
            self.rules = loaded
        }
        if let data = try? Data(contentsOf: dir.appendingPathComponent(revokedRulesFileName)),
           let loaded = try? decoder.decode(Set<String>.self, from: data) {
            self.revokedRuleFingerprints = loaded
        }
        if let data = try? Data(contentsOf: dir.appendingPathComponent(counterFileName)),
           let dict = try? decoder.decode([String: String].self, from: data) {
            self.dailyDeliveryDayKey = dict["dayKey"] ?? ""
            self.dailyDeliveryCount = Int(dict["count"] ?? "0") ?? 0
        }
    }

    private func persist() {
        guard let dir = storageDirectory else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        if let d = try? encoder.encode(clues) {
            try? d.write(to: dir.appendingPathComponent(cluesFileName), options: .atomic)
        }
        if let d = try? encoder.encode(rules) {
            try? d.write(to: dir.appendingPathComponent(rulesFileName), options: .atomic)
        }
        if let d = try? encoder.encode(revokedRuleFingerprints) {
            try? d.write(to: dir.appendingPathComponent(revokedRulesFileName), options: .atomic)
        }
        let counterPayload: [String: String] = [
            "dayKey": dailyDeliveryDayKey,
            "count": String(dailyDeliveryCount)
        ]
        if let d = try? encoder.encode(counterPayload) {
            try? d.write(to: dir.appendingPathComponent(counterFileName), options: .atomic)
        }
    }

    private static func dayKey(for date: Date) -> String {
        let f = DateFormatter()
        f.calendar = AppTimeConfiguration.beijingCalendar
        f.timeZone = AppTimeConfiguration.beijingTimeZone
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    /// 隐式反馈记录为 Clue（单次不生效规则，仅累计次数；相同类别>=2次将在夜间 Dreaming 晋升）
    @discardableResult
    public func recordImplicitFeedback(
        category: String,
        desiredAction: ProactiveDecisionAction,
        note: String = "",
        windowStartHour: Int? = nil,
        windowEndHour: Int? = nil,
        now: Date = Date()
    ) -> ProactiveClue {
        let cleanCategory = normalizeCategory(category)
        let cleanNote = PerceptionExclusionManager.shared.sanitizeSensitiveText(
            note.trimmingCharacters(in: .whitespacesAndNewlines)
        )

        if let idx = clues.firstIndex(where: {
            $0.category.caseInsensitiveCompare(cleanCategory) == .orderedSame &&
            $0.desiredAction == desiredAction &&
            $0.windowStartHour == windowStartHour &&
            $0.windowEndHour == windowEndHour
        }) {
            clues[idx].hitCount += 1
            clues[idx].lastSeenAt = now
            if !cleanNote.isEmpty && !clues[idx].sampleNotes.contains(cleanNote) {
                clues[idx].sampleNotes.append(String(cleanNote.prefix(120)))
            }
            let updated = clues[idx]
            persist()
            return updated
        }

        let clue = ProactiveClue(
            category: cleanCategory,
            desiredAction: desiredAction,
            windowStartHour: windowStartHour,
            windowEndHour: windowEndHour,
            hitCount: 1,
            sampleNotes: cleanNote.isEmpty ? [] : [String(cleanNote.prefix(120))],
            firstSeenAt: now,
            lastSeenAt: now
        )
        clues.insert(clue, at: 0)
        persist()
        return clue
    }

    /// 解析显式自然语言反馈并一步晋升为生效规则（支持“某类立即提醒”“晚上X点后明天再提醒”“不再提醒”等）
    @discardableResult
    public func applyExplicitDirective(
        from rawText: String,
        fallbackCategory: String? = nil,
        now: Date = Date()
    ) -> ProactiveDeliveryRule? {
        let text = PerceptionExclusionManager.shared.sanitizeSensitiveText(
            rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        guard !text.isEmpty else { return nil }
        let lower = text.lowercased()

        // 1. 提取时间窗（如 "晚上9点后" / "21点以后" / "22:00后" / "太晚"）
        var startHour: Int? = nil
        var endHour: Int? = nil
        if let hourMatch = extractEveningStartHour(from: text) {
            startHour = hourMatch
            endHour = 8
        } else if lower.contains("太晚") || lower.contains("睡前") || lower.contains("深夜") {
            startHour = 21
            endHour = 8
        }

        // 2. 提取意图动作（带时间窗的可跟进事项一律转为 followUpLater，防止直接永久静音）
        let action: ProactiveDecisionAction?
        if lower.contains("马上") || lower.contains("立即") || lower.contains("第一时间") || lower.contains("tell now") {
            action = .tellNow
        } else if startHour != nil || lower.contains("明天") || lower.contains("明早") || lower.contains("延后") || lower.contains("稍后") || lower.contains("清单里等") {
            action = .followUpLater
        } else if lower.contains("不再提醒") || lower.contains("别再提醒") || lower.contains("不用提醒") || lower.contains("stay silent") || lower.contains("不要告诉我") {
            action = .staySilent
        } else {
            action = nil
        }
        guard let resolvedAction = action else { return nil }

        // 3. 识别对应类别关键词
        let resolvedCategory = inferCategory(from: text, fallback: fallbackCategory)
        let fp = Self.ruleFingerprint(
            category: resolvedCategory,
            action: resolvedAction,
            windowStartHour: startHour,
            windowEndHour: endHour
        )
        // 用户本人显式指定时解除对应的历史撤回标记
        revokedRuleFingerprints.remove(fp)

        let rule = ProactiveDeliveryRule(
            category: resolvedCategory,
            action: resolvedAction,
            windowStartHour: startHour,
            windowEndHour: endHour,
            origin: "explicit_user",
            reason: String(text.prefix(120)),
            editedByHuman: true,
            createdAt: now,
            updatedAt: now
        )
        _ = upsertRule(rule)
        return rule
    }

    /// 夜间 Dreaming 复盘巩固：将累计 hitCount >= 2 的同类 Clue 晋升为永久 Rule（跳过已撤回指纹及人类编辑免疫规则），过期 14 天以上的单次 Clue 自动遗忘
    @discardableResult
    public func runDreamingConsolidation(now: Date = Date()) -> (promotedCount: Int, expiredCluesCount: Int) {
        var promoted = 0
        var expired = 0
        var remainingClues: [ProactiveClue] = []

        for clue in clues {
            if clue.hitCount >= 2 {
                let fp = Self.ruleFingerprint(
                    category: clue.category,
                    action: clue.desiredAction,
                    windowStartHour: clue.windowStartHour,
                    windowEndHour: clue.windowEndHour
                )
                if revokedRuleFingerprints.contains(fp) {
                    // 用户明确撤回/删除过的同类规则，Dreaming 禁止幽灵复活
                    expired += 1
                    continue
                }
                let noteSummary = clue.sampleNotes.joined(separator: " / ")
                let rule = ProactiveDeliveryRule(
                    category: clue.category,
                    action: clue.desiredAction,
                    windowStartHour: clue.windowStartHour,
                    windowEndHour: clue.windowEndHour,
                    origin: "dreaming_promoted",
                    reason: "连续 \(clue.hitCount) 次同类反馈自动晋升\(noteSummary.isEmpty ? "" : "（\(noteSummary)）")",
                    editedByHuman: false,
                    createdAt: now,
                    updatedAt: now
                )
                if upsertRule(rule) {
                    promoted += 1
                }
            } else if now.timeIntervalSince(clue.lastSeenAt) > 14 * 86_400 {
                expired += 1
            } else {
                remainingClues.append(clue)
            }
        }

        if promoted > 0 || expired > 0 {
            clues = remainingClues
            persist()
        }
        return (promoted, expired)
    }

    /// 计算规则语义指纹，用于 user-revoked 撤回屏蔽去重
    public static func ruleFingerprint(
        category: String,
        action: ProactiveDecisionAction,
        windowStartHour: Int?,
        windowEndHour: Int?
    ) -> String {
        let normCat = category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let win = "\(windowStartHour.map(String.init) ?? "*")-\(windowEndHour.map(String.init) ?? "*")"
        return "\(normCat)|\(action.rawValue)|\(win)"
    }

    /// 用户手动撤回/删除一条主动触达规则，并永久拉黑该规则指纹防后续 Dreaming 再提
    public func revokeRule(id: UUID) {
        guard let idx = rules.firstIndex(where: { $0.id == id }) else { return }
        let removed = rules.remove(at: idx)
        let fp = Self.ruleFingerprint(
            category: removed.category,
            action: removed.action,
            windowStartHour: removed.windowStartHour,
            windowEndHour: removed.windowEndHour
        )
        revokedRuleFingerprints.insert(fp)
        // 同时清理队列中与之重合的候选线索
        clues.removeAll {
            Self.ruleFingerprint(
                category: $0.category,
                action: $0.desiredAction,
                windowStartHour: $0.windowStartHour,
                windowEndHour: $0.windowEndHour
            ) == fp
        }
        persist()
    }

    /// 人工手动调整既有规则（打上 editedByHuman 免疫锁，后续自动巩固禁止覆写）
    @discardableResult
    public func updateRuleEditedByHuman(
        id: UUID,
        action: ProactiveDecisionAction,
        windowStartHour: Int?,
        windowEndHour: Int?,
        reason: String? = nil,
        now: Date = Date()
    ) -> ProactiveDeliveryRule? {
        guard let idx = rules.firstIndex(where: { $0.id == id }) else { return nil }
        var rule = rules[idx]
        rule.action = action
        rule.windowStartHour = windowStartHour
        rule.windowEndHour = windowEndHour
        rule.editedByHuman = true
        rule.origin = "human_edited"
        if let reason, !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            rule.reason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        rule.updatedAt = now
        let fp = Self.ruleFingerprint(
            category: rule.category,
            action: rule.action,
            windowStartHour: rule.windowStartHour,
            windowEndHour: rule.windowEndHour
        )
        revokedRuleFingerprints.remove(fp)
        rules[idx] = rule
        persist()
        return rule
    }

    /// 仅匹配显式/Dreaming 习得的规则（不含默认夜间静默预算，供晨晚简报卡片清洗按意图过滤）
    public func evaluateRuleOnly(category: String, now: Date = Date()) -> ProactiveDecisionAction? {
        let lowerCat = category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let matched = rules.first(where: { rule in
            let rCat = rule.category.lowercased()
            let catMatches = rCat == "通用提醒" ||
                lowerCat == rCat ||
                lowerCat.contains(rCat) ||
                rCat.contains(lowerCat)
            return catMatches && rule.matchesTimeWindow(at: now)
        }) else { return nil }
        return matched.action
    }

    /// 评估当前时刻某类提醒是否可立即触达、需延后到活跃时段还是静默跳过
    public func evaluateDeliveryGate(
        category: String,
        isCriticalPreempt: Bool = false,
        now: Date = Date(),
        quietHoursStart: Int = 22,
        quietHoursEnd: Int = 8,
        maxDailyDeliveries: Int = 8
    ) -> ProactiveGateDecision {
        let lowerCat = category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // 1. 优先匹配已生效规则（从新到旧）
        if let matched = rules.first(where: { rule in
            let rCat = rule.category.lowercased()
            let catMatches = rCat == "通用提醒" ||
                lowerCat == rCat ||
                lowerCat.contains(rCat) ||
                rCat.contains(lowerCat)
            return catMatches && rule.matchesTimeWindow(at: now)
        }) {
            switch matched.action {
            case .tellNow:
                return ProactiveGateDecision(
                    allowImmediateDelivery: true,
                    reason: "命中立即触达规则：\(matched.formattedSummary)"
                )
            case .followUpLater:
                return ProactiveGateDecision(
                    allowImmediateDelivery: false,
                    deferToMorning: true,
                    suppressSilently: false,
                    reason: "命中时段延后规则：\(matched.formattedSummary)"
                )
            case .staySilent:
                return ProactiveGateDecision(
                    allowImmediateDelivery: false,
                    deferToMorning: false,
                    suppressSilently: true,
                    reason: "命中静默规则：\(matched.formattedSummary)"
                )
            }
        }

        if isCriticalPreempt {
            return ProactiveGateDecision(allowImmediateDelivery: true, reason: "关键连续分心强纠偏豁免")
        }

        // 2. 默认夜间免打扰窗口（22:00–08:00 北京时间）
        let hour = AppTimeConfiguration.beijingCalendar.component(.hour, from: now)
        let inDefaultQuietHours = (quietHoursStart > quietHoursEnd)
            ? (hour >= quietHoursStart || hour < quietHoursEnd)
            : (hour >= quietHoursStart && hour < quietHoursEnd)
        if inDefaultQuietHours {
            return ProactiveGateDecision(
                allowImmediateDelivery: false,
                deferToMorning: true,
                suppressSilently: false,
                reason: "处于夜间免打扰窗口（\(quietHoursStart):00–\(quietHoursEnd):00），仅后台记账"
            )
        }

        // 3. 当日触达总量预算上限检查
        let todayKey = Self.dayKey(for: now)
        let todayCount = (dailyDeliveryDayKey == todayKey) ? dailyDeliveryCount : 0
        if todayCount >= maxDailyDeliveries {
            return ProactiveGateDecision(
                allowImmediateDelivery: false,
                deferToMorning: true,
                suppressSilently: false,
                reason: "今日主动触达已达上限（\(todayCount)/\(maxDailyDeliveries)），转为后台收录防疲劳"
            )
        }

        return ProactiveGateDecision(allowImmediateDelivery: true, reason: "正常活跃窗口内放行")
    }

    public func recordDelivery(now: Date = Date()) {
        let key = Self.dayKey(for: now)
        if dailyDeliveryDayKey != key {
            dailyDeliveryDayKey = key
            dailyDeliveryCount = 1
        } else {
            dailyDeliveryCount += 1
        }
        persist()
    }

    public func buildRulesDigest(maxRules: Int = 8) -> String {
        guard !rules.isEmpty else { return "暂无自适应触达规则" }
        return rules.prefix(max(1, maxRules)).map { "• \($0.formattedSummary)" }.joined(separator: "\n")
    }

    @discardableResult
    private func upsertRule(_ rule: ProactiveDeliveryRule) -> Bool {
        let sameSlotPredicate: (ProactiveDeliveryRule) -> Bool = { existing in
            existing.category.caseInsensitiveCompare(rule.category) == .orderedSame &&
            existing.windowStartHour == rule.windowStartHour &&
            existing.windowEndHour == rule.windowEndHour
        }
        if !rule.editedByHuman,
           rules.contains(where: { sameSlotPredicate($0) && ($0.editedByHuman || $0.origin == "explicit_user") }) {
            // AGH 人类编辑免疫：人工显式配置或修改的规则，自动晋升流程绝对不得覆盖
            return false
        }
        rules.removeAll(where: sameSlotPredicate)
        rules.insert(rule, at: 0)
        if rules.count > 40 {
            rules.removeLast(rules.count - 40)
        }
        persist()
        return true
    }

    private func normalizeCategory(_ raw: String) -> String {
        let base = raw
            .components(separatedBy: "·")
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? raw
        return base.isEmpty ? "通用提醒" : String(base.prefix(32))
    }

    private func inferCategory(from text: String, fallback: String?) -> String {
        let lower = text.lowercased()
        let mappings: [([String], String)] = [
            (["会议", "日程", "standup", "calendar", "排期"], "会议与日程"),
            (["客户", "合作", "回复", "邮件", "gmail", "email"], "邮件与沟通"),
            (["发票", "账单", "报销", "invoice", "好价"], "账单与消费"),
            (["微信", "wechat", "消息"], "微信待办"),
            (["视觉", "分心", "弹窗", "专注"], "视觉分心提醒"),
            (["快递", "外卖", "取件"], "生活履约")
        ]
        for (keywords, label) in mappings {
            if keywords.contains(where: { lower.contains($0) }) {
                return label
            }
        }
        if let fallback, !fallback.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return normalizeCategory(fallback)
        }
        return "通用提醒"
    }

    private func extractEveningStartHour(from text: String) -> Int? {
        let lower = text.lowercased()
        let patterns = [
            #"(?:晚上|夜间|晚间|晚|after\s+)(\d{1,2})\s*(?:点|时|:00|pm)?\s*(?:以后|之后|后)?"#,
            #"(\d{1,2})\s*(?:点|时|:00)\s*(?:以后|之后|后|pm)"#
        ]
        for pat in patterns {
            if let regex = try? NSRegularExpression(pattern: pat, options: .caseInsensitive) {
                let range = NSRange(text.startIndex..., in: text)
                if let match = regex.firstMatch(in: text, range: range),
                   match.numberOfRanges >= 2,
                   let numRange = Range(match.range(at: 1), in: text),
                   var hour = Int(text[numRange]) {
                    let matchedStr = Range(match.range, in: text).map { String(text[$0]) } ?? ""
                    let hasEveningCue = matchedStr.contains("晚") || matchedStr.contains("夜") || lower.contains("pm")
                    if hasEveningCue && hour >= 6 && hour <= 11 {
                        hour += 12
                    }
                    if (18...23).contains(hour) || (0...5).contains(hour) {
                        return hour
                    }
                }
            }
        }
        return nil
    }
}
