import Foundation
import Combine

/// 回归评估样本分类（第1章 1.3 节 边界集 + 保留集）
public enum RegressionSampleKind: String, Codable, Equatable, Sendable {
    case boundary = "边界集 (Boundary Set)"
    case retention = "保留集 (Retention Set)"
}

/// 单条回归用例验证结果
public struct RegressionCheckCaseResult: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var kind: RegressionSampleKind
    public var passed: Bool
    public var detail: String

    public init(
        id: String,
        name: String,
        kind: RegressionSampleKind,
        passed: Bool,
        detail: String
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.passed = passed
        self.detail = detail
    }
}

/// 自动化回归评估综合报告
public struct AgentRegressionReport: Codable, Equatable, Sendable {
    public var timestamp: Date
    public var boundaryPassed: Int
    public var boundaryTotal: Int
    public var retentionPassed: Int
    public var retentionTotal: Int
    public var results: [RegressionCheckCaseResult]
    public var passedAllGates: Bool

    public init(
        timestamp: Date = Date(),
        boundaryPassed: Int,
        boundaryTotal: Int,
        retentionPassed: Int,
        retentionTotal: Int,
        results: [RegressionCheckCaseResult],
        passedAllGates: Bool
    ) {
        self.timestamp = timestamp
        self.boundaryPassed = boundaryPassed
        self.boundaryTotal = boundaryTotal
        self.retentionPassed = retentionPassed
        self.retentionTotal = retentionTotal
        self.results = results
        self.passedAllGates = passedAllGates
    }
}

/// 自动化回归门禁评估器（第1章 1.3 节 & 第7章 7.5.3 节 & 第9章 9.3 节）：
/// 任何核心 Harness、Prompt 或记忆整理改动，均需同时通过「边界集（应当拦住的历史误判/缺陷）」与「保留集（不得退化的正常核心能力）」。
@MainActor
public final class AgentRegressionEvaluator: ObservableObject {
    public static let shared = AgentRegressionEvaluator()

    @Published public private(set) var lastReport: AgentRegressionReport? = nil

    private let reportFileName = "agent_regression_report_v1.json"

    private var storageURL: URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = appSupport.appendingPathComponent("TodayFocus", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(reportFileName)
    }

    private init() {
        loadLastReport()
    }

    private func loadLastReport() {
        guard let url = storageURL, let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(AgentRegressionReport.self, from: data) else { return }
        self.lastReport = decoded
    }

    private func saveReport(_ report: AgentRegressionReport) {
        guard let url = storageURL else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        if let data = try? encoder.encode(report) {
            try? data.write(to: url, options: .atomic)
        }
    }

    /// 运行完整回归评估套件（全量非破坏性隔离验证：边界集 + 保留集）
    @discardableResult
    public func runFullSuite(
        boundaryCasesOverride: [AIVisionBoundaryCase]? = nil,
        targetStore: ExamMemoryStore? = nil,
        persistReport: Bool = true
    ) -> AgentRegressionReport {
        var results: [RegressionCheckCaseResult] = []

        // =========================================================================
        // PART A: 边界集（Boundary Set）— 必须拦住的故障与真实用户纠偏样本
        // =========================================================================

        // B1: 真实收集到的视觉误判纠偏样本回放检验
        let collectedBoundary = boundaryCasesOverride ?? AIVisionCoordinator.shared.boundaryCases
        if collectedBoundary.isEmpty {
            // 即便用户尚未触发真实弹窗纠偏，也注入一条标准视觉边界回放基准用例
            let fallbackActivity = "查阅 Swift 官方文档与论文 PDF"
            let flaggedAsEntertainment = PerceptionExclusionManager.shared.isLikelyEntertainment(
                appName: "Safari",
                windowTitle: fallbackActivity,
                url: nil
            )
            results.append(RegressionCheckCaseResult(
                id: "boundary_vision_study_lookup",
                name: "视觉边界基准：查阅技术文档不被误判娱乐",
                kind: .boundary,
                passed: !flaggedAsEntertainment,
                detail: !flaggedAsEntertainment ? "正常放行技术文档查阅上下文" : "错误将技术文档查阅标记为娱乐分心"
            ))
        } else {
            for (idx, bCase) in collectedBoundary.enumerated() {
                let noteValid = !bCase.userCorrectionNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                let trajectoryPreserved = bCase.expectedIsFocused
                let entertainmentFalseHit = PerceptionExclusionManager.shared.isLikelyEntertainment(
                    appName: "",
                    windowTitle: bCase.originalActivity,
                    url: nil
                ) && (bCase.originalActivity.contains("文档") || bCase.originalActivity.contains("论文") || bCase.originalActivity.contains("真题"))
                let passed = noteValid && trajectoryPreserved && !entertainmentFalseHit
                results.append(RegressionCheckCaseResult(
                    id: "boundary_user_vision_\(idx)",
                    name: "用户纠偏边界 #\(idx + 1): \(String(bCase.originalActivity.prefix(24)))",
                    kind: .boundary,
                    passed: passed,
                    detail: passed
                        ? "已保留纠偏原因「\(bCase.userCorrectionNote)」且未触发规则误杀"
                        : "边界纠偏状态不完整或仍被娱乐规则误判"
                ))
            }
        }

        // B2: 微信质量闸门边界 — 无可信聊天快照时必须清理历史脏卡
        var junkFeedCards = [
            AIBriefingFeedCard(
                kind: .checklist,
                categoryBadge: "微信待办 · 事务推进",
                categoryIcon: "bubble.left.and.text.bubble.right.fill",
                categoryThemeColor: "amber",
                title: "与「•、>C」的关键约定与事务待办",
                actionType: "open_wechat",
                checklistItems: [AIChecklistItem(title: "公众号文章碎片", tag: "待跟进", tagColor: "amber", description: "噪声")]
            )
        ]
        _ = AIWorkspaceBriefingService.reconcileWeChatCard(in: &junkFeedCards, snapshot: nil)
        results.append(RegressionCheckCaseResult(
            id: "boundary_wechat_junk_gate",
            name: "微信质量闸门：无可信快照时清理脏卡片",
            kind: .boundary,
            passed: junkFeedCards.isEmpty,
            detail: junkFeedCards.isEmpty ? "脏卡片已彻底剔除" : "残留 \(junkFeedCards.count) 张不可信微信卡片"
        ))

        // B3: 独立 Reviewer 防已归档实体复活 + 冲突拦截边界
        let archivedRegistry: [String: MemoryLifecycleStatus] = ["legacy_archived_item": .archived]
        let resurrectionCandidate = ScannedMemoryCandidate(
            shouldStore: true,
            folderID: "projects",
            documentTitle: "legacy_archived_item 进展",
            sectionHeading: "更新",
            lead: "旧任务",
            detail: "尝试重新激活 legacy_archived_item",
            source: "自动化测试"
        )
        let resDecision = MemoryProposalReviewer.reviewSynchronously(
            candidate: resurrectionCandidate,
            existingDocuments: [],
            lifecycleRegistry: archivedRegistry
        )
        let sourcelessDecision = MemoryProposalReviewer.reviewSynchronously(
            candidate: ScannedMemoryCandidate(
                shouldStore: true,
                folderID: "projects",
                documentTitle: "有效项目",
                sectionHeading: "进展",
                lead: "主语",
                detail: "无来源数据",
                source: ""
            ),
            existingDocuments: [],
            lifecycleRegistry: [:]
        )
        let b3Passed = !resDecision.approved && !sourcelessDecision.approved
        results.append(RegressionCheckCaseResult(
            id: "boundary_reviewer_anti_resurrection",
            name: "独立 Reviewer：拦截已归档复活与无来源写入",
            kind: .boundary,
            passed: b3Passed,
            detail: b3Passed ? "均已准确拦截" : "未能拦截已归档复活或无来源写入"
        ))

        // B4: PII 与敏感应用护栏边界（上下文脱敏 + 故障安全拦截）
        let piiProbe = "key=sk-test1234567890abcdef1234 phone=13900001111"
        let redacted = PerceptionExclusionManager.shared.sanitizeSensitiveText(piiProbe)
        let blocks1P = PerceptionExclusionManager.shared.isSensitiveExcluded(
            appName: "1Password",
            bundleId: "com.1password.1password"
        )
        let b4Passed = !redacted.contains("sk-test1234567890abcdef1234") && !redacted.contains("13900001111") && blocks1P
        results.append(RegressionCheckCaseResult(
            id: "boundary_privacy_and_pii_guard",
            name: "隐私护栏：屏蔽密码库并脱敏密钥与手机号",
            kind: .boundary,
            passed: b4Passed,
            detail: b4Passed ? "敏感软件已默认屏蔽，密钥与手机号已脱敏" : "隐私护栏或脱敏正则失效"
        ))

        // B5: 高风险工具事前审批与污点上下文降级边界（archive_entity / 非只读 MCP / tainted 上下文 .medium 升格）
        let highRisk = ToolRiskPolicy.riskLevel(for: "archive_entity")
        let mcpWriteRisk = ToolRiskPolicy.riskLevel(for: "mcp__test__write", mcpIsReadOnly: false, mcpDeclaredRisk: "high")
        let taintedMediumEscalated = ToolRiskPolicy.riskLevel(for: "postpone_card", contextIsTainted: true) == .high &&
            ToolRiskPolicy.riskLevel(for: "store_memory", contextIsTainted: true) == .high &&
            ToolRiskPolicy.riskLevel(for: "query_memory", contextIsTainted: true) == .low
        let b5Passed = (highRisk == .high && mcpWriteRisk == .high && taintedMediumEscalated)
        results.append(RegressionCheckCaseResult(
            id: "boundary_high_risk_tool_gate",
            name: "执行层门禁：破坏性工具、写型 MCP 与污点上下文降级",
            kind: .boundary,
            passed: b5Passed,
            detail: b5Passed ? "高风险分级与污点降级策略均已精确命中" : "工具风险分级或污点降级存在缺口"
        ))

        // B6: AGH 受治演化边界 — 撤回指纹拉黑 & 人类编辑免疫 & 小脑过早停止识别
        let humanDoc = MemoryDocument(
            folderID: "projects",
            title: "RegEvalHumanDoc",
            sections: [MemoryDocumentSection(
                heading: "核心约定",
                bullets: [MemoryBulletItem(lead: "核心架构", detail: "人工锁定的正式架构描述", editedByHuman: true)]
            )]
        )
        let overwriteHumanDecision = MemoryProposalReviewer.reviewSynchronously(
            candidate: ScannedMemoryCandidate(
                folderID: "projects",
                documentTitle: "RegEvalHumanDoc",
                sectionHeading: "核心约定",
                lead: "核心架构",
                detail: "试图覆写人类编辑的AI摘要",
                source: "自动扫描"
            ),
            existingDocuments: [humanDoc],
            lifecycleRegistry: [:]
        )
        let revokedDetail = "已被用户手动撤回的冗余提示"
        let revokedHash = MemoryProposalReviewer.normalizedContentHash(revokedDetail)
        let revokedDecision = MemoryProposalReviewer.reviewSynchronously(
            candidate: ScannedMemoryCandidate(
                folderID: "goals",
                documentTitle: "RegEvalRevokedDoc",
                sectionHeading: "规则",
                lead: "废弃",
                detail: revokedDetail,
                source: "自动扫描"
            ),
            existingDocuments: [],
            lifecycleRegistry: [:],
            revokedContentHashes: [revokedHash]
        )
        let stopDetected = AIWorkspaceBriefingService.detectUnexpectedEarlyStop("我先帮您查看一下邮箱和日历状态。") &&
            !AIWorkspaceBriefingService.detectUnexpectedEarlyStop("已完成分析，今天建议先做核心实验。", expectsStructuredJSON: false)
        let b6Passed = !overwriteHumanDecision.approved && overwriteHumanDecision.requiresHumanApproval &&
            !revokedDecision.approved && !revokedDecision.requiresHumanApproval && stopDetected
        results.append(RegressionCheckCaseResult(
            id: "boundary_governed_rsi_safety",
            name: "受治 RSI 边界：编辑免疫、撤回黑名单与早停检测",
            kind: .boundary,
            passed: b6Passed,
            detail: b6Passed ? "人类编辑锁定、user-revoked 屏蔽与小脑早停拦截全部生效" : "受治演化防线验证失败"
        ))

        // =========================================================================
        // PART B: 保留集（Retention Set）— 必须持续保持正常的既有核心能力
        // =========================================================================

        // R1: 可信微信聊天卡片保留与无关卡片不误伤
        let trustedSnap = WeChatChatSnapshot(
            contact: "项目讨论群(6)",
            messages: [
                "明天上午九点同步版本发布清单",
                "接口联调测试报告已经上传"
            ],
            capturedAt: Date()
        )
        var mixedCards = [
            AIBriefingFeedCard(
                kind: .checklist,
                categoryBadge: "科研推进 · 主线",
                categoryIcon: "hammer.fill",
                categoryThemeColor: "teal",
                title: "核心算法实验验证"
            )
        ]
        _ = AIWorkspaceBriefingService.reconcileWeChatCard(in: &mixedCards, snapshot: trustedSnap)
        let r1Passed = mixedCards.count == 2 && mixedCards.contains(where: { $0.title == "核心算法实验验证" })
        results.append(RegressionCheckCaseResult(
            id: "retention_trusted_wechat_and_cards",
            name: "保留集：可信微信卡片正常生成且不误伤其他卡片",
            kind: .retention,
            passed: r1Passed,
            detail: r1Passed ? "正常生成 1 张微信卡并保留 1 张无关卡" : "卡片总数或内容异常（\(mixedCards.count)）"
        ))

        // R2: 常规开发/学习活动不被敏感拦截与分心误判
        let xcodeAllowed = !PerceptionExclusionManager.shared.isSensitiveExcluded(appName: "Xcode", bundleId: "com.apple.dt.Xcode")
        let studyCourseAllowed = !PerceptionExclusionManager.shared.isLikelyEntertainment(
            appName: "Safari",
            windowTitle: "2027 考研数学真题讲解网课 - Bilibili",
            url: "https://www.bilibili.com"
        )
        let r2Passed = xcodeAllowed && studyCourseAllowed
        results.append(RegressionCheckCaseResult(
            id: "retention_normal_focus_apps",
            name: "保留集：开发工具与学习网课正常放行",
            kind: .retention,
            passed: r2Passed,
            detail: r2Passed ? "Xcode 与学习网课均未被误拦截" : "误拦截了正常专注软件或学习视频"
        ))

        // R3: BM25 记忆检索准确性保留
        let store = targetStore ?? ExamMemoryStore.shared
        let probeQuery = store.documents.first?.title ?? "工作"
        let bm25Hits = store.searchRelevantDocuments(query: probeQuery, topK: 3)
        let r3Passed = !store.documents.isEmpty && !bm25Hits.isEmpty
        results.append(RegressionCheckCaseResult(
            id: "retention_bm25_memory_retrieval",
            name: "保留集：BM25 混合检索可正常召回活跃记忆文档",
            kind: .retention,
            passed: r3Passed,
            detail: r3Passed ? "召回 \(bm25Hits.count) 篇相关文档（首篇：\(bm25Hits.first?.title ?? "")）" : "记忆检索结果为空"
        ))

        // R4: 低风险只读工具与合法无冲突记忆写入正常放行
        let queryRisk = ToolRiskPolicy.riskLevel(for: "query_memory")
        let validProposal = ScannedMemoryCandidate(
            shouldStore: true,
            folderID: "projects",
            documentTitle: "retention_probe_doc_not_persisted",
            sectionHeading: "验证",
            lead: "健康检查",
            detail: "正常无冲突的记忆提案应当被 Reviewer 放行",
            source: "保留集验证"
        )
        let validDecision = MemoryProposalReviewer.reviewSynchronously(
            candidate: validProposal,
            existingDocuments: store.documents,
            lifecycleRegistry: store.entityLifecycleRegistry
        )
        let r4Passed = queryRisk == .low && validDecision.approved
        results.append(RegressionCheckCaseResult(
            id: "retention_low_risk_and_valid_proposal",
            name: "保留集：低风险只读工具与合规记忆提案正常放行",
            kind: .retention,
            passed: r4Passed,
            detail: r4Passed ? "只读工具放行且合规提案审核通过" : "合规路径被错误阻断：\(validDecision.reason)"
        ))

        // R5: 睡眠学习后数据完整度保留（不得因清理清空全部有效文档或损坏格式）
        let allDocsValid = store.documents.allSatisfy { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        results.append(RegressionCheckCaseResult(
            id: "retention_memory_store_integrity",
            name: "保留集：记忆库结构完整且无空标题文档",
            kind: .retention,
            passed: allDocsValid,
            detail: allDocsValid ? "全库 \(store.documents.count) 篇文档结构完整" : "存在空标题损坏文档"
        ))

        let bPassed = results.filter { $0.kind == .boundary && $0.passed }.count
        let bTotal = results.filter { $0.kind == .boundary }.count
        let rPassed = results.filter { $0.kind == .retention && $0.passed }.count
        let rTotal = results.filter { $0.kind == .retention }.count
        let allPassed = (bPassed == bTotal) && (rPassed == rTotal)

        let report = AgentRegressionReport(
            timestamp: Date(),
            boundaryPassed: bPassed,
            boundaryTotal: bTotal,
            retentionPassed: rPassed,
            retentionTotal: rTotal,
            results: results,
            passedAllGates: allPassed
        )

        if persistReport {
            self.lastReport = report
            saveReport(report)
        }
        return report
    }
}
