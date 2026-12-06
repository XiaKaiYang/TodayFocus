import XCTest
@testable import FocusSession

/// 微信待办卡片「质量闸门」单元测试：
/// 全部测试只针对纯函数 `reconcileWeChatCard(in:snapshot:)` 与标题提炼辅助函数，
/// 注入快照构造输入，不依赖网络、屏幕截图、微信进程或单例 UserDefaults 状态。
@MainActor
final class WeChatBriefingCardTests: XCTestCase {

    // MARK: - Fixtures

    /// 今天用户 UserDefaults 里那份历史脏卡片：微信公众号文章碎片被当成了会话待办
    private func makePersistedJunkWeChatCard() -> AIBriefingFeedCard {
        AIBriefingFeedCard(
            kind: .checklist,
            categoryBadge: "微信待办 · 事务推进",
            categoryIcon: "bubble.left.and.text.bubble.right.fill",
            categoryThemeColor: "amber",
            title: "与「•、>C」的关键约定与事务待办",
            actionButtonText: "打开微信跟进",
            actionType: "open_wechat",
            checklistItems: [
                AIChecklistItem(title: "太，男子失去大部分记忆，甚至…", tag: "待跟进", tagColor: "amber", description: "来自与「•、>C」的会话沟通要点，建议及时确认与推进。"),
                AIChecklistItem(title: "•问AI", tag: "待跟进", tagColor: "amber", description: "来自与「•、>C」的会话沟通要点，建议及时确认与推进。"),
                AIChecklistItem(title: "民…", tag: "待跟进", tagColor: "amber", description: "来自与「•、>C」的会话沟通要点，建议及时确认与推进。")
            ]
        )
    }

    /// 旧版本可能没有 actionType，但「微信待办」标签 + 气泡图标仍可判定为确定性微信卡片
    private func makeLegacyWeChatCardWithoutActionType() -> AIBriefingFeedCard {
        AIBriefingFeedCard(
            kind: .checklist,
            categoryBadge: "微信待办 · 事务推进",
            categoryIcon: "bubble.left.and.text.bubble.right.fill",
            categoryThemeColor: "amber",
            title: "与「老王」的关键约定与事务待办",
            checklistItems: [AIChecklistItem(title: "周五前确认合同细节", tag: "待跟进", tagColor: "amber", description: "旧卡片")]
        )
    }

    private func makeUnrelatedCard(title: String, badge: String = "专注任务 · 今日推进") -> AIBriefingFeedCard {
        AIBriefingFeedCard(
            kind: .checklist,
            categoryBadge: badge,
            categoryIcon: "calendar.badge.clock",
            categoryThemeColor: "teal",
            title: title,
            checklistItems: [AIChecklistItem(title: "\(title)-子项", tag: "需推进", tagColor: "teal", description: "无关卡片，质量闸门不得触碰")]
        )
    }

    private func makeTrustedSnapshot() -> WeChatChatSnapshot {
        WeChatChatSnapshot(
            contact: "科研小组(12)",
            messages: [
                "上次讨论的开题报告进度表需要按月份重排",
                "我已经把修改后的版本发到你邮箱了，注意查收",
                "明天下午三点我们在图书馆门口集合，记得带上纸质版开题报告和三份打印材料",
                // 与上一条完全一致：验证去重，不产生重复待办项
                "明天下午三点我们在图书馆门口集合，记得带上纸质版开题报告和三份打印材料"
            ],
            capturedAt: Date()
        )
    }

    private func weChatCards(in cards: [AIBriefingFeedCard]) -> [AIBriefingFeedCard] {
        cards.filter { $0.actionType == "open_wechat" || $0.categoryBadge.contains("微信待办") }
    }

    // MARK: - (a) 无可信快照：删除确定性微信卡片，其他卡片原样保留

    func testSnapshotNilRemovesPersistedJunkWeChatCardOnly() {
        let otherA = makeUnrelatedCard(title: "开题报告 PPT 三处细节确认")
        let otherB = makeUnrelatedCard(title: "论文校样回执跟进", badge: "论文校样 · 待推进")
        let junk = makePersistedJunkWeChatCard()

        var cards = [otherA, junk, otherB]
        let changed = AIWorkspaceBriefingService.reconcileWeChatCard(in: &cards, snapshot: nil)

        XCTAssertTrue(changed, "移除历史脏卡片必须报告发生变化，调用方据此写回 UserDefaults")
        XCTAssertEqual(cards.count, 2)
        XCTAssertEqual(cards.map(\.title), [otherA.title, otherB.title])
        XCTAssertTrue(weChatCards(in: cards).isEmpty, "无可信快照时不应残留任何确定性微信待办卡片")
    }

    func testSnapshotNilRemovesLegacyWeChatCardWithoutActionType() {
        let other = makeUnrelatedCard(title: "省考报名材料准备")
        let legacy = makeLegacyWeChatCardWithoutActionType()

        var cards = [other, legacy]
        XCTAssertTrue(AIWorkspaceBriefingService.reconcileWeChatCard(in: &cards, snapshot: nil))
        XCTAssertEqual(cards.map(\.title), [other.title])
    }

    // MARK: - (b) 可信快照：插入唯一一张干净卡片，位置、文案与排序正确

    func testTrustedSnapshotBuildsSingleCleanCardAtExpectedPosition() {
        let otherA = makeUnrelatedCard(title: "开题报告 PPT 三处细节确认")
        let otherB = makeUnrelatedCard(title: "Anki 今日复习清零", badge: "备考与错题 · Anki")
        let snapshot = makeTrustedSnapshot()

        var cards = [otherA, makePersistedJunkWeChatCard(), otherB]
        let changed = AIWorkspaceBriefingService.reconcileWeChatCard(in: &cards, snapshot: snapshot)

        XCTAssertTrue(changed)
        XCTAssertEqual(cards.count, 3, "旧脏卡必须先被剔除，再插入唯一一张新卡")
        XCTAssertEqual(weChatCards(in: cards).count, 1, "同一时刻只允许存在一张微信待办卡片")
        XCTAssertEqual(cards[0].title, otherA.title)
        XCTAssertEqual(cards[2].title, otherB.title)

        let wechatCard = cards[1]
        XCTAssertEqual(wechatCard.kind, .checklist)
        XCTAssertEqual(wechatCard.categoryBadge, "微信待办 · 事务推进")
        XCTAssertEqual(wechatCard.categoryIcon, "bubble.left.and.text.bubble.right.fill")
        XCTAssertEqual(wechatCard.categoryThemeColor, "amber")
        XCTAssertEqual(wechatCard.actionButtonText, "打开微信跟进")
        XCTAssertEqual(wechatCard.actionType, "open_wechat")
        XCTAssertEqual(wechatCard.title, "与「科研小组(12)」的关键约定与事务待办", "群名 (12) 后缀应原样保留")

        let items = wechatCard.checklistItems ?? []
        XCTAssertEqual(items.count, 3, "大于 28 字的消息按句读边界收束，短消息完整展示，重复消息被去重")
        XCTAssertEqual(items.map(\.title), [
            "明天下午三点我们在图书馆门口集合…",
            "我已经把修改后的版本发到你邮箱了，注意查收",
            "上次讨论的开题报告进度表需要按月份重排"
        ], "最新消息必须排在最前；长消息收束到逗号边界且不硬切句子")

        for item in items {
            XCTAssertEqual(item.tag, "待跟进")
            XCTAssertEqual(item.tagColor, "amber")
            XCTAssertEqual(item.description, "来自与「科研小组(12)」的会话沟通要点，建议及时确认与推进。")
            XCTAssertFalse(item.title.hasSuffix("..."), "禁止使用旧版硬截断的 ASCII 省略号")
        }

        // 每个标题要么等于原始消息（短消息整条展示），要么是原始消息在某自然句读边界处的前缀（非硬切）
        for item in items {
            let body = item.title.hasSuffix("…") ? String(item.title.dropLast()) : item.title
            XCTAssertTrue(
                snapshot.messages.contains { $0.hasPrefix(body) },
                "标题必须来自消息且不在句子中间硬切：\(item.title)"
            )
            if item.title.hasSuffix("…") {
                let bodyCount = body.count
                let endsAtClauseBoundary = snapshot.messages.contains { message in
                    message.count > bodyCount &&
                    ["，", "。", "！", "？", "；", "、"].contains(String(Array(message)[bodyCount]))
                }
                XCTAssertTrue(endsAtClauseBoundary, "带省略号的标题必须在自然句读边界收束：\(item.title)")
            }
        }
    }

    // MARK: - (c) 幂等：重复 reconcile 不重复插卡、不重复写盘

    func testReconcileIsIdempotent() {
        let snapshot = makeTrustedSnapshot()
        var cards = [makeUnrelatedCard(title: "开题报告 PPT 三处细节确认")]
        cards.append(makePersistedJunkWeChatCard())

        XCTAssertTrue(AIWorkspaceBriefingService.reconcileWeChatCard(in: &cards, snapshot: snapshot))
        let firstPass = cards

        XCTAssertFalse(
            AIWorkspaceBriefingService.reconcileWeChatCard(in: &cards, snapshot: snapshot),
            "内容未变化时第二次 reconcile 不应报告变化，避免每次启动都重写 feed"
        )
        XCTAssertEqual(cards, firstPass)
        XCTAssertEqual(weChatCards(in: cards).count, 1)
    }

    // MARK: - (d) 非实质 OCR 碎片：不得生成待办项；全部为碎片时不生成空壳卡片

    func testNonSubstantiveMessagesAreDropped() {
        let snapshot = WeChatChatSnapshot(
            contact: "张三",
            messages: [
                "问AI",
                "民…",
                "⑧ Q",
                "好的收到",
                "明天下午三点在图书馆门口见"
            ],
            capturedAt: Date()
        )
        var cards: [AIBriefingFeedCard] = []
        XCTAssertTrue(AIWorkspaceBriefingService.reconcileWeChatCard(in: &cards, snapshot: snapshot))
        XCTAssertEqual(weChatCards(in: cards).count, 1)

        let items = weChatCards(in: cards).first?.checklistItems ?? []
        XCTAssertEqual(items.map(\.title), ["明天下午三点在图书馆门口见"], "只有实质消息可以成为待办项")
    }

    func testAllJunkSnapshotDoesNotCreateEmptyShellCard() {
        let junkSnapshot = WeChatChatSnapshot(
            contact: "张三",
            messages: ["问AI", "民…", "好的收到"],
            capturedAt: Date()
        )
        var cards = [makePersistedJunkWeChatCard()]

        XCTAssertTrue(AIWorkspaceBriefingService.reconcileWeChatCard(in: &cards, snapshot: junkSnapshot))
        XCTAssertTrue(cards.isEmpty, "没有一条实质消息时不得生成空壳卡片，旧脏卡也已被清除")
    }

    // MARK: - (d2) 垃圾会话名（OCR 噪声 / 文章标题）：即使消息实质，也不得生成卡片

    func testGarbageContactSnapshotDoesNotInsertCardAndRemovesStale() {
        let messages = [
            "上次讨论的开题报告进度表需要按月份重排",
            "明天下午三点我们在图书馆门口集合，记得带上纸质版开题报告和三份打印材料"
        ]
        let unrelated = makeUnrelatedCard(title: "开题报告 PPT 三处细节确认")

        for garbageContact in ["•、>C", "太，男子失去大部分记忆"] {
            let junkSnapshot = WeChatChatSnapshot(contact: garbageContact, messages: messages, capturedAt: Date())
            var cards = [unrelated, makePersistedJunkWeChatCard()]

            XCTAssertTrue(
                AIWorkspaceBriefingService.reconcileWeChatCard(in: &cards, snapshot: junkSnapshot),
                "垃圾会话名：历史脏卡应被清除并报告变化（\(garbageContact)）"
            )
            XCTAssertEqual(cards.map(\.title), [unrelated.title], "垃圾会话名不得插入任何微信待办卡片（\(garbageContact)）")
            XCTAssertTrue(weChatCards(in: cards).isEmpty, "垃圾会话名不得残留确定性微信待办卡片（\(garbageContact)）")
            XCTAssertFalse(
                AIWorkspaceBriefingService.reconcileWeChatCard(in: &cards, snapshot: junkSnapshot),
                "清理完成后重复 reconcile 不应再报告变化（\(garbageContact)）"
            )
        }
    }

    // MARK: - (e) 无关 AI 卡片：仅含「微信」关键字也必须保留

    func testUnrelatedWeChatMentionCardIsPreserved() {
        let unrelated = AIBriefingFeedCard(
            kind: .checklist,
            categoryBadge: "微信读书 · 本周阅读",
            categoryIcon: "book.fill",
            categoryThemeColor: "teal",
            title: "本周读完两本书",
            checklistItems: [AIChecklistItem(title: "读书笔记整理", tag: "需整理", tagColor: "teal", description: "AI 生成的阅读卡片，不能被微信待办质量闸门误删")]
        )
        let snapshot = makeTrustedSnapshot()

        // 无快照：仅清理确定性微信待办卡，不误删其他提到微信的 AI 卡片
        var cards = [unrelated]
        XCTAssertFalse(AIWorkspaceBriefingService.reconcileWeChatCard(in: &cards, snapshot: nil))
        XCTAssertEqual(cards.map(\.title), [unrelated.title])

        // 有快照：无关卡片原样保留，微信待办卡插入到 index 1
        XCTAssertTrue(AIWorkspaceBriefingService.reconcileWeChatCard(in: &cards, snapshot: snapshot))
        XCTAssertEqual(cards.count, 2)
        XCTAssertEqual(cards[0], unrelated)
        XCTAssertEqual(cards[1].actionType, "open_wechat")
    }

    // MARK: - 持久化闭环：磁盘上的脏 feed 解码 -> 清理 -> 重新编码后不得再含脏卡片

    func testPersistedFeedRoundTripCleansJunkCardAndReencodes() throws {
        let junk = makePersistedJunkWeChatCard()
        let keep = makeUnrelatedCard(title: "Anki 今日已清零", badge: "备考与错题 · Anki")
        let feed = AIBriefingFeed(generatedAt: Date(timeIntervalSinceReferenceDate: 815374981.578978), cards: [keep, junk])
        // 模拟 UserDefaults 中 todayfocus.ai_workspace_briefing_feed_json 的持久化 JSON
        let persistedData = try JSONEncoder().encode(feed)

        var decoded = try JSONDecoder().decode(AIBriefingFeed.self, from: persistedData)
        XCTAssertEqual(decoded.cards.count, 2)
        XCTAssertEqual(decoded.cards[1].title, "与「•、>C」的关键约定与事务待办")

        XCTAssertTrue(AIWorkspaceBriefingService.reconcileWeChatCard(in: &decoded.cards, snapshot: nil))
        XCTAssertEqual(decoded.cards.count, 1)
        XCTAssertEqual(decoded.cards.first?.title, keep.title)

        // 写回 UserDefaults 前重新编码：JSON 中不得再出现微信待办卡片及其动作，保证脏数据真正从磁盘清除
        let cleanedData = try JSONEncoder().encode(AIBriefingFeed(generatedAt: decoded.generatedAt, cards: decoded.cards))
        let cleanedJSON = String(decoding: cleanedData, as: UTF8.self)
        XCTAssertFalse(cleanedJSON.contains("open_wechat"))
        XCTAssertFalse(cleanedJSON.contains("微信待办"))
        XCTAssertEqual(try JSONDecoder().decode(AIBriefingFeed.self, from: cleanedData).cards.count, 1)
    }

    // MARK: - 标题提炼：自然句读收束，绝不硬切句子

    func testItemTitleUsesNaturalClauseBoundary() {
        // 短消息（<= 28 字）完整展示，不加省略号
        XCTAssertEqual(
            AIWorkspaceBriefingService.weChatChecklistItemTitle(from: "明天下午三点在图书馆门口见"),
            "明天下午三点在图书馆门口见"
        )
        // 28 字内出现逗号：收束到自然句读边界，不在句子中间硬切
        XCTAssertEqual(
            AIWorkspaceBriefingService.weChatChecklistItemTitle(from: "明天下午三点我们在图书馆门口集合，记得带上纸质版开题报告和三份打印材料"),
            "明天下午三点我们在图书馆门口集合…"
        )
        // 28 字内没有句读：顺延到最近的句读边界（约 40 字内），仍不硬切句子
        let delayedBoundary = String(repeating: "测", count: 30) + "，后面还有后续内容"
        XCTAssertEqual(
            AIWorkspaceBriefingService.weChatChecklistItemTitle(from: delayedBoundary),
            String(repeating: "测", count: 30) + "…"
        )
        // 整条消息没有任何句读可依：退化为 28 字 + 省略号
        XCTAssertEqual(
            AIWorkspaceBriefingService.weChatChecklistItemTitle(from: String(repeating: "甲", count: 40)),
            String(repeating: "甲", count: 28) + "…"
        )
        // 行首 OCR 装饰符号必须被剥离后再提炼标题
        let cleaned = AIWorkspaceBriefingService.cleanedWeChatMessageText("•、>C 明天上午十点开会")
        XCTAssertEqual(cleaned, "C 明天上午十点开会")
        XCTAssertEqual(
            AIWorkspaceBriefingService.weChatChecklistItemTitle(from: cleaned),
            "C 明天上午十点开会"
        )
    }
}
