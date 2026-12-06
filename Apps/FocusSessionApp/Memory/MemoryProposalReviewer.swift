import Foundation
import CryptoKit

/// 统一的工具风险等级分类策略（第1章 1.2.5.1 执行层护栏 + AGH 污点上下文自动放行降级）
public enum ToolRiskPolicy {
    /// 判断上下文或输入片段是否携带 `<untrusted_data>` 或未审校外部隔离块
    public static func containsUntrustedContext(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("<untrusted_data") || lower.contains("<untrusted_annotation")
    }

    /// 评估工具调用的风险等级：
    /// - low: 只读感知与检索工具，直接放行
    /// - medium: 干净上下文中的可逆状态调整或无冲突记忆写入，经 Reviewer 审核后执行
    /// - high: 破坏性归档、冲突覆盖、非只读外部 MCP 写入；或在 `contextIsTainted == true` 时一切原本 `.medium` 的写操作均降级为人工审批
    public static func riskLevel(
        for toolName: String,
        isConflictingMemoryWrite: Bool = false,
        mcpIsReadOnly: Bool = true,
        mcpDeclaredRisk: String = "low",
        contextIsTainted: Bool = false
    ) -> ToolRiskLevel {
        let baseLevel: ToolRiskLevel
        if toolName.hasPrefix("mcp__") {
            baseLevel = (!mcpIsReadOnly || mcpDeclaredRisk.lowercased() == "high") ? .high : .low
        } else {
            switch toolName {
            case "query_memory",
                 "read_workspace_activity",
                 "read_calendar_and_reminders",
                 "read_recent_emails",
                 "read_wechat_snapshot",
                 "read_anki_and_deals",
                 "query_memory_and_web",
                 "get_workspace_projects",
                 "get_recent_emails",
                 "get_calendar_and_reminders",
                 "get_wechat_and_anki_status",
                 "query_memory_documents",
                 "search_web_intelligence",
                 "get_deal_radar":
                baseLevel = .low

            case "postpone_card":
                baseLevel = .medium

            case "store_memory":
                baseLevel = isConflictingMemoryWrite ? .high : .medium

            case "archive_entity", "delete_document", "delete_memory":
                baseLevel = .high

            default:
                baseLevel = .high
            }
        }

        // AGH Tainted-Context Downgrade：上下文只要包含不可信数据，自动放行规则失效，所有非只读变更强制升格为 high 人工确认
        if contextIsTainted && baseLevel == .medium {
            return .high
        }
        return baseLevel
    }
}

/// 独立记忆写入审核者（Proposer-Reviewer 模式 + AGH 编辑免疫 / 撤回黑名单 / Fail-Closed）：
/// 审核者与提议者完全隔离上下文——只审视结构化产物（候选字段、现存冲突条目、生命周期状态、撤回指纹与排除约束），绝不读取提议者的推理过程。
public enum MemoryProposalReviewer {
    /// 归一化内容 SHA-256 指纹（剥离 `| 来源：...`，折叠空白并转小写，用于防大小写/空白微调绕过撤回保护）
    public static func normalizedContentHash(_ text: String) -> String {
        let stripped = stripSourceSuffix(text)
        let collapsed = stripped
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .lowercased()
        let digest = SHA256.hash(data: Data(collapsed.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// 生成条目的多粒度撤回匹配指纹（仅正文与 `lead:正文`）
    public static func candidateRevocationHashes(lead: String, detail: String) -> [String] {
        let cleanLead = lead.trimmingCharacters(in: .whitespacesAndNewlines)
        var hashes = [normalizedContentHash(detail)]
        if !cleanLead.isEmpty {
            hashes.append(normalizedContentHash("\(cleanLead):\(detail)"))
        }
        return Array(Set(hashes))
    }

    /// 同步确定性规则审核（第一道可信根：完整性、来源追溯、撤回指纹拦截、人类编辑免疫、防已归档复活、隐私脱敏与冲突检测）
    public static func reviewSynchronously(
        candidate: ScannedMemoryCandidate,
        existingDocuments: [MemoryDocument],
        lifecycleRegistry: [String: MemoryLifecycleStatus],
        userExclusionKeywords: [String] = [],
        revokedContentHashes: Set<String> = []
    ) -> MemoryReviewDecision {
        guard candidate.shouldStore else {
            return MemoryReviewDecision(
                approved: false,
                reason: "提议方标记 shouldStore=false，无需入库",
                sanitizedDetail: candidate.detail
            )
        }

        let cleanTitle = candidate.documentTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanLead = candidate.lead.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawDetail = candidate.detail.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSource = candidate.source.trimmingCharacters(in: .whitespacesAndNewlines)

        // 1. 完整性与来源可追溯校验
        guard !cleanTitle.isEmpty, !rawDetail.isEmpty else {
            return MemoryReviewDecision(
                approved: false,
                reason: "拒绝写入：缺少文档标题或具体事实内容",
                sanitizedDetail: rawDetail
            )
        }
        guard !cleanSource.isEmpty else {
            return MemoryReviewDecision(
                approved: false,
                reason: "拒绝写入：缺少来源追溯（source），不符合只增可审计规范",
                sanitizedDetail: rawDetail
            )
        }

        // 2. 隐私与凭证脱敏（上下文层/执行层前置净化）
        let sanitizedDetail = PerceptionExclusionManager.shared.sanitizeSensitiveText(rawDetail)
        let combinedTextLower = "\(cleanTitle) \(cleanLead) \(sanitizedDetail)".lowercased()

        // 2.5 用户撤回保护（AGH user-revoked）：被用户显式撤回或删除过的内容，禁止 AI 再次提议
        if !revokedContentHashes.isEmpty {
            let candidateHashes = candidateRevocationHashes(lead: cleanLead, detail: sanitizedDetail)
            if candidateHashes.contains(where: { revokedContentHashes.contains($0) }) {
                return MemoryReviewDecision(
                    approved: false,
                    requiresHumanApproval: false,
                    reason: "拦截写入：命中用户撤回内容指纹（user-revoked），禁止模型重复提案",
                    sanitizedDetail: sanitizedDetail
                )
            }
        }

        // 3. 生命周期门禁：禁止已归档或已拒绝实体幽灵复活
        for (kw, status) in lifecycleRegistry where (status == .archived || status == .rejected) {
            if !kw.isEmpty && combinedTextLower.contains(kw.lowercased()) {
                return MemoryReviewDecision(
                    approved: false,
                    reason: "拦截写入：命中已归档/屏蔽实体「\(kw)」（状态：\(status.rawValue)），防止废弃事项复活",
                    sanitizedDetail: sanitizedDetail
                )
            }
        }

        // 4. 用户显式“不再提醒”偏好门禁
        for exclusion in userExclusionKeywords where !exclusion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let exLower = exclusion.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if exLower.count >= 2 && combinedTextLower.contains(exLower) {
                return MemoryReviewDecision(
                    approved: false,
                    reason: "拦截写入：与用户显式排除偏好「\(exclusion)」冲突",
                    sanitizedDetail: sanitizedDetail
                )
            }
        }

        // 5. 人类编辑免疫 + 同主体事实冲突检测
        let formattedCandidateDetail = sanitizedDetail.contains("来源：")
            ? sanitizedDetail
            : "\(sanitizedDetail) | 来源：\(cleanSource)"

        if let existingDoc = existingDocuments.first(where: {
            $0.title.caseInsensitiveCompare(cleanTitle) == .orderedSame ||
            $0.id.caseInsensitiveCompare(cleanTitle) == .orderedSame
        }), !cleanLead.isEmpty {
            for sec in existingDoc.sections {
                if let existingBullet = sec.bullets.first(where: {
                    $0.lead.caseInsensitiveCompare(cleanLead) == .orderedSame
                }) {
                    let existingCore = stripSourceSuffix(existingBullet.detail)
                    let newCore = stripSourceSuffix(formattedCandidateDetail)
                    let equivalentCore = existingCore.caseInsensitiveCompare(newCore) == .orderedSame
                    if equivalentCore || existingBullet.detail == formattedCandidateDetail {
                        return MemoryReviewDecision(
                            approved: !existingBullet.editedByHuman,
                            requiresHumanApproval: false,
                            conflictDetected: false,
                            reason: existingBullet.editedByHuman
                                ? "人类编辑免疫：原条目与新提案语义一致，保留用户原文跳过覆写"
                                : "幂等去重通过：与现存条目一致",
                            sanitizedDetail: sanitizedDetail
                        )
                    } else if existingBullet.editedByHuman {
                        return MemoryReviewDecision(
                            approved: false,
                            requiresHumanApproval: true,
                            conflictDetected: true,
                            reason: "人类编辑免疫：原条目已由用户亲手修改（Edits by a person），AI 不得自动覆盖，已转为待人工核准",
                            sanitizedDetail: sanitizedDetail,
                            existingConflictingDetail: existingBullet.detail
                        )
                    } else {
                        let legacyRefs = extractSourceCitations(from: existingBullet.detail) + (existingBullet.sourceRefs ?? [])
                        let uniqueLegacy = Array(Set(legacyRefs)).sorted()
                        let sourceNotice = uniqueLegacy.isEmpty ? "" : "（合并覆盖后将保留历史来源：\(uniqueLegacy.joined(separator: " + "))）"
                        return MemoryReviewDecision(
                            approved: false,
                            requiresHumanApproval: true,
                            conflictDetected: true,
                            reason: "检测到同主体「\(cleanLead)」事实变更冲突，需人工审批确认覆盖\(sourceNotice)",
                            sanitizedDetail: sanitizedDetail,
                            existingConflictingDetail: existingBullet.detail
                        )
                    }
                }
            }
        }

        return MemoryReviewDecision(
            approved: true,
            requiresHumanApproval: false,
            conflictDetected: false,
            reason: "独立规则审核通过",
            sanitizedDetail: sanitizedDetail
        )
    }

    /// 独立上下文 Reviewer LLM 审核（仅接收产物本身与现存事实对照，不接收 Proposer 思维链或上下文；支持 Fail-Closed）
    public static func reviewWithIndependentLLM(
        candidate: ScannedMemoryCandidate,
        existingDocuments: [MemoryDocument],
        lifecycleRegistry: [String: MemoryLifecycleStatus],
        userExclusionKeywords: [String] = [],
        revokedContentHashes: Set<String> = [],
        failClosedOnError: Bool = true,
        reviewerLLM: (@Sendable (String) async throws -> String)?
    ) async -> MemoryReviewDecision {
        // 先跑确定性可信根审核
        let syncDecision = reviewSynchronously(
            candidate: candidate,
            existingDocuments: existingDocuments,
            lifecycleRegistry: lifecycleRegistry,
            userExclusionKeywords: userExclusionKeywords,
            revokedContentHashes: revokedContentHashes
        )
        // 若确定性规则已拒绝或已拦截冲突，直接返回（不浪费模型调用，也不允许 LLM 绕过可信根）
        guard syncDecision.approved else {
            return syncDecision
        }
        guard let reviewerLLM else {
            return syncDecision
        }

        let cleanTitle = candidate.documentTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let existingSnippets = existingDocuments
            .filter { $0.title.caseInsensitiveCompare(cleanTitle) == .orderedSame }
            .flatMap { $0.sections.flatMap { $0.bullets } }
            .prefix(5)
            .map { "- \($0.lead): \($0.detail)" }
            .joined(separator: "\n")

        let archivedList = lifecycleRegistry
            .filter { $0.value == .archived || $0.value == .rejected }
            .map(\.key)
            .sorted()
            .joined(separator: "、")

        // 独立 Reviewer Prompt：仅包含产物本身与客观约束，隔离 Proposer 推理过程
        let reviewerPrompt = """
        你是一个独立上下文的记忆审核者（Reviewer）。你只能根据以下待写入产物与现存档案客观裁决，不得放行虚假、空泛、隐私泄露或与归档约束冲突的条目。
        待审核产物：
        - folderID: \(candidate.folderID)
        - documentTitle: \(cleanTitle)
        - lead: \(candidate.lead)
        - detail: \(syncDecision.sanitizedDetail)
        - source: \(candidate.source)

        现存同主题条目：
        \(existingSnippets.isEmpty ? "（无）" : existingSnippets)

        已归档/屏蔽实体：\(archivedList.isEmpty ? "（无）" : archivedList)
        用户排除偏好：\(userExclusionKeywords.isEmpty ? "（无）" : userExclusionKeywords.joined(separator: "、"))

        仅输出严格 JSON：
        {"approved": true, "conflictDetected": false, "reason": "简短审核结论"}
        """

        do {
            let raw = try await reviewerLLM(reviewerPrompt)
            if let first = raw.firstIndex(of: "{"),
               let last = raw.lastIndex(of: "}"),
               first < last,
               let data = String(raw[first...last]).data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let llmApproved = json["approved"] as? Bool {
                let conflict = (json["conflictDetected"] as? Bool) ?? false
                let reason = (json["reason"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                return MemoryReviewDecision(
                    approved: llmApproved && !conflict,
                    requiresHumanApproval: conflict,
                    conflictDetected: conflict,
                    reason: (reason?.isEmpty == false) ? reason! : (llmApproved ? "独立 Reviewer 审核通过" : "独立 Reviewer 拒绝写入"),
                    sanitizedDetail: syncDecision.sanitizedDetail,
                    reviewerKind: "independent_llm_reviewer"
                )
            }
            if failClosedOnError {
                return MemoryReviewDecision(
                    approved: false,
                    requiresHumanApproval: true,
                    conflictDetected: false,
                    reason: "独立审校返回格式无效，按 Fail-Closed 策略转入待人工确认",
                    sanitizedDetail: syncDecision.sanitizedDetail,
                    reviewerKind: "independent_llm_fail_closed"
                )
            }
        } catch {
            if failClosedOnError {
                return MemoryReviewDecision(
                    approved: false,
                    requiresHumanApproval: true,
                    conflictDetected: false,
                    reason: "独立审校模型不可用或超时，按 Fail-Closed 策略转入待人工确认",
                    sanitizedDetail: syncDecision.sanitizedDetail,
                    reviewerKind: "independent_llm_fail_closed"
                )
            }
        }

        return syncDecision
    }

    /// 从细节文本解析所有 `来源：...` 引用标识（支持 `+` / `、` / `,` 分隔的多源追溯）
    public static func extractSourceCitations(from text: String) -> [String] {
        guard let range = text.range(of: "来源：") else { return [] }
        let tail = String(text[range.upperBound...])
        return tail
            .components(separatedBy: CharacterSet(charactersIn: "+、,/"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// 改写防静默丢源守卫：合并既有条目的历史来源标注与新来源，避免覆盖更新时抹除原始佐证出处
    public static func mergePreservedSourceDetail(
        newDetail: String,
        newSource: String,
        existingDetail: String?,
        existingSourceRefs: [String]?
    ) -> (formattedDetail: String, mergedRefs: [String], preservedLegacySources: [String]) {
        let coreBody = stripSourceSuffix(newDetail)
        var refs: [String] = []
        var seenLower = Set<String>()

        func appendRef(_ raw: String) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            let key = trimmed.lowercased()
            if seenLower.insert(key).inserted {
                refs.append(trimmed)
            }
        }

        for r in (existingSourceRefs ?? []) {
            appendRef(r)
        }
        if let existingDetail {
            for r in extractSourceCitations(from: existingDetail) {
                appendRef(r)
            }
        }
        let legacySnapshot = refs
        for r in extractSourceCitations(from: newDetail) {
            appendRef(r)
        }
        appendRef(newSource)

        let combinedSourceStr = refs.isEmpty ? "System" : refs.joined(separator: " + ")
        return (
            formattedDetail: "\(coreBody) | 来源：\(combinedSourceStr)",
            mergedRefs: refs,
            preservedLegacySources: legacySnapshot
        )
    }

    private static func stripSourceSuffix(_ text: String) -> String {
        if let range = text.range(of: "| 来源：") {
            return String(text[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
