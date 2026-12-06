import XCTest
import CoreGraphics
@testable import FocusSession

/// 微信窗口 OCR 可信度分类器（WeChatCaptureSanitizer）的质量回归测试。
/// 全部为纯文本 + 归一化几何 fixture，不截图、不联网。
final class WeChatCaptureQualityTests: XCTestCase {

    private let mainWindowSize = CGSize(width: 1440, height: 1027)
    private let readerWindowSize = CGSize(width: 720, height: 960)

    // MARK: - 真实坏数据 fixture（当前用户 defaults 里持久化的公众号文章内容）

    private let realJunkContact = "•、>C"
    private let realJunkMessages = [
        "太，男子失去大部分记忆，甚至…⑧ Q",
        "•问AI",
        "民…",
        "男子失去大部分记忆，甚至叫不出孩子名字，半夜却总独自到校门口",
        "站岗，妻子问他为什么站在这里，他说“退伍多少年也要记住站岗这",
        "个事”",
        "青春上海 2026年11月2日 20:53",
        "0 21人",
        "青春上海",
        "中国共产主义青年团上海市委员会 女",
        "近日",
        "一条退役武警老兵的视频"
    ]

    // MARK: - 工具

    private func line(
        _ text: String,
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        height: CGFloat = 0.02,
        confidence: Float = 0.9
    ) -> WeChatOCRObservation {
        WeChatOCRObservation(
            text: text,
            boundingBox: CGRect(x: x, y: y, width: width, height: height),
            confidence: confidence
        )
    }

    /// 主微信窗口（1440x1027）里左侧会话列表的几行文字：证明这是主窗口而不是独立阅读窗口
    private func sidebarLines() -> [WeChatOCRObservation] {
        [
            line("李四", x: 0.09, y: 0.80, width: 0.06, height: 0.015),
            line("昨天 20:53", x: 0.09, y: 0.775, width: 0.10, height: 0.015),
            line("王五", x: 0.09, y: 0.70, width: 0.06, height: 0.015),
            line("周五见", x: 0.09, y: 0.675, width: 0.08, height: 0.015)
        ]
    }

    /// 主窗口聊天：标题「张三」+ 左收 2 行气泡 + 右发 2 行气泡 + 底部「发送」
    private func syntheticChatLines() -> [WeChatOCRObservation] {
        sidebarLines() + [
            // 聊天标题：聊天面板左上，短文本，midY≈0.95
            line("张三", x: 0.30, y: 0.945, width: 0.035),
            // 左收多行气泡（应在同一气泡内合并）
            line("明天下午三点", x: 0.37, y: 0.660, width: 0.16),
            line("在公司楼下见", x: 0.37, y: 0.634, width: 0.18),
            // 右发多行气泡（右缘贴近窗口右侧）
            line("好的我准时到", x: 0.72, y: 0.600, width: 0.19),
            line("记得带合同", x: 0.72, y: 0.574, width: 0.13),
            // 底部发送按钮：聊天界面独有
            line("发送", x: 0.90, y: 0.028, width: 0.045, height: 0.018)
        ]
    }

    /// 公众号「消息阅读」独立窗口：无左侧会话列表、无发送按钮、单列正文 + 发布时间 + 底部操作栏
    private func readerWindowLines() -> [WeChatOCRObservation] {
        [
            line("消息阅读", x: 0.40, y: 0.965, width: 0.20, height: 0.018),
            line("太，男子失去大部分记忆，甚至…⑧ Q", x: 0.06, y: 0.860, width: 0.80, height: 0.024),
            line("•问AI", x: 0.90, y: 0.930, width: 0.05, height: 0.018),
            line("民…", x: 0.06, y: 0.840, width: 0.05, height: 0.018),
            line("男子失去大部分记忆，甚至叫不出孩子名字，半夜却总独自到校门口", x: 0.06, y: 0.800, width: 0.85),
            line("站岗，妻子问他为什么站在这里，他说“退伍多少年也要记住站岗这", x: 0.06, y: 0.760, width: 0.85),
            line("个事”", x: 0.06, y: 0.720, width: 0.05, height: 0.018),
            line("青春上海 2026年11月2日 20:53", x: 0.06, y: 0.660, width: 0.50, height: 0.018),
            line("0 21人", x: 0.06, y: 0.400, width: 0.09, height: 0.018),
            line("青春上海", x: 0.06, y: 0.630, width: 0.10, height: 0.018),
            line("中国共产主义青年团上海市委员会 女", x: 0.06, y: 0.600, width: 0.45, height: 0.018),
            line("近日", x: 0.06, y: 0.560, width: 0.05, height: 0.018),
            line("一条退役武警老兵的视频", x: 0.06, y: 0.520, width: 0.30),
            line("写留言", x: 0.30, y: 0.045, width: 0.08, height: 0.018),
            line("赞", x: 0.55, y: 0.045, width: 0.03, height: 0.018),
            line("在看", x: 0.62, y: 0.045, width: 0.06, height: 0.018),
            line("分享", x: 0.69, y: 0.045, width: 0.06, height: 0.018)
        ]
    }

    // MARK: - (a) 真实坏数据：启动时持久化校验必须拒绝

    func testRealJunkPersistedCaptureIsRejected() {
        XCTAssertNil(
            WeChatCaptureSanitizer.validatePersistedCapture(
                contact: realJunkContact,
                messages: realJunkMessages
            ),
            "公众号文章噪声（会话名「•、>C」+ 12 行文章内容）不得通过持久化校验"
        )
    }

    func testRealJunkPersistedCaptureRejectedEvenWithPlausibleContact() {
        XCTAssertNil(
            WeChatCaptureSanitizer.validatePersistedCapture(
                contact: "张三",
                messages: realJunkMessages
            ),
            "即使会话名看起来正常，文章正文痕迹也必须让整条持久化捕获失效"
        )
    }

    func testRealJunkWithoutPublishDateRejectedByAccountInfo() {
        let withoutPublishDate = realJunkMessages.filter { $0 != "青春上海 2026年11月2日 20:53" }
        XCTAssertNil(
            WeChatCaptureSanitizer.validatePersistedCapture(
                contact: "张三",
                messages: withoutPublishDate
            ),
            "公众号账号简介行（如「…委员会 女」）同样必须拒绝，避免 OCR 漏掉发布时间时放行脏数据"
        )
    }

    func testValidPersistedCaptureIsAccepted() {
        let result = WeChatCaptureSanitizer.validatePersistedCapture(
            contact: "张三",
            messages: ["明天下午三点在公司楼下见", "记得带合同，签完字发我一份"]
        )
        XCTAssertEqual(result?.contact, "张三")
        XCTAssertEqual(result?.messages.count, 2)
    }

    // MARK: - (b) 合成聊天几何：真实 WeChat 4.1.x 版式（1440x1027）

    func testSyntheticChatGeometryClassifiedAsChatting() {
        let result = WeChatCaptureSanitizer.analyze(
            observations: syntheticChatLines(),
            windowSize: mainWindowSize
        )
        XCTAssertEqual(result.kind, .chatting, "合成聊天几何应判定为 chatting，实际：\(result.kind.rawValue) / \(result.reason)")
        XCTAssertEqual(result.contact, "张三")
        XCTAssertTrue(result.isUsableChat)
    }

    func testSyntheticChatMergesWrappedIncomingAndOutgoingMessages() {
        let result = WeChatCaptureSanitizer.analyze(
            observations: syntheticChatLines(),
            windowSize: mainWindowSize
        )
        XCTAssertEqual(
            result.messages,
            ["明天下午三点在公司楼下见", "好的我准时到记得带合同"],
            "同一气泡内的折行应按左缘对齐 + 小垂直间隙合并，中文之间不加空格"
        )
    }

    func testIncomingOnlyChatWithCenteredTimestampIsChatting() {
        let observations = sidebarLines() + [
            line("张三", x: 0.30, y: 0.945, width: 0.035),
            line("明天下午三点在楼下见", x: 0.37, y: 0.700, width: 0.22),
            line("文件我已经带到现场了", x: 0.37, y: 0.660, width: 0.24),
            // 聊天独有：消息区居中的时间分隔符（没有 OCR 到「发送」也能识别为聊天）
            line("昨天 20:53", x: 0.555, y: 0.500, width: 0.09, height: 0.018)
        ]
        let result = WeChatCaptureSanitizer.analyze(observations: observations, windowSize: mainWindowSize)
        XCTAssertEqual(result.kind, .chatting, "仅收消息 + 居中时间分隔符应判定 chatting，实际：\(result.kind.rawValue) / \(result.reason)")
        XCTAssertEqual(result.messages.count, 2)
    }

    func testShortNumericChatMessagesAreNotArticle() {
        let observations = sidebarLines() + [
            line("张三", x: 0.30, y: 0.945, width: 0.035),
            line("1", x: 0.37, y: 0.700, width: 0.02),
            line("2", x: 0.37, y: 0.660, width: 0.02),
            line("3", x: 0.37, y: 0.620, width: 0.02),
            line("发送", x: 0.90, y: 0.028, width: 0.045, height: 0.018)
        ]
        let result = WeChatCaptureSanitizer.analyze(observations: observations, windowSize: mainWindowSize)
        XCTAssertNotEqual(result.kind, .article, "聊天里发「1」「2」不能被数字模式误判成公众号文章")
        XCTAssertNotEqual(result.kind, .chatting, "纯数字短消息不构成有效聊天内容")
    }

    // MARK: - (c) 公众号阅读页 / 文章标志词

    func testReaderWindowArticleIsNeverChatting() {
        let result = WeChatCaptureSanitizer.analyze(
            observations: readerWindowLines(),
            windowSize: readerWindowSize
        )
        XCTAssertNotEqual(result.kind, .chatting, "「消息阅读」独立阅读窗口绝不能判定为聊天，实际：\(result.reason)")
        XCTAssertEqual(result.kind, .article, "阅读页应有足够强文章信号（阅读器标题/写留言/发布时间/账号简介），实际：\(result.reason)")
        XCTAssertNil(result.contact, "阅读页不得产出可持久化的会话名")
    }

    func testArticleMarkersClassifiedAsArticle() {
        let observations = [
            line("消息阅读", x: 0.40, y: 0.965, width: 0.20, height: 0.018),
            line("青春上海", x: 0.06, y: 0.900, width: 0.12, height: 0.02),
            line("男子失去大部分记忆，甚至叫不出孩子名字", x: 0.06, y: 0.860, width: 0.80, height: 0.024),
            line("阅读原文", x: 0.06, y: 0.060, width: 0.12, height: 0.018),
            line("写留言", x: 0.40, y: 0.040, width: 0.08, height: 0.018)
        ]
        let result = WeChatCaptureSanitizer.analyze(observations: observations, windowSize: readerWindowSize)
        XCTAssertEqual(result.kind, .article, "阅读原文/写留言等强文章标志词应判定 article，实际：\(result.kind.rawValue) / \(result.reason)")
    }

    // MARK: - (c2) 主窗口真实聊天内容不得被阅读器专属词误判为文章（Lead 真机截图回归）

    func testMainChatWithSharedMiniProgramCardIsStillChatting() {
        // 真实聊天里转发的小程序卡片 / 公众号文章会 OCR 出「小程序」「公众号」字样
        let observations = sidebarLines() + [
            line("张三", x: 0.30, y: 0.945, width: 0.035),
            line("给你分享一个小程序", x: 0.37, y: 0.720, width: 0.22),
            line("还有这个公众号文章", x: 0.37, y: 0.694, width: 0.22),
            line("好的我看看", x: 0.72, y: 0.630, width: 0.11),
            line("稍后回你", x: 0.72, y: 0.604, width: 0.10),
            line("发送", x: 0.90, y: 0.028, width: 0.045, height: 0.018)
        ]
        let result = WeChatCaptureSanitizer.analyze(observations: observations, windowSize: mainWindowSize)
        XCTAssertEqual(result.kind, .chatting, "主窗口聊天含「小程序/公众号」卡片文字时必须仍是 chatting，实际：\(result.kind.rawValue) / \(result.reason)")
        XCTAssertTrue(result.messages.contains(where: { $0.contains("小程序") }))
        XCTAssertTrue(result.messages.contains(where: { $0.contains("公众号") }))
    }

    func testMainChatMentioningAdOrCommitteeIsStillChatting() {
        // 工作/生活聊天里的「广告」「业主委员会」不能触发阅读页判定
        let observations = sidebarLines() + [
            line("张三", x: 0.30, y: 0.945, width: 0.035),
            line("业主委员会的广告贴我看到了", x: 0.37, y: 0.700, width: 0.30),
            line("我下午去物业问一下", x: 0.72, y: 0.620, width: 0.20),
            line("发送", x: 0.90, y: 0.028, width: 0.045, height: 0.018)
        ]
        let result = WeChatCaptureSanitizer.analyze(observations: observations, windowSize: mainWindowSize)
        XCTAssertEqual(result.kind, .chatting, "主窗口聊天含「广告/委员会」时必须仍是 chatting，实际：\(result.kind.rawValue) / \(result.reason)")
    }

    // MARK: - (c3) 窗口标题栏 / 红绿灯噪声不得被当成会话名

    func testHeaderCandidateIgnoresWindowChromeGarbage() {
        // 真机截图回归：标题栏 OCR 出的「Z-口」位于 midY≈0.98 / minX≈0.85，不是聊天标题
        let observations = sidebarLines() + [
            line("Z-口", x: 0.853, y: 0.975, width: 0.04, height: 0.018),
            line("×", x: 0.94, y: 0.975, width: 0.02, height: 0.018),
            line("张三", x: 0.30, y: 0.945, width: 0.035),
            line("明天下午三点在楼下见", x: 0.37, y: 0.700, width: 0.22),
            line("好的我准时到", x: 0.72, y: 0.630, width: 0.13),
            line("发送", x: 0.90, y: 0.028, width: 0.045, height: 0.018)
        ]
        let result = WeChatCaptureSanitizer.analyze(observations: observations, windowSize: mainWindowSize)
        XCTAssertEqual(result.kind, .chatting)
        XCTAssertEqual(result.contact, "张三", "必须选中真正的聊天标题，而不是标题栏噪声")
    }

    func testNoValidHeaderFallsBackToOther() {
        // 聊天标题被 OCR 漏掉、顶部只剩标题栏噪声：保守返回 .other，绝不编造 contact
        let observations = sidebarLines() + [
            line("Z-口", x: 0.853, y: 0.975, width: 0.04, height: 0.018),
            line("明天下午三点在楼下见", x: 0.37, y: 0.700, width: 0.22),
            line("好的我准时到", x: 0.72, y: 0.630, width: 0.13),
            line("发送", x: 0.90, y: 0.028, width: 0.045, height: 0.018)
        ]
        let result = WeChatCaptureSanitizer.analyze(observations: observations, windowSize: mainWindowSize)
        XCTAssertEqual(result.kind, .other, "无可信会话名时必须保守返回 other，实际：\(result.kind.rawValue) / \(result.reason)")
        XCTAssertNil(result.contact)
    }

    func testNoValidHeaderWithArticleMarkersIsNotChatting() {
        let observations = [
            line("Z-口", x: 0.853, y: 0.975, width: 0.04, height: 0.018),
            line("男子失去大部分记忆，甚至叫不出孩子名字", x: 0.06, y: 0.860, width: 0.80, height: 0.024),
            line("阅读原文", x: 0.06, y: 0.060, width: 0.12, height: 0.018)
        ]
        let result = WeChatCaptureSanitizer.analyze(observations: observations, windowSize: readerWindowSize)
        XCTAssertNotEqual(result.kind, .chatting)
        XCTAssertTrue(result.kind == .article || result.kind == .other)
    }

    func testReaderWindowReaderOnlyTokensProduceArticle() {
        // 独立阅读窗口（无左侧会话列表）里「公众号/小程序」才算文章证据
        let observations = [
            line("青春上海", x: 0.06, y: 0.900, width: 0.12, height: 0.02),
            line("这条公众号文章讲的是小程序开发", x: 0.06, y: 0.860, width: 0.70, height: 0.024),
            line("公众号", x: 0.06, y: 0.500, width: 0.06, height: 0.018)
        ]
        let result = WeChatCaptureSanitizer.analyze(observations: observations, windowSize: readerWindowSize)
        XCTAssertEqual(result.kind, .article, "独立阅读窗口的公众号标志词应判定 article，实际：\(result.kind.rawValue) / \(result.reason)")
    }

    // MARK: - (d) 空 / 噪声界面

    func testEmptyObservationsReturnEmpty() {
        let result = WeChatCaptureSanitizer.analyze(observations: [], windowSize: mainWindowSize)
        XCTAssertEqual(result.kind, .empty)
        XCTAssertNil(result.contact)
    }

    func testSymbolOnlyObservationsReturnEmptyOrOther() {
        let result = WeChatCaptureSanitizer.analyze(
            observations: [
                line("…", x: 0.5, y: 0.5, width: 0.05),
                line("• •", x: 0.4, y: 0.6, width: 0.05)
            ],
            windowSize: mainWindowSize
        )
        XCTAssertNotEqual(result.kind, .chatting)
        XCTAssertNotEqual(result.kind, .article)
    }

    func testNoiseOnlyMainWindowReturnOther() {
        let result = WeChatCaptureSanitizer.analyze(
            observations: [
                line("搜索", x: 0.09, y: 0.95, width: 0.05, height: 0.015),
                line("•、>C", x: 0.30, y: 0.945, width: 0.05),
                line("0 21人", x: 0.35, y: 0.60, width: 0.09),
                line("发送", x: 0.90, y: 0.030, width: 0.045, height: 0.018)
            ],
            windowSize: mainWindowSize
        )
        XCTAssertTrue(result.kind == .other || result.kind == .empty, "噪声界面应为 other/empty，实际：\(result.kind.rawValue)")
        XCTAssertNotEqual(result.kind, .chatting)
    }

    // MARK: - (e) isSubstantiveMessage

    func testIsSubstantiveMessageAcceptsChatRequests() {
        let accepted = [
            "明天下午三点在公司楼下见",
            "记得带上合同",
            "周末一起去爬山吗",
            "帮我把文件发我一下"
        ]
        for text in accepted {
            XCTAssertTrue(WeChatCaptureSanitizer.isSubstantiveMessage(text), "应接受为有效聊天内容：\(text)")
        }
    }

    func testIsSubstantiveMessageRejectsMetadataAndNoise() {
        let rejected = [
            "20:53",
            "昨天 20:53",
            "0 21人",
            "问AI",
            "发送",
            "哈哈哈",
            "OK",
            "1",
            "2",
            "青春上海 2026年11月2日 20:53",
            "……",
            "•、",
            "一条",
            "青春上海"
        ]
        for text in rejected {
            XCTAssertFalse(WeChatCaptureSanitizer.isSubstantiveMessage(text), "应拒绝为无效内容：\(text)")
        }
    }

    // MARK: - (f) sanitizeContact

    func testSanitizeContactRejectsOCRSoupAndUITitles() {
        let rejected = [
            "•、>C",
            "消息阅读",
            "文件传输助手",
            "搜索",
            "阅读",
            "公众号",
            "公众号文章",
            "…",
            "看"
        ]
        for text in rejected {
            XCTAssertNil(WeChatCaptureSanitizer.sanitizeContact(text), "应拒绝为会话名：\(text)")
        }
    }

    func testSanitizeContactAcceptsCommonContactNames() {
        let accepted: [(String, String)] = [
            ("张三", "张三"),
            ("张三…", "张三"),
            ("老王-工作群", "老王-工作群"),
            ("项目组 (5)", "项目组 (5)"),
            ("SAP 讨论组", "SAP 讨论组"),
            ("SAP", "SAP")
        ]
        for (input, expected) in accepted {
            XCTAssertEqual(
                WeChatCaptureSanitizer.sanitizeContact(input),
                expected,
                "会话名清洗结果不符合预期：\(input)"
            )
        }
    }
}
