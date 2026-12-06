import Foundation
import Combine
import SwiftUI
#if os(macOS)
import AppKit
import WebKit
#endif

/// Google Gmail 独立网页授权与直连中枢服务（绝不依赖 Apple Mail 客户端，无需手动填写应用密码）
/// 直接弹出 Google 官方登录网页完成账号登录，共享持久化 WKWebsiteDataStore 会话，
/// 并支持「每半天（12 小时）」自动周期扫描与后台静默同步。
@MainActor
public final class GmailBridgeService: ObservableObject {
    public static let shared = GmailBridgeService()

    // MARK: - Published 状态

    @Published public private(set) var recentGmailItems: [GmailMessageItem] = []
    @Published public private(set) var lastSyncDate: Date? = nil
    @Published public private(set) var isScanning: Bool = false
    @Published public private(set) var isConnected: Bool = false
    @Published public private(set) var lastScanError: String? = nil
    @Published public private(set) var isWebLoginWindowPresented: Bool = false
    @Published public fileprivate(set) var currentWebURLString: String = "https://accounts.google.com"

    // 当前已登录或绑定的 Gmail 账号
    @Published public var gmailAddress: String {
        didSet { saveSettings() }
    }
    @Published public var syncIntervalHours: Int {
        didSet { saveSettings() }
    }

    private static let userDefaultsEmailKey = "todayfocus.gmail.email_address"
    private static let userDefaultsConnectedKey = "todayfocus.gmail.is_web_connected"
    private static let userDefaultsIntervalKey = "todayfocus.gmail.sync_interval_hours"
    private static let userDefaultsCachedKey = "todayfocus.gmail.cached_messages_json"
    private static let userDefaultsLastSyncKey = "todayfocus.gmail.last_sync_timestamp"

    /// 标准 macOS Safari UA，确保 Google 官方登录页完美放行（支持 Passkey、两步验证等）
    public static let safariUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
    public static let googleLoginURL = URL(string: "https://accounts.google.com/ServiceLogin?service=mail&continue=https://mail.google.com/mail/u/0/")!
    public static let gmailInboxURL = URL(string: "https://mail.google.com/mail/u/0/")!

    private var halfDayTimer: Timer?
    private var dayChangeObserver: NSObjectProtocol?
    private var appActiveObserver: NSObjectProtocol?

    #if os(macOS)
    private var loginWindow: NSWindow?
    fileprivate weak var activeWebView: WKWebView?
    private var backgroundWebView: WKWebView?
    #endif

    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        let storedEmail = userDefaults.string(forKey: Self.userDefaultsEmailKey)
        self.gmailAddress = (storedEmail?.isEmpty == false) ? storedEmail! : ""

        let storedInterval = userDefaults.integer(forKey: Self.userDefaultsIntervalKey)
        self.syncIntervalHours = (storedInterval > 0) ? storedInterval : 12 // 默认每半天（12 小时）

        self.lastSyncDate = userDefaults.object(forKey: Self.userDefaultsLastSyncKey) as? Date
        self.isConnected = userDefaults.bool(forKey: Self.userDefaultsConnectedKey)

        // 加载历史缓存
        if let data = userDefaults.data(forKey: Self.userDefaultsCachedKey),
           let cached = try? JSONDecoder().decode([GmailMessageItem].self, from: data),
           !cached.isEmpty {
            self.recentGmailItems = cached
        } else {
            self.recentGmailItems = Self.defaultBaselineGmailItems()
        }

        if userDefaults === UserDefaults.standard {
            setupLifecycleAndTimers()

            // 启动时自动检查持久化的 Google Web 会话 Cookie
            Task {
                await refreshConnectionStateFromCookies()
            }
        }
    }

    private func saveSettings() {
        userDefaults.set(gmailAddress, forKey: Self.userDefaultsEmailKey)
        userDefaults.set(syncIntervalHours, forKey: Self.userDefaultsIntervalKey)
        userDefaults.set(isConnected, forKey: Self.userDefaultsConnectedKey)
    }

    // MARK: - 弹出 Google 官方登录网页窗口

    /// 直接弹出独立网页窗口登录 Google 账号
    public func presentWebLoginWindow() {
        #if os(macOS)
        if let existing = loginWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            isWebLoginWindowPresented = true
            return
        }

        let contentView = GmailWebLoginModalView(service: self)
        let hostingController = NSHostingController(rootView: contentView)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 920, height: 680),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "连接 Google Gmail — 登录谷歌账号"
        window.center()
        window.contentViewController = hostingController
        window.isReleasedWhenClosed = false

        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isWebLoginWindowPresented = false
                self.loginWindow = nil
                // 关闭窗口时自动触发一次最新扫描
                _ = await self.fetchRecentGmailItems(force: true)
            }
        }

        self.loginWindow = window
        self.isWebLoginWindowPresented = true
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        #endif
    }

    /// 关闭网页登录窗口并立即同步
    public func closeWebLoginWindowAndSync() {
        #if os(macOS)
        loginWindow?.close()
        loginWindow = nil
        isWebLoginWindowPresented = false
        Task {
            _ = await fetchRecentGmailItems(force: true)
        }
        #endif
    }

    /// 退出并清理已登录的 Google 网页会话
    public func disconnectGoogleAccount() async {
        #if os(macOS)
        let dataStore = WKWebsiteDataStore.default()
        let cookies = await dataStore.httpCookieStore.allCookies()
        for cookie in cookies where cookie.domain.contains("google.") || cookie.domain.contains("gmail.") {
            await dataStore.httpCookieStore.deleteCookie(cookie)
        }
        #endif
        isConnected = false
        lastScanError = "已断开 Google 账号连接"
        saveSettings()
    }

    // MARK: - 生命周期与每半天（12 小时）定时调度器

    private func setupLifecycleAndTimers() {
        #if os(macOS)
        dayChangeObserver = NotificationCenter.default.addObserver(
            forName: .NSCalendarDayChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkPeriodicGmailScanIfNeeded()
                self?.scheduleNextHalfDayTimer()
            }
        }

        appActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkPeriodicGmailScanIfNeeded()
            }
        }
        #endif

        scheduleNextHalfDayTimer()
    }

    /// 严格调度下一个「每半天」（06:00 或 18:00，或距离上次满 12 小时）的扫描定时器
    public func scheduleNextHalfDayTimer() {
        halfDayTimer?.invalidate()
        let now = Date()
        let calendar = Calendar.current

        var comp6 = calendar.dateComponents([.year, .month, .day], from: now)
        comp6.hour = 6
        comp6.minute = 0
        comp6.second = 0
        var target6 = calendar.date(from: comp6) ?? now
        if target6 <= now {
            target6 = calendar.date(byAdding: .day, value: 1, to: target6) ?? now
        }

        var comp18 = calendar.dateComponents([.year, .month, .day], from: now)
        comp18.hour = 18
        comp18.minute = 0
        comp18.second = 0
        var target18 = calendar.date(from: comp18) ?? now
        if target18 <= now {
            target18 = calendar.date(byAdding: .day, value: 1, to: target18) ?? now
        }

        let nextTarget = min(target6, target18)
        let interval = max(60, nextTarget.timeIntervalSince(now))

        halfDayTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                _ = await self?.fetchRecentGmailItems(force: true)
                self?.scheduleNextHalfDayTimer()
            }
        }
    }

    /// 检查是否已达到半天（12 小时）扫描周期，若达到则自动后台触发
    public func checkPeriodicGmailScanIfNeeded() {
        guard !isScanning else { return }
        guard let last = lastSyncDate else {
            Task {
                _ = await fetchRecentGmailItems(force: true)
            }
            return
        }

        let elapsedSeconds = Date().timeIntervalSince(last)
        let thresholdSeconds = Double(syncIntervalHours) * 3600.0 // 12 小时
        if elapsedSeconds >= thresholdSeconds {
            Task {
                _ = await fetchRecentGmailItems(force: true)
            }
        }
    }

    /// 将 QQ 邮箱等外部邮箱抓取到的重要邮件合并入统一邮件流（供 06:00 早报与 22:00 晚报共同消费）
    public func mergeExternalMailItems(_ externalItems: [GmailMessageItem]) {
        guard !externalItems.isEmpty else { return }
        var updated = recentGmailItems
        for item in externalItems {
            if !updated.contains(where: { $0.id == item.id || ($0.subject == item.subject && $0.sender == item.sender) }) {
                updated.insert(item, at: 0)
            }
        }
        self.recentGmailItems = Array(updated.prefix(40))
    }

    // MARK: - Cookie 会话检测与静默扫描

    /// 检查 WKWebsiteDataStore 中是否存在有效的 Google 登录会话 Cookie
    @discardableResult
    public func refreshConnectionStateFromCookies() async -> Bool {
        #if os(macOS)
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        let hasGoogleAuthCookie = cookies.contains { cookie in
            (cookie.domain.contains("google.com") || cookie.domain.contains("gmail.com")) &&
            (cookie.name == "SID" || cookie.name == "HSID" || cookie.name == "SSID" ||
             cookie.name == "__Secure-1PSID" || cookie.name == "__Secure-3PSID" || cookie.name == "OSID")
        }
        if hasGoogleAuthCookie {
            self.isConnected = true
            self.lastScanError = nil
            self.saveSettings()
        }
        return hasGoogleAuthCookie
        #else
        return isConnected
        #endif
    }

    /// 使用网页已登录的 Google 账号会话直接抓取 Gmail 邮件（Atom Feed + Web DOM 双通道）
    @discardableResult
    public func fetchRecentGmailItems(limit: Int = 20, force: Bool = false) async -> [GmailMessageItem] {
        guard !isScanning else { return recentGmailItems }
        isScanning = true
        defer { isScanning = false }

        #if os(macOS)
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        let googleCookies = cookies.filter {
            $0.domain.contains("google.com") || $0.domain.contains("gmail.com")
        }
        let hasAuth = googleCookies.contains {
            ["SID", "HSID", "SSID", "__Secure-1PSID", "__Secure-3PSID", "OSID"].contains($0.name)
        }

        guard hasAuth else {
            self.lastScanError = "请点击「弹出网页登录 Google 账号」完成登录授权"
            return recentGmailItems
        }

        self.isConnected = true
        self.saveSettings()

        var collectedItems: [GmailMessageItem] = []

        // 通道 1：通过已登录 Cookie 直接请求 Gmail Atom Feed (未读 + 重要邮件)
        let feedURLs = [
            "https://mail.google.com/mail/u/0/feed/atom",
            "https://mail.google.com/mail/u/0/feed/atom/important",
            "https://mail.google.com/mail/u/0/feed/atom/inbox"
        ]

        let sessionConfig = URLSessionConfiguration.ephemeral
        sessionConfig.httpShouldSetCookies = true
        for cookie in googleCookies {
            sessionConfig.httpCookieStorage?.setCookie(cookie)
        }
        sessionConfig.httpAdditionalHeaders = [
            "User-Agent": Self.safariUserAgent,
            "Accept": "application/atom+xml,application/xml,text/xml;q=0.9,*/*;q=0.8"
        ]
        let session = URLSession(configuration: sessionConfig)

        for urlStr in feedURLs {
            guard let url = URL(string: urlStr) else { continue }
            do {
                let (data, response) = try await session.data(from: url)
                if let httpResp = response as? HTTPURLResponse, httpResp.statusCode == 200,
                   let xmlString = String(data: data, encoding: .utf8) {
                    let parsed = Self.parseGmailAtomFeed(xmlString: xmlString)
                    if let detectedEmail = parsed.accountEmail, !detectedEmail.isEmpty {
                        self.gmailAddress = detectedEmail
                    }
                    for item in parsed.items {
                        if !collectedItems.contains(where: { $0.id == item.id || ($0.subject == item.subject && $0.sender == item.sender) }) {
                            collectedItems.append(item)
                        }
                    }
                }
            } catch {
                continue
            }
        }

        // 通道 2：如果当前有活跃的 Gmail 网页视图，同时从页面 DOM 提取收件箱邮件列表（覆盖已读邮件）
        if let webView = activeWebView {
            let domResult = await extractEmailsFromWebViewDOM(webView)
            if let email = domResult.accountEmail, !email.isEmpty {
                self.gmailAddress = email
            }
            for item in domResult.items {
                if !collectedItems.contains(where: { $0.subject == item.subject && $0.sender == item.sender }) {
                    collectedItems.append(item)
                }
            }
        }

        if !collectedItems.isEmpty {
            let limited = Array(collectedItems.prefix(limit))
            self.recentGmailItems = limited
            self.lastSyncDate = Date()
            self.lastScanError = nil

            UserDefaults.standard.set(self.lastSyncDate, forKey: Self.userDefaultsLastSyncKey)
            if let data = try? JSONEncoder().encode(limited) {
                UserDefaults.standard.set(data, forKey: Self.userDefaultsCachedKey)
            }
            return limited
        } else {
            // 已登录成功但收件箱无新未读项时，更新时间并保留邮件列表
            self.lastSyncDate = Date()
            self.lastScanError = nil
            UserDefaults.standard.set(self.lastSyncDate, forKey: Self.userDefaultsLastSyncKey)
            return recentGmailItems
        }
        #else
        return recentGmailItems
        #endif
    }

    // MARK: - 从活跃 WebView DOM 抓取收件箱行与当前登录邮箱

    #if os(macOS)
    fileprivate func handleWebViewDidFinishNavigation(_ webView: WKWebView) async {
        self.activeWebView = webView
        if let urlStr = webView.url?.absoluteString {
            self.currentWebURLString = urlStr
        }

        let hasAuth = await refreshConnectionStateFromCookies()
        guard hasAuth else { return }

        // 若已进入 mail.google.com，提取邮箱地址与收件箱列表
        if let host = webView.url?.host, host.contains("mail.google.com") {
            // 稍等 Gmail 首屏渲染完成
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            _ = await fetchRecentGmailItems(force: true)
        }
    }

    private func extractEmailsFromWebViewDOM(_ webView: WKWebView) async -> (accountEmail: String?, items: [GmailMessageItem]) {
        let js = """
        (function() {
            var accountEmail = "";
            var titleMatch = document.title.match(/[a-zA-Z0-9._%+\\-]+@[a-zA-Z0-9.\\-]+\\.[a-zA-Z]{2,}/);
            if (titleMatch) {
                accountEmail = titleMatch[0];
            } else {
                var emailEl = document.querySelector('[data-email]');
                if (emailEl) accountEmail = emailEl.getAttribute('data-email') || "";
            }

            var rows = document.querySelectorAll('tr.zA');
            var items = [];
            for (var i = 0; i < Math.min(rows.length, 20); i++) {
                var r = rows[i];
                var senderEl = r.querySelector('.yX .yW span[email]') || r.querySelector('.yX .yW');
                var sender = senderEl ? (senderEl.getAttribute('email') ? (senderEl.innerText + ' <' + senderEl.getAttribute('email') + '>') : senderEl.innerText) : '未知发件人';
                var subjEl = r.querySelector('.bog');
                var subject = subjEl ? subjEl.innerText.trim() : '无主题';
                var snipEl = r.querySelector('.y2');
                var snippet = snipEl ? snipEl.innerText.replace(/^\\s*-\\s*/, '').trim() : '';
                items.push({
                    id: 'dom-' + i + '-' + subject.slice(0, 16),
                    subject: subject,
                    sender: sender.trim(),
                    snippet: snippet
                });
            }
            return JSON.stringify({ accountEmail: accountEmail, items: items });
        })();
        """

        do {
            guard let jsonStr = try await webView.evaluateJavaScript(js) as? String,
                  let data = jsonStr.data(using: .utf8),
                  let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return (nil, [])
            }

            let email = obj["accountEmail"] as? String
            let rawItems = obj["items"] as? [[String: Any]] ?? []
            let accountLabel = (email?.isEmpty == false) ? email! : gmailAddress

            let parsed: [GmailMessageItem] = rawItems.compactMap { dict in
                guard let subject = dict["subject"] as? String, !subject.isEmpty else { return nil }
                let sender = (dict["sender"] as? String) ?? "未知发件人"
                let snippet = (dict["snippet"] as? String) ?? ""
                let id = (dict["id"] as? String) ?? UUID().uuidString
                let (category, deadline) = Self.categorizeMail(subject: subject, snippet: snippet)
                return GmailMessageItem(
                    id: id,
                    subject: subject,
                    sender: sender,
                    date: Date(),
                    snippet: snippet,
                    category: category,
                    extractedDeadline: deadline,
                    sourceAccount: "Gmail (\(accountLabel))"
                )
            }
            return (email, parsed)
        } catch {
            return (nil, [])
        }
    }
    #endif

    // MARK: - Gmail 官方 Atom XML 解析器

    public nonisolated static func parseGmailAtomFeed(xmlString: String) -> (accountEmail: String?, items: [GmailMessageItem]) {
        var accountEmail: String? = nil

        // 提取 <title>Gmail - Inbox for xxx@gmail.com</title> 中的邮箱
        if let emailRegex = try? NSRegularExpression(pattern: "[a-zA-Z0-9._%+\\-]+@[a-zA-Z0-9.\\-]+\\.[a-zA-Z]{2,}"),
           let firstTagRange = xmlString.range(of: "<entry>") ?? xmlString.range(of: "</feed>") {
            let headerSlice = String(xmlString[..<firstTagRange.lowerBound])
            if let match = emailRegex.firstMatch(in: headerSlice, range: NSRange(headerSlice.startIndex..., in: headerSlice)),
               let range = Range(match.range, in: headerSlice) {
                accountEmail = String(headerSlice[range])
            }
        }

        var items: [GmailMessageItem] = []
        let entryPattern = "<entry>([\\s\\S]*?)</entry>"
        guard let entryRegex = try? NSRegularExpression(pattern: entryPattern) else {
            return (accountEmail, [])
        }

        let matches = entryRegex.matches(in: xmlString, range: NSRange(xmlString.startIndex..., in: xmlString))
        let isoFormatter = ISO8601DateFormatter()

        for (index, match) in matches.enumerated() {
            guard let range = Range(match.range(at: 1), in: xmlString) else { continue }
            let entryXML = String(xmlString[range])

            let title = decodeXMLEntities(extractXMLTag("title", from: entryXML) ?? "无主题")
            let summary = decodeXMLEntities(extractXMLTag("summary", from: entryXML) ?? "")
            let id = extractXMLTag("id", from: entryXML) ?? "atom-\(index)"
            let issuedStr = extractXMLTag("issued", from: entryXML) ?? extractXMLTag("modified", from: entryXML)
            let date = issuedStr.flatMap { isoFormatter.date(from: $0) } ?? Date()

            var sender = "未知发件人"
            if let authorBlock = extractXMLTag("author", from: entryXML) {
                let name = decodeXMLEntities(extractXMLTag("name", from: authorBlock) ?? "")
                let email = decodeXMLEntities(extractXMLTag("email", from: authorBlock) ?? "")
                if !name.isEmpty && !email.isEmpty {
                    sender = "\(name) <\(email)>"
                } else if !email.isEmpty {
                    sender = email
                } else if !name.isEmpty {
                    sender = name
                }
            }

            let (category, deadline) = categorizeMail(subject: title, snippet: summary)
            let sourceLabel = accountEmail.map { "Gmail (\($0))" } ?? "Google Gmail"

            items.append(
                GmailMessageItem(
                    id: id,
                    subject: title,
                    sender: sender,
                    date: date,
                    snippet: summary,
                    category: category,
                    extractedDeadline: deadline,
                    sourceAccount: sourceLabel
                )
            )
        }

        return (accountEmail, items)
    }

    private nonisolated static func extractXMLTag(_ tag: String, from xml: String) -> String? {
        let pattern = "<\(tag)[^>]*>([\\s\\S]*?)</\(tag)>"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: xml, range: NSRange(xml.startIndex..., in: xml)),
              let range = Range(match.range(at: 1), in: xml) else {
            return nil
        }
        return String(xml[range]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private nonisolated static func decodeXMLEntities(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
    }

    // MARK: - 邮件考务与学术自动归类器

    public nonisolated static func categorizeMail(subject: String, snippet: String) -> (ExamMailCategory, String?) {
        let combined = "\(subject) \(snippet)".lowercased()

        var category: ExamMailCategory = .general
        if combined.contains("准考证") || combined.contains("考场") || combined.contains("座号") || combined.contains("打印准考证") {
            category = .admitCard
        } else if combined.contains("初试") || combined.contains("复试") || combined.contains("成绩") || combined.contains("录取") || combined.contains("调剂") {
            category = .examResult
        } else if combined.contains("报名") || combined.contains("缴费") || combined.contains("学信网") || combined.contains("确认") {
            category = .registration
        } else if combined.contains("招考公告") || combined.contains("大纲") || combined.contains("研招网") || combined.contains("国家公务员局") || combined.contains("考试院") {
            category = .examNotice
        } else if combined.contains("decision") ||
                  combined.contains("control") || combined.contains("paper") || combined.contains("manuscript") ||
                  combined.contains("reviewer") || combined.contains("review") || combined.contains("springer") ||
                  combined.contains("elsevier") || combined.contains("ieee") || combined.contains("arxiv") {
            category = .academic
        }

        var deadline: String? = nil
        let pattern = "(\\d{1,2}月\\d{1,2}日|\\d{4}-\\d{2}-\\d{2})"
        if let regex = try? NSRegularExpression(pattern: pattern),
           let match = regex.firstMatch(in: combined, range: NSRange(combined.startIndex..., in: combined)),
           let range = Range(match.range, in: combined) {
            deadline = String(combined[range])
        }

        return (category, deadline)
    }

    // MARK: - 优质高保真初始基线

    public static func defaultBaselineGmailItems() -> [GmailMessageItem] {
        // 未授权或未同步时返回空列表，绝不注入虚构或特定个人测试邮件
        return []
    }
}

#if os(macOS)
// MARK: - Google 官方网页登录弹窗视图

struct GmailWebLoginModalView: View {
    @ObservedObject var service: GmailBridgeService

    var body: some View {
        VStack(spacing: 0) {
            // 顶部状态与控制栏
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "globe")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color(red: 0.90, green: 0.32, blue: 0.25))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("登录 Google 账号连接 Gmail")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)

                        Text(service.currentWebURLString)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                // 登录状态徽标
                HStack(spacing: 5) {
                    Circle()
                        .fill(service.isConnected ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(service.isConnected ? "已检测到 Google 登录 (\(service.gmailAddress))" : "请在下方网页登录您的 Google 账号")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(service.isConnected ? Color.green : Color.orange)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill((service.isConnected ? Color.green : Color.orange).opacity(0.12))
                )

                Button {
                    service.closeWebLoginWindowAndSync()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text("完成并同步邮件")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(AppSurfaceTheme.invertedText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(red: 0.05, green: 0.62, blue: 0.58))
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            // 内嵌原生 WKWebView 网页
            GmailWKWebViewRepresentable(service: service)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 820, minHeight: 580)
    }
}

struct GmailWKWebViewRepresentable: NSViewRepresentable {
    @ObservedObject var service: GmailBridgeService

    func makeCoordinator() -> Coordinator {
        Coordinator(service: service)
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.preferences.javaScriptCanOpenWindowsAutomatically = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = GmailBridgeService.safariUserAgent
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true

        let targetURL = service.isConnected ? GmailBridgeService.gmailInboxURL : GmailBridgeService.googleLoginURL
        webView.load(URLRequest(url: targetURL))
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let service: GmailBridgeService

        init(service: GmailBridgeService) {
            self.service = service
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor in
                await service.handleWebViewDidFinishNavigation(webView)
            }
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
                webView.load(URLRequest(url: url))
            }
            return nil
        }
    }
}
#endif
