import Foundation
import CoreGraphics

// MARK: - 公共模型（对 WeChatBridgeService 保持稳定）

/// 微信窗口截图 OCR 的逐行观测（坐标已归一化，原点左下，0...1，相对整扇微信窗口）
public struct WeChatOCRObservation: Sendable, Equatable {
    public let text: String
    public let boundingBox: CGRect
    public let confidence: Float

    public init(text: String, boundingBox: CGRect, confidence: Float = 1.0) {
        self.text = text
        self.boundingBox = boundingBox
        self.confidence = confidence
    }

    /// 去掉首尾空白后的文本
    public var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// 微信当前界面类型：只有 chatting 才允许生成待办
public enum WeChatWindowContextKind: String, Codable, Sendable {
    case chatting
    case article
    case other
    case empty
}

/// 一次微信窗口 OCR 的判定结果
public struct WeChatCaptureResult: Sendable, Equatable {
    public let kind: WeChatWindowContextKind
    public let contact: String?
    public let messages: [String]
    public let reason: String

    public init(kind: WeChatWindowContextKind, contact: String?, messages: [String], reason: String) {
        self.kind = kind
        self.contact = contact
        self.messages = messages
        self.reason = reason
    }

    /// 是否为可放心生成待办卡片的高可信聊天捕获
    public var isUsableChat: Bool {
        guard kind == .chatting, let contact, !contact.isEmpty else { return false }
        return messages.count >= 2
    }
}

/// 可供待办卡片使用的可信会话快照
public struct WeChatChatSnapshot: Sendable, Equatable {
    public let contact: String
    public let messages: [String]
    public let capturedAt: Date

    public init(contact: String, messages: [String], capturedAt: Date) {
        self.contact = contact
        self.messages = messages
        self.capturedAt = capturedAt
    }
}

// MARK: - 微信窗口 OCR 版面分析器

/// 把「整扇微信窗口」的 OCR 结果区分为真实聊天 / 公众号阅读页 / 其他界面，
/// 并只在真实聊天时抽出会话名与可读消息，避免把文章正文、UI 噪点写成待办。
///
/// 依赖的真实版式（WeChat 4.1.x macOS，1440x1027 归一化坐标，原点左下）：
/// - 左侧图标栏 ≈ 0.00-0.07，会话列表 ≈ 0.07-0.278，聊天面板从 x≈0.278 开始；
/// - 聊天标题：聊天面板左上，midY≈0.95，短文本；
/// - 消息气泡：左收气泡从 x≈0.37 开始；右发气泡右缘≈0.93，短消息 x≈0.88；
/// - 底部输入区：y<0.17，「发送」按钮在 x≈0.94 / midY≈0.035（聊天独有证据）；
/// - 公众号「消息阅读」是独立窗口：没有左侧会话列表，也没有「发送」按钮。
///
/// 保守原则：宁可不生成卡片，也绝不把文章 / UI 噪声当成聊天。
public enum WeChatCaptureSanitizer {

    // MARK: - 版面阈值（归一化坐标；集中在此处便于后续按真机截图微调）

    /// 左侧会话列表文字允许的最右缘（会话列表最大约到 x=0.278）
    static let sidebarMaxX: CGFloat = 0.28
    /// 聊天面板文字允许的最左位置（容忍 OCR 框轻微左溢）
    static let paneMinX: CGFloat = 0.27
    /// 判定「存在左侧会话列表」所需的最少左侧文本行数（独立阅读窗口通常没有）
    static let sidebarMinLineCount: Int = 4
    /// 顶部标题带默认下沿（标题 midY≈0.95，消息区最高约 0.90）
    static let headerDefaultMinY: CGFloat = 0.88
    /// 顶部标题带在窗口较小时至少保留的点数
    static let headerBandMinPoints: CGFloat = 110
    /// 顶部带最上沿：其上是窗口标题栏 / 红绿灯条，不是聊天标题（聊天标题 midY≈0.95）
    static let headerChromeMaxMidY: CGFloat = 0.965
    /// 会话名候选允许的水平范围：聊天标题在聊天面板左/中部；右侧是窗口控件/图标
    static let headerCandidateMinX: CGFloat = 0.28
    static let headerCandidateMaxX: CGFloat = 0.72
    /// 聊天面板底部输入区高度（点），其上方才是消息区（消息区下沿约 0.17）
    static let inputAreaHeightPoints: CGFloat = 175
    static let inputAreaTopRateFloor: CGFloat = 0.14
    static let inputAreaTopRateCap: CGFloat = 0.30
    /// 底部输入区 UI（发送按钮等）允许的最高位置（点）
    static let inputMarkerHeightPoints: CGFloat = 120
    static let inputMarkerMaxYCap: CGFloat = 0.16
    /// 同一气泡内换行间隙阈值 = 行高中位数 * 该比例
    static let intraBubbleGapRatio: CGFloat = 0.5
    static let minIntraBubbleGap: CGFloat = 0.004
    static let maxIntraBubbleGap: CGFloat = 0.014
    /// 同一气泡内文本左/右缘对齐容差
    static let alignmentTolerance: CGFloat = 0.015
    /// 右发气泡：右缘至少贴近窗口右侧的位置
    static let outgoingRightAnchor: CGFloat = 0.80
    /// 右发气泡：左缘至少到这里也认为是右发（参考值 0.88）
    static let outgoingLeftAnchor: CGFloat = 0.55
    /// 左收气泡：左缘在聊天面板左侧一带（参考值 0.37）
    static let incomingLeftAnchor: CGFloat = 0.46
    /// 单行宽度超过该值的文字更可能是文章正文而不是聊天气泡
    static let maxBubbleLineWidth: CGFloat = 0.55
    /// 居中时间分隔符的横向中心范围（聊天面板中心≈0.64）
    static let centeredTimestampMinMidX: CGFloat = 0.42
    static let centeredTimestampMaxMidX: CGFloat = 0.90
    /// 顶部文章式长标题：有效字符数阈值
    static let articleTitleMinLength: Int = 22
    /// 消息条数上限
    static let maxMessages: Int = 6
    /// 噪音短语只对短行生效（避免误杀包含「输入/发送/搜索」的正常句子）
    static let shortNoiseMaxLength: Int = 12

    // MARK: - 内部数据结构

    /// 根据真实窗口高度换算出的版面带
    struct Layout {
        let windowHeight: CGFloat
        let paneMinX: CGFloat
        let headerMinY: CGFloat
        let inputAreaTopY: CGFloat
        let inputMarkerMaxY: CGFloat

        init(windowSize: CGSize) {
            let height = windowSize.height > 200 ? windowSize.height : 1027
            self.windowHeight = height
            self.paneMinX = WeChatCaptureSanitizer.paneMinX
            let headerPoints = max(
                WeChatCaptureSanitizer.headerBandMinPoints,
                height * (1 - WeChatCaptureSanitizer.headerDefaultMinY)
            )
            self.headerMinY = 1 - headerPoints / height
            let rawInputTop = WeChatCaptureSanitizer.inputAreaHeightPoints / height
            self.inputAreaTopY = min(
                WeChatCaptureSanitizer.inputAreaTopRateCap,
                max(WeChatCaptureSanitizer.inputAreaTopRateFloor, rawInputTop)
            )
            self.inputMarkerMaxY = min(
                WeChatCaptureSanitizer.inputMarkerMaxYCap,
                WeChatCaptureSanitizer.inputMarkerHeightPoints / height
            )
        }
    }

    enum BubbleSide {
        case incoming
        case outgoing
        case centered
    }

    struct Bubble {
        let text: String
        let side: BubbleSide
        let box: CGRect
    }

    // MARK: - 关键词

    /// 界面标签 / 文章阅读器标题，绝不能当作会话名
    static let contactBlacklist: Set<String> = [
        "微信", "wechat", "通讯录", "收藏", "聊天", "朋友圈", "看一看", "搜一搜", "小程序",
        "设置", "文件传输助手", "搜索", "公众号", "公众号文章", "服务号", "订阅号", "视频号",
        "直播", "会议", "笔记", "更多", "返回", "关闭", "消息", "新消息", "消息阅读", "阅读",
        "聊天信息", "查找聊天记录", "聊天记录", "群公告", "公告", "联系人", "新的朋友", "群聊",
        "发起群聊", "添加朋友", "扫一扫", "收付款", "最近", "标签", "微信团队", "微信支付",
        "服务通知", "订阅号消息", "折叠的群聊", "腾讯新闻", "微信运动", "手机通讯录", "赞",
        "在看", "分享", "转发", "收藏夹", "表情", "文件", "截图", "语音通话", "视频通话"
    ]

    /// 硬文章信号：出现在任何界面都基本只可能是公众号阅读页 UI
    static let hardArticleTokens: [String] = [
        "阅读原文", "责任编辑", "写留言", "点击上方", "长按识别", "原标题",
        "来源：", "来源:", "朋友在看", "分享给朋友", "点个在看", "点赞在看",
        "预览时标签不可点", "免责声明", "消息阅读"
    ]

    /// 阅读器窗口专属信号：这些词在真实聊天内容里非常常见（分享的小程序卡片就含「小程序」，
    /// 分享的公众号文章含「公众号」，聊天正文可能含「广告/在看/分享」），
    /// 因此只在「没有左侧会话列表」的独立阅读窗口里扫描，主聊天窗口绝不扫描。
    static let readerOnlyArticleTokens: [String] = [
        "公众号", "公众号文章", "视频号", "搜一搜", "小程序", "广告", "在看", "分享"
    ]

    /// 与语序无关的 UI / 系统提示短语（只对短行生效；刻意不放「文件/语音/设置」这类正常聊天词）
    static let noiseSubstrings: [String] = [
        "搜索", "发送", "输入", "聊天记录", "表情", "更多", "返回", "收起", "展开",
        "已读", "未读", "换行", "加载中", "问ai", "问AI"
    ]

    /// 明显只可能是系统提示的长短语（任何时候都过滤）
    static let systemNoticeSubstrings: [String] = [
        "以下是新消息", "对方正在输入", "撤回了一条消息", "你已添加了", "你已添加",
        "查看更多消息", "条新消息", "按enter发送", "按 enter 发送", "按Enter", "按 Enter",
        "加载中...", "正在加载"
    ]

    /// 完全等于这些文本的行一定是 UI，不是消息
    static let exactNoiseTexts: Set<String> = [
        "发送", "发送(s)", "输入", "搜索", "聊天记录", "表情", "文件", "截图", "语音",
        "视频通话", "语音通话", "更多", "返回", "关闭", "收起", "展开", "已读", "未读",
        "加载中", "删除", "复制", "引用", "翻译", "分享", "转发", "收藏", "赞", "在看",
        "留言", "评论", "关注", "公众号", "视频号", "搜一搜", "小程序", "设置", "完成",
        "取消", "确定", "添加", "查看全部", "查看详情", "更多信息", "问ai", "问AI",
        "消息", "阅读", "消息阅读", "聊天信息", "群公告", "公告", "文件传输助手"
    ]

    /// 窗口控件 / 装饰字符（红绿灯、最小化/关闭等 OCR 残留）
    static let windowControlGlyphs: Set<String> = [
        "×", "✕", "—", "−", "-", "+", "□", "▢", "◻", "●", "○", "◉", "❌", "⭕"
    ]

    /// 硬署名行：任何界面出现都可判定为阅读页（聊天里几乎不会以「来源：」开头）
    static let hardBylinePatterns: [String] = [
        "^(来源|责任编辑)\\s*[:：]"
    ]

    /// 阅读器窗口专属署名行（工作聊天里「学术委员会」「共青团」等词很常见，不能硬判）
    static let readerOnlyBylinePatterns: [String] = [
        "^(作者|编辑|审核|监制|原标题|发布|发表于|原创|公众号)\\s*[:：]"
    ]

    /// 阅读器窗口专属官方账号词（同样只在独立阅读窗口扫描）
    static let readerOnlyBylineTokens: [String] = [
        "编辑：", "编辑:", "作者：", "作者:", "审核：", "审核:", "监制：", "监制:",
        "委员会", "共青团"
    ]

    /// 完整发布时间：2026年11月2日 20:53（年/月/日 + 时:分）
    static let fullDateTimePattern = "\\d{4}\\s*年\\s*\\d{1,2}\\s*月\\s*\\d{1,2}\\s*日\\s*\\d{1,2}\\s*[:：]\\s*\\d{2}"
    /// 以完整发布时间结尾（用于识别「公众号名 + 发布时间」署名行）
    static let fullDateTimeEndingPattern = "\\d{4}\\s*年\\s*\\d{1,2}\\s*月\\s*\\d{1,2}\\s*日\\s*\\d{1,2}\\s*[:：]\\s*\\d{2}\\s*$"

    /// 纯时间戳 / 日期分隔符（聊天时间分隔、文章发布时间共同子集）
    static let timestampPatterns: [String] = [
        "^\\d{1,2}[:：]\\d{2}$",
        "^\\d{1,2}[:：]\\d{2}[:：]\\d{2}$",
        "^(上午|下午|晚上|凌晨|中午|早上|傍晚)\\s*\\d{1,2}[:：]\\d{2}$",
        "^(昨天|前天|今天|昨天|星期[一二三四五六日天]|周[一二三四五六日天])\\s*\\d{1,2}[:：]\\d{2}$",
        "^(昨天|前天|今天|星期[一二三四五六日天]|周[一二三四五六日天])$",
        "^\\d{1,2}\\s*月\\s*\\d{1,2}\\s*日(\\s+\\d{1,2}[:：]\\d{2})?$",
        "^\\d{4}\\s*年\\s*\\d{1,2}\\s*月\\s*\\d{1,2}\\s*日(\\s+\\d{1,2}[:：]\\d{2})?$",
        "^\\d{4}[-/]\\d{1,2}[-/]\\d{1,2}(\\s+\\d{1,2}:\\d{2}(:\\d{2})?)?$"
    ]

    /// 文章阅读页数字元数据（阅读数 / 点赞数 / 在看数 / 人数）——只做逐行噪声过滤
    static let articleCountPatterns: [String] = [
        "^\\d+\\s*\\d*\\s*人$",
        "^阅读\\s*[\\d.]+\\s*[万wW]?\\s*\\+?$",
        "^[\\d.]+\\s*[万wW]\\s*\\+?$",
        "^[\\d.]+\\s*\\+$",
        "^赞\\s*\\d*$",
        "^在看\\s*\\d*$",
        "^分享\\s*\\d*$",
        "^转发\\s*\\d*$",
        "^留言\\s*\\d*$",
        "^评论\\s*\\d*$",
        "^\\d+$",
        "^\\d+\\s*/\\s*\\d+$",
        "^\\d+\\s*[条个次]$"
    ]

    // MARK: - 公共入口

    /// 分析一次微信窗口 OCR 结果。
    /// - Parameters:
    ///   - observations: 整窗 OCR 逐行结果（含归一化 bbox）
    ///   - windowSize: 被截图微信窗口的尺寸（点），用于把像素级阈值换算成归一化比例
    public static func analyze(observations: [WeChatOCRObservation], windowSize: CGSize) -> WeChatCaptureResult {
        let layout = Layout(windowSize: windowSize)
        let lines = normalize(observations)
        guard !lines.isEmpty else {
            return WeChatCaptureResult(kind: .empty, contact: nil, messages: [], reason: "empty:未识别到任何文字")
        }
        guard lines.contains(where: { meaningfulCharacterCount($0.text) > 0 }) else {
            return WeChatCaptureResult(kind: .empty, contact: nil, messages: [], reason: "empty:只识别到无意义符号")
        }

        // 1) 是否有左侧会话列表：主窗口有，公众号「消息阅读」独立窗口没有。
        //    这决定文章标志词的扫描范围：主窗口只看聊天面板，独立阅读窗口看整个窗口。
        let hasSidebar = hasChatListSidebar(lines)
        let paneLines = lines.filter { $0.boundingBox.minX >= layout.paneMinX }
        let articleScanLines = hasSidebar ? paneLines : lines

        // 2) 强文章证据（阅读页 UI 标志 / 完整发布时间行 / 署名行 / 官方账号信息行）→ article
        if let reason = strongArticleEvidence(
            in: articleScanLines,
            scanReaderOnlyTokens: !hasSidebar,
            layout: layout
        ) {
            return WeChatCaptureResult(kind: .article, contact: nil, messages: [], reason: reason)
        }

        // 3) 顶部标题带：会话名候选 + 文章式长标题
        // 主窗口只看聊天面板；独立阅读窗口看全窗，但排除明显属于会话列表左列的短行
        let titleScanLines = hasSidebar
            ? paneLines
            : lines.filter { $0.boundingBox.maxX > sidebarMaxX }
        let topBandLines = titleScanLines.filter {
            $0.boundingBox.midY >= layout.headerMinY
                && $0.boundingBox.midY <= headerChromeMaxMidY
                && meaningfulCharacterCount($0.text) > 0
        }
        let headerContact = headerContactCandidate(from: topBandLines)
        if topBandLines.contains(where: { isArticleTitleLike($0.text) }) {
            return WeChatCaptureResult(kind: .article, contact: nil, messages: [], reason: "article:顶部存在文章式长标题")
        }

        guard let contact = headerContact else {
            return WeChatCaptureResult(kind: .other, contact: nil, messages: [], reason: "other:顶部没有可信的会话名")
        }

        // 4) 聊天证据：
        //    (a) 底部输入区（发送/输入/聊天记录/表情）——聊天面板独有；
        //    (b) 同屏既有左收气泡又有右发气泡；
        //    (c) 消息区出现居中的时间分隔符（文章阅读页没有）。
        let bottomBandLines = paneLines.filter { $0.boundingBox.maxY <= layout.inputMarkerMaxY }
        let hasInputEvidence = bottomBandLines.contains { isChatInputMarker($0.text) }

        let messageZoneLines = paneLines.filter {
            $0.boundingBox.midY > layout.inputAreaTopY && $0.boundingBox.midY < layout.headerMinY
        }
        let hasCenteredTimestamp = messageZoneLines.contains { line in
            isTimestampLine(line.text) && isCenteredInPane(line.boundingBox)
        }

        let messageLines = messageZoneLines.filter { line in
            meaningfulCharacterCount(line.text) > 0
                && !isTimestampLine(line.text)
                && !isArticleCountLine(line.text)
                && !isNoiseLine(line.text)
        }
        let bubbles = groupBubbles(from: messageLines)
        let hasBilateralBubbles = bubbles.contains { $0.side == .incoming }
            && bubbles.contains { $0.side == .outgoing }

        let hasChatEvidence = hasInputEvidence || hasBilateralBubbles || hasCenteredTimestamp
        guard hasChatEvidence else {
            return WeChatCaptureResult(
                kind: .other,
                contact: contact,
                messages: [],
                reason: "other:缺少聊天输入区/双向气泡/居中时间分隔符证据"
            )
        }

        let substantiveMessages = dedupe(bubbles.map(\.text).filter { isSubstantiveMessage($0) })
        guard substantiveMessages.count >= 2 else {
            return WeChatCaptureResult(kind: .other, contact: contact, messages: [], reason: "other:有效聊天消息不足 2 条")
        }

        return WeChatCaptureResult(
            kind: .chatting,
            contact: contact,
            messages: Array(substantiveMessages.prefix(maxMessages)),
            reason: "chat:\(substantiveMessages.count) 条有效消息(输入区:\(hasInputEvidence) 双向:\(hasBilateralBubbles) 时间分隔:\(hasCenteredTimestamp))"
        )
    }

    /// 启动时对历史持久化的捕获做纯文本可信度校验（没有截图坐标可用）。
    /// 返回清洗后的会话名与消息；不可信时返回 nil（调用方应清空旧数据，避免脏卡片复活）。
    public static func validatePersistedCapture(contact: String?, messages: [String]) -> (contact: String, messages: [String])? {
        guard let contact = sanitizeContact(contact) else { return nil }

        let cleaned = messages
            .map { cleanMessageLine($0) }
            .filter { !$0.isEmpty }
        guard cleaned.count >= 2 else { return nil }

        // 文章痕迹：硬 UI 标志词、来源/责任编辑署名行、完整发布时间、公众号账号简介行、长正文
        let joined = cleaned.joined(separator: "\n")
        if hardArticleTokens.contains(where: { joined.contains($0) }) { return nil }
        if cleaned.contains(where: { isHardBylineLine($0) }) { return nil }
        if cleaned.contains(where: { isAccountDescriptionLine($0) }) { return nil }
        if cleaned.contains(where: { containsFullDateTime($0) }) { return nil }
        if cleaned.filter({ isArticleBodySentence($0) }).count >= 3 { return nil }

        let substantive = dedupe(cleaned.filter { isSubstantiveMessage($0) })
        guard substantive.count >= 2 else { return nil }
        return (contact, Array(substantive.prefix(maxMessages)))
    }

    /// 一条文本是否值得作为「会话沟通要点 / 待办」展示
    public static func isSubstantiveMessage(_ text: String) -> Bool {
        let cleaned = cleanMessageLine(text)
        guard !cleaned.isEmpty else { return false }
        if isTimestampLine(cleaned) || isNoiseLine(cleaned) || isArticleCountLine(cleaned) { return false }
        // 公众号发布时间行（如「青春上海 2026年11月2日 20:53」）不是聊天要点
        if containsFullDateTime(cleaned) { return false }

        let meaningful = meaningfulCharacterCount(cleaned)
        guard meaningful >= 6 else { return false }

        let cjk = cjkCharacterCount(cleaned)
        let letters = letterCharacterCount(cleaned)
        // 纯数字 / 纯符号不是沟通内容
        guard letters >= 1 else { return false }
        // 短英文（如 "OK"/"lol"）不构成待办要点
        if cjk == 0 && meaningful < 12 { return false }
        // 刷屏重复字（哈哈哈哈、。。。。）不算有效信息
        if Set(cleaned).count <= 2 { return false }
        return true
    }

    /// 会话名清洗：拒绝 OCR 噪声（如「•、>C」）、文章标题、UI 标签与阅读器窗口标题
    public static func sanitizeContact(_ raw: String?) -> String? {
        guard let raw else { return nil }
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        text = stripLeadingDecorations(text)
        text = stripTrailingContactDecorations(text)
        text = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        // 微信会话名通常 2-20 字
        let characters = Array(text)
        guard characters.count >= 2, characters.count <= 20 else { return nil }

        let compact = compacted(text).lowercased()
        if contactBlacklist.contains(compact) { return nil }
        if isTimestampLine(text) || isArticleCountLine(text) { return nil }
        if isArticleTitleLike(text) { return nil }
        if isAccountDescriptionLine(text) { return nil }

        // 只允许可读字符：中英文 / 数字 / 空格 / 常见连接符；OCR 符号汤（如「•、>C」）会被拒绝
        let allowed = CharacterSet.letters
            .union(.decimalDigits)
            .union(.whitespaces)
            .union(CharacterSet(charactersIn: "()（）·-_&.'"))
        guard text.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }

        let meaningful = meaningfulCharacterCount(text)
        guard meaningful >= 2, meaningful <= 18 else { return nil }
        guard letterCharacterCount(text) >= 1 else { return nil }
        return text
    }

    // MARK: - 版面判定辅助（internal，@testable 可见，便于后续调阈值）

    /// 界面外壳是不是「主微信窗口」：左侧会话列表是否存在若干行文字。
    /// 公众号「消息阅读」独立阅读窗口没有任何左侧会话列表。
    static func hasChatListSidebar(_ lines: [WeChatOCRObservation]) -> Bool {
        let sidebarLineCount = lines.filter { line in
            let box = line.boundingBox
            return box.minX >= 0.03
                && box.maxX <= sidebarMaxX
                && meaningfulCharacterCount(line.text) > 0
        }.count
        return sidebarLineCount >= sidebarMinLineCount
    }

    /// 强文章证据。
    /// - 硬信号在「主聊天窗口」也扫描（阅读原文/写留言/来源：/发布时间行等，聊天里几乎不会出现）；
    /// - 阅读器专属信号（公众号/小程序/广告/委员会…）只在没有左侧会话列表的独立阅读窗口扫描，
    ///   避免「分享的小程序卡片」「公众号文章转发」「学术委员会」这类真实聊天内容被误判成文章。
    static func strongArticleEvidence(
        in lines: [WeChatOCRObservation],
        scanReaderOnlyTokens: Bool,
        layout: Layout
    ) -> String? {
        for line in lines {
            if let token = hardArticleTokens.first(where: { line.text.contains($0) }) {
                return "article:文章标志词(\(token))"
            }
            if isHardBylineLine(line.text) {
                return "article:来源/责任编辑署名行"
            }
            if scanReaderOnlyTokens {
                if let token = readerOnlyArticleTokens.first(where: { line.text.contains($0) }) {
                    return "article:阅读页标志词(\(token))"
                }
                if isReaderOnlyBylineLine(line.text) {
                    return "article:阅读页署名行"
                }
            }
        }
        for line in lines {
            guard let remainder = dateTimePrefixRemainder(of: line.text) else { continue }
            // 居中且无前缀的完整日期时间是聊天里的旧消息日期分隔符，不据此判文章
            if remainder.isEmpty && isCenteredInPane(line.boundingBox) { continue }
            return "article:发布时间行"
        }
        if scanReaderOnlyTokens, lines.contains(where: { isAccountDescriptionLine($0.text) }) {
            return "article:账号简介行"
        }
        return nil
    }

    /// 会话名候选：聊天标题行里字号最大的可信短文本。
    /// 必须排除窗口标题栏（红绿灯条，midY≈0.98）与右侧窗口控件区（minX>0.72），
    /// 否则会把「Z-口」这类标题栏噪声当成会话名。
    static func headerContactCandidate(from topBandLines: [WeChatOCRObservation]) -> String? {
        topBandLines
            .filter { line in
                let box = line.boundingBox
                guard box.midY <= headerChromeMaxMidY else { return false }
                guard box.minX >= headerCandidateMinX, box.minX <= headerCandidateMaxX else { return false }
                guard !isWindowChromeGlyphLine(line.text) else { return false }
                return !isTimestampLine(line.text)
                    && !isNoiseLine(line.text)
                    && !isArticleCountLine(line.text)
                    && !isAnyBylineLine(line.text)
                    && !isArticleTitleLike(line.text)
            }
            .compactMap { line -> (String, CGRect)? in
                guard let contact = sanitizeContact(line.text) else { return nil }
                return (contact, line.boundingBox)
            }
            .sorted { lhs, rhs in
                if abs(lhs.1.height - rhs.1.height) > 0.002 { return lhs.1.height > rhs.1.height }
                return lhs.1.midY > rhs.1.midY
            }
            .first?.0
    }

    /// 顶部标题带里的长句 / 带句读长句 = 文章标题（微信会话名不会这么长）
    static func isArticleTitleLike(_ text: String) -> Bool {
        let cleaned = cleanMessageLine(text)
        guard !cleaned.isEmpty else { return false }
        let meaningful = meaningfulCharacterCount(cleaned)
        if meaningful >= articleTitleMinLength { return true }
        let hasSentencePunctuation = cleaned.rangeOfCharacter(
            from: CharacterSet(charactersIn: "，。！？；：、“”‘’《》")
        ) != nil
        return meaningful >= 10 && hasSentencePunctuation
    }

    // MARK: - 消息抽取与气泡重组

    static func groupBubbles(from lines: [WeChatOCRObservation]) -> [Bubble] {
        let sorted = lines.sorted { lhs, rhs in
            if abs(lhs.boundingBox.midY - rhs.boundingBox.midY) < 0.0005 {
                return lhs.boundingBox.minX < rhs.boundingBox.minX
            }
            return lhs.boundingBox.midY > rhs.boundingBox.midY
        }
        guard !sorted.isEmpty else { return [] }

        let heights = sorted.map { $0.boundingBox.height }.sorted()
        let medianHeight = heights[heights.count / 2]
        let gapThreshold = min(
            maxIntraBubbleGap,
            max(minIntraBubbleGap, medianHeight * intraBubbleGapRatio)
        )

        var bubbles: [Bubble] = []
        var currentLines: [WeChatOCRObservation] = []
        var currentSide: BubbleSide = .centered

        func flush() {
            guard !currentLines.isEmpty else { return }
            let union = currentLines.dropFirst().reduce(currentLines[0].boundingBox) {
                $0.union($1.boundingBox)
            }
            let text = joinWrappedLines(currentLines.map { cleanMessageLine($0.text) })
            if !text.isEmpty {
                bubbles.append(Bubble(text: text, side: currentSide, box: union))
            }
            currentLines = []
        }

        for line in sorted {
            let side = bubbleSide(for: line.boundingBox)
            if let previous = currentLines.last, currentSide == side {
                let gap = previous.boundingBox.minY - line.boundingBox.maxY
                let minXAligned = abs(previous.boundingBox.minX - line.boundingBox.minX) <= alignmentTolerance
                let maxXAligned = abs(previous.boundingBox.maxX - line.boundingBox.maxX) <= alignmentTolerance
                if gap >= -0.012 && gap <= gapThreshold && (minXAligned || maxXAligned) {
                    currentLines.append(line)
                    continue
                }
            }
            flush()
            currentLines = [line]
            currentSide = side
        }
        flush()
        return bubbles
    }

    /// 气泡归属：右缘贴近窗口右侧 → 右发；左缘在聊天面板左带 → 左收；
    /// 超过气泡最大宽度的单行更可能是文章正文，归为 centered（不计入双向证据）。
    static func bubbleSide(for box: CGRect) -> BubbleSide {
        if box.width >= maxBubbleLineWidth { return .centered }
        if box.maxX >= outgoingRightAnchor { return .outgoing }
        if box.minX <= incomingLeftAnchor { return .incoming }
        if box.minX >= outgoingLeftAnchor { return .outgoing }
        return .centered
    }

    static func joinWrappedLines(_ parts: [String]) -> String {
        var result = ""
        for part in parts {
            let piece = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !piece.isEmpty else { continue }
            if result.isEmpty {
                result = piece
                continue
            }
            let lastIsASCII = result.last.map { $0.unicodeScalars.allSatisfy { $0.isASCII } } ?? false
            let firstIsASCII = piece.first.map { $0.unicodeScalars.allSatisfy { $0.isASCII } } ?? false
            if lastIsASCII && firstIsASCII {
                result += " "
            }
            result += piece
        }
        return result
    }

    static func cleanMessageLine(_ text: String) -> String {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned = stripLeadingDecorations(cleaned)
        // 去掉 OCR 常把右侧图标识别成的孤立方块 / 圈码 / 单字母噪点（如「…⑧ Q」）
        cleaned = cleaned.replacingOccurrences(
            of: "\\s+[Qq⑧⑨⑥⑦⑤④③②①⓪]$", with: "", options: .regularExpression
        )
        cleaned = cleaned.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func stripLeadingDecorations(_ text: String) -> String {
        let decorations: Set<Character> = [
            "•", "·", "、", ">", "›", "»", "‹", "«", "◎", "❖", "◆", "◇", "■", "□",
            "▶", "►", "○", "●", "※", "\u{00a0}"
        ]
        var result = text
        while let first = result.first, decorations.contains(first) {
            result.removeFirst()
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func stripTrailingContactDecorations(_ text: String) -> String {
        var result = text
        let trailing: Set<Character> = ["…", "·", "•", "、", ">", "‹", "›", ".", "-", "—", "\u{00a0}"]
        while let last = result.last, trailing.contains(last) {
            result.removeLast()
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func dedupe(_ messages: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for message in messages {
            let key = message.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            result.append(message)
        }
        return result
    }

    // MARK: - 逐行判定

    static func isTimestampLine(_ text: String) -> Bool {
        timestampPatterns.contains { text.range(of: $0, options: .regularExpression) != nil }
    }

    static func isArticleCountLine(_ text: String) -> Bool {
        articleCountPatterns.contains { text.range(of: $0, options: .regularExpression) != nil }
    }

    static func isNoiseLine(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        let compact = compacted(trimmed)
        if exactNoiseTexts.contains(trimmed) || exactNoiseTexts.contains(compact) { return true }

        let loweredCompact = compact.lowercased()
        if systemNoticeSubstrings.contains(where: { loweredCompact.contains($0.lowercased()) }) {
            return true
        }

        let meaningful = meaningfulCharacterCount(trimmed)
        if meaningful == 0 { return true }
        // 通用 UI 词只在短行上过滤，避免误杀包含「输入/发送/搜索」的正常句子
        if meaningful <= shortNoiseMaxLength,
           noiseSubstrings.contains(where: { loweredCompact.contains($0.lowercased()) }) {
            return true
        }
        return false
    }

    static func isChatInputMarker(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if trimmed.contains("发送") { return true }
        if trimmed.contains("聊天记录") { return true }
        if trimmed.contains("表情") { return true }
        if trimmed.contains("输入") && trimmed.count <= 12 { return true }
        return false
    }

    static func isHardBylineLine(_ text: String) -> Bool {
        hardBylinePatterns.contains { text.range(of: $0, options: .regularExpression) != nil }
    }

    static func isReaderOnlyBylineLine(_ text: String) -> Bool {
        if readerOnlyBylinePatterns.contains(where: { text.range(of: $0, options: .regularExpression) != nil }) {
            return true
        }
        return readerOnlyBylineTokens.contains(where: { text.contains($0) })
    }

    static func isAnyBylineLine(_ text: String) -> Bool {
        isHardBylineLine(text) || isReaderOnlyBylineLine(text)
    }

    /// 窗口红绿灯 / 最小化-关闭按钮等纯装饰字符行
    static func isWindowChromeGlyphLine(_ text: String) -> Bool {
        let compact = compacted(text)
        guard !compact.isEmpty else { return true }
        let hasReadable = compact.unicodeScalars.contains {
            CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0)
        }
        if !hasReadable { return true }
        return windowControlGlyphs.contains(compact)
    }

    /// 公众号账号简介行（例如「中国共产主义青年团上海市委员会 女」）
    static func isAccountDescriptionLine(_ text: String) -> Bool {
        guard meaningfulCharacterCount(text) >= 8 else { return false }
        return text.range(of: "\\s[男女]$", options: .regularExpression) != nil
    }

    /// 长陈述句（文章正文特征）：>=26 个有效字符、带句读且不是口语问句
    static func isArticleBodySentence(_ text: String) -> Bool {
        guard meaningfulCharacterCount(text) >= 26 else { return false }
        guard text.rangeOfCharacter(from: CharacterSet(charactersIn: "，。；！")) != nil else { return false }
        if text.contains("？") || text.contains("?") { return false }
        return true
    }

    static func containsFullDateTime(_ text: String) -> Bool {
        text.range(of: fullDateTimePattern, options: .regularExpression) != nil
    }

    /// 若整行以完整发布时间结尾，返回发布时间前缀（公众号署名等），否则 nil
    static func dateTimePrefixRemainder(of text: String) -> String? {
        guard let range = text.range(of: fullDateTimeEndingPattern, options: .regularExpression) else {
            return nil
        }
        return String(text[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func isCenteredInPane(_ box: CGRect) -> Bool {
        let midX = box.midX
        return midX >= centeredTimestampMinMidX && midX <= centeredTimestampMaxMidX
    }

    // MARK: - 字符统计

    static func meaningfulCharacterCount(_ text: String) -> Int {
        text.unicodeScalars.reduce(into: 0) { count, scalar in
            if CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar) {
                count += 1
            }
        }
    }

    static func letterCharacterCount(_ text: String) -> Int {
        text.unicodeScalars.reduce(into: 0) { count, scalar in
            if CharacterSet.letters.contains(scalar) { count += 1 }
        }
    }

    static func cjkCharacterCount(_ text: String) -> Int {
        text.unicodeScalars.reduce(into: 0) { count, scalar in
            switch scalar.value {
            case 0x4E00...0x9FFF, 0x3400...0x4DBF, 0xF900...0xFAFF:
                count += 1
            default:
                break
            }
        }
    }

    static func compacted(_ text: String) -> String {
        text.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
    }

    static func normalize(_ observations: [WeChatOCRObservation]) -> [WeChatOCRObservation] {
        observations.compactMap { observation in
            let text = observation.trimmedText
            guard !text.isEmpty else { return nil }
            return WeChatOCRObservation(
                text: text,
                boundingBox: observation.boundingBox.standardized,
                confidence: observation.confidence
            )
        }
    }
}
