import Foundation
import Combine
#if os(macOS)
import AppKit
import SwiftUI
import WebKit
import SwiftData
import Network

/// macOS 原生应用生态连接器（备忘录、邮箱、提醒事项、日历、通讯录及外部 Web 应用桥接）
@MainActor
public final class AppleEcosystemBridge: ObservableObject {
    public static let shared = AppleEcosystemBridge()

    // MARK: - Published State

    @Published public private(set) var notesFolders: [AppleNotesFolder] = []
    @Published public private(set) var currentFolderNotes: [AppleNoteItem] = []
    @Published public private(set) var recentMailItems: [AppleMailItem] = []
    @Published public private(set) var pendingReminders: [AppleReminderItem] = []
    @Published public private(set) var upcomingEvents: [AppleCalendarItem] = []
    @Published public private(set) var contacts: [AppleContactItem] = []

    @Published public private(set) var isScanning: Bool = false
    @Published public private(set) var lastSyncDate: Date? = nil
    @Published public var selectedNotesFolderName: String? = nil

    private init() {}

    // MARK: - JXA 执行引擎核心

    /// 执行 JXA (JavaScript for Automation) 脚本，并通过 argv 传递参数，安全防转义
    private func runJXA(script: String, arguments: [String] = [], timeoutSeconds: Double = 6.0) async -> String? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                var fullArgs = ["-l", "JavaScript", "-e", script]
                fullArgs.append(contentsOf: arguments)
                process.arguments = fullArgs

                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = Pipe()

                do {
                    try process.run()

                    // 超时保护定时器
                    let timer = DispatchSource.makeTimerSource(queue: .global())
                    timer.schedule(deadline: .now() + timeoutSeconds)
                    timer.setEventHandler {
                        if process.isRunning {
                            process.terminate()
                        }
                    }
                    timer.resume()

                    process.waitUntilExit()
                    timer.cancel()

                    guard process.terminationStatus == 0 else {
                        continuation.resume(returning: nil)
                        return
                    }

                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.resume(returning: output)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    // MARK: - 1. 备忘录 (Apple Notes) 深度连接

    /// 获取备忘录的所有文件夹列表
    public func fetchNotesFolders() async -> [AppleNotesFolder] {
        let script = """
        function run(argv) {
            try {
                const Notes = Application("Notes");
                const folders = Notes.folders();
                const list = [];
                for (let f of folders) {
                    let count = 0;
                    try { count = f.notes.length; } catch(e) {}
                    list.push({
                        id: f.id(),
                        name: f.name(),
                        noteCount: count
                    });
                }
                return JSON.stringify(list);
            } catch (err) {
                return "[]";
            }
        }
        """

        guard let jsonString = await runJXA(script: script),
              let data = jsonString.data(using: .utf8),
              let list = try? JSONDecoder().decode([RawFolderDTO].self, from: data) else {
            return []
        }

        let folders = list.map { AppleNotesFolder(id: $0.id, name: $0.name, noteCount: $0.noteCount) }
        self.notesFolders = folders
        if selectedNotesFolderName == nil, let first = folders.first(where: { $0.name.contains("公考") || $0.name.contains("笔记") || $0.name.contains("学术") }) ?? folders.first {
            selectedNotesFolderName = first.name
        }
        return folders
    }

    /// 获取指定文件夹中的笔记列表
    public func fetchNotes(in folderName: String) async -> [AppleNoteItem] {
        let script = """
        function run(argv) {
            try {
                const folderName = argv[0];
                const Notes = Application("Notes");
                const folder = Notes.folders.byName(folderName);
                if (!folder) return "[]";
                const notes = folder.notes();
                const maxCount = Math.min(notes.length, 30);
                const list = [];
                for (let i = 0; i < maxCount; i++) {
                    const n = notes[i];
                    let body = "";
                    try { body = n.plaintext(); } catch(e) {}
                    let modStr = null;
                    try {
                        const d = n.modificationDate();
                        if (d) modStr = d.toISOString();
                    } catch(e) {}
                    list.push({
                        id: n.id(),
                        name: n.name() || "未命名备忘",
                        folder: folderName,
                        body: body,
                        modified: modStr
                    });
                }
                return JSON.stringify(list);
            } catch (err) {
                return "[]";
            }
        }
        """

        guard let jsonString = await runJXA(script: script, arguments: [folderName]),
              let data = jsonString.data(using: .utf8),
              let list = try? JSONDecoder().decode([RawNoteDTO].self, from: data) else {
            return []
        }

        let isoFormatter = ISO8601DateFormatter()
        let notes: [AppleNoteItem] = list.map { raw in
            let date = raw.modified.flatMap { isoFormatter.date(from: $0) }
            return AppleNoteItem(
                id: raw.id,
                name: raw.name,
                folder: raw.folder,
                body: raw.body,
                modifiedDate: date
            )
        }

        self.currentFolderNotes = notes
        return notes
    }

    /// 将备忘录中的内容提炼为「考点记忆卡片」（智能拆解错因思维陷阱与秒杀SOP）
    public func extractExamConcepts(from note: AppleNoteItem) -> [ExamMemoryItem] {
        let fullText = "\(note.name)\n\(note.body)"

        // 1. 科目推断
        var subject = "行测"
        if fullText.contains("申论") || fullText.contains("大作文") || fullText.contains("综合分析") {
            subject = "申论"
        } else if fullText.contains("数学") || fullText.contains("微积分") || fullText.contains("线性代数") || fullText.contains("求导") {
            subject = "考研数学"
        } else if fullText.contains("英语") || fullText.contains("长难句") || fullText.contains("六级") || fullText.contains("阅读理解") {
            subject = "考研英语"
        } else if fullText.contains("政治") || fullText.contains("马原") || fullText.contains("毛中特") || fullText.contains("史纲") {
            subject = "考研政治"
        } else if fullText.contains("论文") || fullText.contains("CNN") || fullText.contains("卷积") || fullText.contains("金融") || fullText.contains("学术") {
            subject = "专业课"
        } else if fullText.contains("增长率") || fullText.contains("比重") || fullText.contains("基期") || fullText.contains("资料分析") {
            subject = "行测"
        }

        // 2. 切分行并提取陷阱与核心要点
        let lines = note.body.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        var traps: [String] = []
        var sops: [String] = []

        for line in lines {
            if line.contains("不要") || line.contains("切忌") || line.contains("陷阱") ||
               line.contains("错误") || line.contains("混淆") || line.contains("失误") ||
               line.contains("竭泽而渔") || line.contains("一定要先理解") || line.contains("练习") {
                traps.append(line)
            } else if line.contains("是") || line.contains("公式") || line.contains("等于") ||
                      line.contains("原则") || line.contains("SOP") || line.contains("概念") ||
                      line.contains("计算") || line.contains("环比") || line.contains("基期") {
                sops.append(line)
            }
        }

        // 如果没有明确切分出的单句，使用整个文本
        let finalTrap = traps.isEmpty ? (lines.first ?? "未标注重难陷阱") : traps.joined(separator: "；")
        let finalSop = sops.isEmpty ? (lines.dropFirst().joined(separator: "；")) : sops.joined(separator: "；")

        let topicTitle = note.name.isEmpty || note.name == "问题" ? "备忘录提炼: \(lines.first?.prefix(18) ?? "核心知识点")" : note.name

        let item = ExamMemoryItem(
            subject: subject,
            topic: topicTitle,
            coreConcept: finalSop.isEmpty ? "巩固备忘录要点" : finalSop,
            trapAndMistake: finalTrap,
            masteryLevel: 0.25,
            reviewCount: 0,
            nextReviewDate: Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        )

        return [item]
    }

    /// 将每日战报导出并同步至 Apple Notes（多端 iCloud 同步）
    public func exportDiaryToNotes(diary: DailyStudyDiary) async throws -> Bool {
        let dateStr = diary.date.formatted(date: .numeric, time: .omitted)
        let noteTitle = "【TodayFocus 备考战报】\(dateStr)"

        var html = "<h1>\(noteTitle)</h1>"
        html += "<p><b>今日有效专注</b>：\(diary.totalFocusMinutes) 分钟 ｜ <b>攻坚轮次</b>：\(diary.sessionCount) 次 ｜ <b>综合效率指数</b>：\(diary.efficiencyScore) 分</p>"

        if !diary.subjectMinutes.isEmpty {
            let subText = diary.subjectMinutes.map { "\($0.key): \($0.value)分钟" }.joined(separator: "，")
            html += "<p><b>各科专注明细</b>：\(subText)</p>"
        }

        html += "<hr/>"
        html += "<h3>💡 AI 备考深度复盘与点评</h3>"
        html += "<p>\(diary.aiReviewReport.replacingOccurrences(of: "\n", with: "<br>"))</p>"

        if !diary.breakthroughKeypoints.isEmpty {
            html += "<h3>🎯 今日攻克/沉淀考点</h3><ul>"
            for kp in diary.breakthroughKeypoints {
                html += "<li>\(kp)</li>"
            }
            html += "</ul>"
        }

        if !diary.tomorrowActionPlan.isEmpty {
            html += "<h3>🚀 明日优先攻坚破局点</h3><ul>"
            for plan in diary.tomorrowActionPlan {
                html += "<li>\(plan)</li>"
            }
            html += "</ul>"
        }

        html += "<p style='color: #888; font-size: 11px;'>— 本战报由 TodayFocus 备考中枢自动化同步生成 —</p>"

        let script = """
        function run(argv) {
            try {
                const folderName = argv[0];
                const noteTitle = argv[1];
                const htmlBody = argv[2];
                const Notes = Application("Notes");
                let folder = Notes.folders.byName(folderName);
                if (!folder) {
                    folder = Notes.Folder({ name: folderName });
                    Notes.folders.push(folder);
                }
                // 查找是否已有今日同名笔记，有则更新，无则新建
                const existing = folder.notes.where({ name: noteTitle })();
                if (existing.length > 0) {
                    existing[0].body = htmlBody;
                } else {
                    const newNote = Notes.Note({ body: htmlBody });
                    folder.notes.push(newNote);
                }
                return "SUCCESS";
            } catch (err) {
                return "ERROR: " + err.message;
            }
        }
        """

        guard let result = await runJXA(script: script, arguments: ["TodayFocus 学习档案", noteTitle, html]),
              result.contains("SUCCESS") else {
            return false
        }
        return true
    }

    /// 将考点记忆卡片导出至 Apple Notes
    public func exportMemoryItemToNotes(item: ExamMemoryItem) async throws -> Bool {
        let noteTitle = "【考点记忆】\(item.topic)"
        var html = "<h1>\(noteTitle)</h1>"
        html += "<p><b>归属科目</b>：\(item.subject) ｜ <b>当前掌握度</b>：\(item.masteryLevelDescription) (\(Int(item.masteryLevel * 100))%)</p>"
        html += "<hr/>"
        html += "<p>• <b>错因思维陷阱</b>：\(item.trapAndMistake)</p>"
        html += "<p>• <b>极速秒杀SOP</b>：\(item.coreConcept)</p>"
        html += "<p style='color: #888; font-size: 11px;'>下一次建议艾宾浩斯复习：\(item.nextReviewDate.formatted(date: .abbreviated, time: .shortened))</p>"

        let script = """
        function run(argv) {
            try {
                const folderName = argv[0];
                const noteTitle = argv[1];
                const htmlBody = argv[2];
                const Notes = Application("Notes");
                let folder = Notes.folders.byName(folderName);
                if (!folder) {
                    folder = Notes.Folder({ name: folderName });
                    Notes.folders.push(folder);
                }
                const existing = folder.notes.where({ name: noteTitle })();
                if (existing.length > 0) {
                    existing[0].body = htmlBody;
                } else {
                    const newNote = Notes.Note({ body: htmlBody });
                    folder.notes.push(newNote);
                }
                return "SUCCESS";
            } catch (err) {
                return "ERROR: " + err.message;
            }
        }
        """

        guard let result = await runJXA(script: script, arguments: ["TodayFocus 学习档案", noteTitle, html]),
              result.contains("SUCCESS") else {
            return false
        }
        return true
    }

    // MARK: - 2. 邮箱 (Google Gmail 直连，完全脱离 Apple Mail)

    /// 直连 Google Gmail 邮箱扫描重要考务通知与学术邮件（不依赖 Apple Mail 客户端）
    public func fetchMailItems(limit: Int = 15) async -> [AppleMailItem] {
        let items = await GmailBridgeService.shared.fetchRecentGmailItems(limit: limit)
        self.recentMailItems = items
        return items
    }

    private func categorizeMail(subject: String, snippet: String) -> (ExamMailCategory, String?) {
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
        } else if combined.contains("deepseek") || combined.contains("paper") || combined.contains("arxiv") || combined.contains("review") || combined.contains("reinforcement learning") || combined.contains("sci") {
            category = .academic
        }

        // 简易正则抓取时间或截止点
        var deadline: String? = nil
        let pattern = "(\\d{1,2}月\\d{1,2}日|\\d{4}-\\d{2}-\\d{2})"
        if let regex = try? NSRegularExpression(pattern: pattern),
           let match = regex.firstMatch(in: combined, range: NSRange(combined.startIndex..., in: combined)),
           let range = Range(match.range, in: combined) {
            deadline = String(combined[range])
        }

        return (category, deadline)
    }

    // MARK: - 3. 提醒事项 (Apple Reminders) 待办连接

    /// 获取系统中未完成的待办事项
    public func fetchReminders() async -> [AppleReminderItem] {
        let script = """
        function run(argv) {
            try {
                const Reminders = Application("Reminders");
                const lists = Reminders.lists();
                const result = [];
                for (let l of lists) {
                    const lName = l.name();
                    const rems = l.reminders.where({ completed: false })();
                    for (let r of rems) {
                        let dStr = null;
                        try {
                            const d = r.dueDate();
                            if (d) dStr = d.toISOString();
                        } catch(e) {}
                        result.push({
                            id: r.id(),
                            list: lName,
                            name: r.name() || "未命名待办",
                            body: r.body() || "",
                            dueDate: dStr
                        });
                    }
                }
                return JSON.stringify(result);
            } catch (err) {
                return "[]";
            }
        }
        """

        guard let jsonString = await runJXA(script: script),
              let data = jsonString.data(using: .utf8),
              let list = try? JSONDecoder().decode([RawReminderDTO].self, from: data) else {
            return []
        }

        let isoFormatter = ISO8601DateFormatter()
        let reminders: [AppleReminderItem] = list.map { raw in
            let date = raw.dueDate.flatMap { isoFormatter.date(from: $0) }
            return AppleReminderItem(
                id: raw.id,
                listName: raw.list,
                title: raw.name,
                notes: raw.body,
                dueDate: date
            )
        }

        self.pendingReminders = reminders
        return reminders
    }

    /// 将系统提醒事项转化为 TodayFocus 的专注任务
    public func importReminderAsFocusTask(reminder: AppleReminderItem) {
        let context = ModelContext(FocusSessionModelContainer.shared)
        let repo = TasksRepository(modelContext: context)

        let task = FocusTask(
            title: reminder.title,
            details: reminder.notes.isEmpty ? "来自系统提醒事项 (\(reminder.listName))" : reminder.notes,
            estimatedMinutes: 25,
            priority: .medium
        )

        try? repo.save(task)
    }

    // MARK: - 4. 日历 (Apple Calendar) 日程连接

    /// 获取接下来 N 天内的日程事件
    public func fetchCalendarEvents(daysAhead: Int = 7) async -> [AppleCalendarItem] {
        let script = """
        function run(argv) {
            try {
                const Calendar = Application("Calendar");
                const today = new Date();
                const future = new Date();
                future.setDate(today.getDate() + 7);
                const cals = Calendar.calendars();
                const result = [];
                for (let c of cals) {
                    const cName = c.name();
                    const events = c.events.where({ startDate: { _greaterThan: today, _lessThan: future } })();
                    for (let ev of events) {
                        let dStr = null;
                        try {
                            const d = ev.startDate();
                            if (d) dStr = d.toISOString();
                        } catch(e) {}
                        result.push({
                            id: ev.id(),
                            title: ev.summary() || "未命名日程",
                            startDate: dStr,
                            calendarName: cName
                        });
                    }
                }
                return JSON.stringify(result);
            } catch (err) {
                return "[]";
            }
        }
        """

        guard let jsonString = await runJXA(script: script, timeoutSeconds: 6.0),
              let data = jsonString.data(using: .utf8),
              let list = try? JSONDecoder().decode([RawCalendarDTO].self, from: data) else {
            return []
        }

        let isoFormatter = ISO8601DateFormatter()
        let events: [AppleCalendarItem] = list.map { raw in
            let date = raw.startDate.flatMap { isoFormatter.date(from: $0) }
            return AppleCalendarItem(
                id: raw.id,
                title: raw.title,
                startDate: date,
                calendarName: raw.calendarName
            )
        }

        self.upcomingEvents = events
        return events
    }

    // MARK: - 5. 通讯录 (Apple Contacts) 联系人连接与记忆同步

    /// 读取 macOS 系统通讯录联系人并自动写入记忆库 People 文件夹
    @discardableResult
    public func fetchContacts(limit: Int = 40) async -> [AppleContactItem] {
        let script = """
        function run(argv) {
            try {
                const Contacts = Application("Contacts");
                const people = Contacts.people();
                const limit = Math.min(people.length, \(limit));
                const result = [];
                for (let i = 0; i < limit; i++) {
                    const p = people[i];
                    const name = p.name() || "";
                    if (!name) continue;
                    let org = "";
                    try { org = p.organization() || ""; } catch(e) {}
                    let email = "";
                    try {
                        const emails = p.emails();
                        if (emails && emails.length > 0) email = emails[0].value() || "";
                    } catch(e) {}
                    let phone = "";
                    try {
                        const phones = p.phones();
                        if (phones && phones.length > 0) phone = phones[0].value() || "";
                    } catch(e) {}
                    result.push({
                        id: p.id(),
                        fullName: name,
                        organization: org,
                        email: email,
                        phone: phone
                    });
                }
                return JSON.stringify(result);
            } catch (err) {
                return "[]";
            }
        }
        """

        var items: [AppleContactItem] = []
        if let jsonString = await runJXA(script: script, timeoutSeconds: 6.0),
           let data = jsonString.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([RawContactDTO].self, from: data) {
            items = decoded.map {
                AppleContactItem(
                    id: $0.id,
                    fullName: $0.fullName,
                    organization: $0.organization,
                    email: $0.email,
                    phone: $0.phone
                )
            }
        }

        self.contacts = items

        guard !items.isEmpty else {
            return items
        }

        let lines: [String] = items.prefix(20).map { contact in
            var details: [String] = []
            if !contact.organization.isEmpty { details.append(contact.organization) }
            if !contact.email.isEmpty { details.append("邮箱 \(contact.email)") }
            if !contact.phone.isEmpty { details.append("电话 \(contact.phone)") }
            let detailStr = details.isEmpty ? "系统通讯录联系人" : details.joined(separator: " · ")
            return "\(contact.fullName)：\(detailStr)"
        }

        ExamMemoryStore.shared.deleteDocument(id: "apple-contacts-directory")
        ExamMemoryStore.shared.addDocument(
            folderID: "people",
            title: "apple-contacts-directory",
            sectionHeading: "Apple 通讯录同步联系人",
            contentText: lines.joined(separator: "\n"),
            sourceTag: "Apple Contacts"
        )
        return items
    }

    // MARK: - 全量一键扫描

    public func scanAllEcosystem() async {
        isScanning = true
        defer {
            isScanning = false
            lastSyncDate = Date()
        }

        _ = await fetchNotesFolders()
        if let folder = selectedNotesFolderName {
            _ = await fetchNotes(in: folder)
        }
        _ = await fetchReminders()
        _ = await fetchMailItems(limit: 12)
        _ = await fetchCalendarEvents(daysAhead: 7)
        _ = await fetchContacts(limit: 30)
    }
}

private struct RawContactDTO: Codable {
    let id: String
    let fullName: String
    let organization: String
    let email: String
    let phone: String
}

// MARK: - 外部应用（飞书 · 钉钉 · 微信读书 · Discord · Google 日历 · QQ 邮箱）真实 WebKit 登录与数据桥接器

@MainActor
public final class ExternalAppWebConnector: ObservableObject {
    public static let shared = ExternalAppWebConnector()

    public struct ServiceDescriptor {
        public let appID: String
        public let displayName: String
        public let loginURL: URL
        public let cookieDomains: [String]
        public let targetMemoryFolderID: String
        public let targetDocumentTitle: String
        public let sectionHeading: String
        public let localAppBundleNames: [String]
    }

    @Published public var activeDescriptor: ServiceDescriptor? = nil
    @Published public var currentURLString: String = ""
    @Published public var isSessionDetected: Bool = false
    @Published public var statusSummary: String = ""
    @Published public private(set) var lastSilentSyncDate: Date? = nil

    private var webWindow: NSWindow? = nil
    private weak var activeWebView: WKWebView? = nil
    private var headlessWebView: WKWebView? = nil
    private var periodicSyncTimer: Timer? = nil

    private init() {
        schedulePeriodicSilentSync()
    }

    /// 每 12 小时自动后台静默同步所有已连接的外部服务（微信读书 JSON API / QQ 邮箱 / Google 日历 / 飞书 / 钉钉 / Discord）
    public func schedulePeriodicSilentSync() {
        periodicSyncTimer?.invalidate()
        periodicSyncTimer = Timer.scheduledTimer(withTimeInterval: 12 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.performSilentBackgroundSyncForAllConnectedApps()
            }
        }
    }

    /// 无需弹窗，在后台利用持久化 Cookie、JSON API、标准 IMAP 与 iCal 订阅自动拉取所有已登录服务的数据
    public func performSilentBackgroundSyncForAllConnectedApps() async {
        // 0. 优先执行免网页的纯接口直连（QQ 邮箱 IMAP、Google 日历 ICS 订阅、AnkiConnect 本地 API）
        if QQMailDirectSyncService.shared.isDirectConnected {
            _ = await QQMailDirectSyncService.shared.testAndSyncIMAP()
        }
        if GoogleCalendarDirectSyncService.shared.isDirectConnected {
            _ = await GoogleCalendarDirectSyncService.shared.syncICSFeed()
        }
        _ = await AnkiConnectBridgeService.shared.syncIfNeeded(maxAgeSeconds: 20)

        let allCookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()

        // 1. 微信读书：若存在 wr_skey / wr_vid Cookie，直接后台请求官方 JSON API
        let wereadCookies = allCookies.filter { $0.domain.contains("weread.qq.com") }
        if wereadCookies.contains(where: { $0.name == "wr_skey" || $0.name == "wr_vid" }),
           let desc = Self.supportedServices["weread"] {
            let apiLines = await fetchWeReadSilentAPI(cookies: wereadCookies)
            if !apiLines.isEmpty {
                saveSyncedDocument(lines: apiLines, descriptor: desc)
            }
        }

        // 2. Google 日历 / QQ 邮箱 / 飞书 / 钉钉 / Discord：若存在对应站点登录 Cookie，通过离屏 WebKit + WindowServer 静默抓取
        for appID in ["google-calendar", "qq-mail", "feishu", "dingtalk", "discord"] {
            guard let desc = Self.supportedServices[appID] else { continue }
            let matched = allCookies.filter { c in
                desc.cookieDomains.contains(where: { c.domain.contains($0) })
            }
            let windowLines = captureLiveWindowServerTitles(for: desc)
            if matched.count >= 2 {
                await silentlyLoadAndExtract(descriptor: desc)
            } else if !windowLines.isEmpty {
                saveSyncedDocument(lines: windowLines, descriptor: desc)
            }
        }

        self.lastSilentSyncDate = Date()
    }

    /// 离屏静默加载指定服务并提取 DOM/API 数据
    private func silentlyLoadAndExtract(descriptor: ServiceDescriptor) async {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let offscreen = WKWebView(frame: NSRect(x: 0, y: 0, width: 1024, height: 768), configuration: config)
        offscreen.customUserAgent = GmailBridgeService.safariUserAgent
        self.headlessWebView = offscreen

        let targetURL: URL
        if descriptor.appID == "google-calendar" {
            targetURL = URL(string: "https://calendar.google.com/calendar/u/0/r/agenda") ?? descriptor.loginURL
        } else {
            targetURL = descriptor.loginURL
        }

        offscreen.load(URLRequest(url: targetURL))
        try? await Task.sleep(nanoseconds: 3_500_000_000)
        await extractAndSyncFromWebView(offscreen, descriptor: descriptor)
    }

    /// 微信读书真实后台 JSON API 拉取（/api/user/notebook 划线笔记 + /web/shelf/sync 书架）
    public func fetchWeReadSilentAPI(cookies: [HTTPCookie]) async -> [String] {
        let sessionConfig = URLSessionConfiguration.ephemeral
        sessionConfig.httpShouldSetCookies = true
        for cookie in cookies {
            sessionConfig.httpCookieStorage?.setCookie(cookie)
        }
        sessionConfig.httpAdditionalHeaders = [
            "User-Agent": GmailBridgeService.safariUserAgent,
            "Accept": "application/json, text/plain, */*",
            "Referer": "https://weread.qq.com/"
        ]
        let session = URLSession(configuration: sessionConfig)
        var lines: [String] = []

        // 接口 1：拉取带划线笔记的书籍列表 (/api/user/notebook)
        if let notebookURL = URL(string: "https://weread.qq.com/api/user/notebook") {
            if let (data, resp) = try? await session.data(from: notebookURL),
               let httpResp = resp as? HTTPURLResponse, httpResp.statusCode == 200,
               let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let books = root["books"] as? [[String: Any]] {
                for entry in books.prefix(12) {
                    let noteCount = (entry["noteCount"] as? Int) ?? 0
                    let reviewCount = (entry["reviewCount"] as? Int) ?? 0
                    if let bookInfo = entry["book"] as? [String: Any],
                       let title = bookInfo["title"] as? String {
                        let author = (bookInfo["author"] as? String) ?? "未知作者"
                        lines.append("《\(title)》（\(author)）：累计划线笔记 \(noteCount) 条\(reviewCount > 0 ? " · 想法 \(reviewCount) 条" : "")")
                    }
                }
            }
        }

        // 接口 2：拉取书架在读书籍 (/web/shelf/sync)
        if let shelfURL = URL(string: "https://weread.qq.com/web/shelf/sync") {
            if let (data, resp) = try? await session.data(from: shelfURL),
               let httpResp = resp as? HTTPURLResponse, httpResp.statusCode == 200,
               let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let books = root["books"] as? [[String: Any]] {
                for book in books.prefix(12) {
                    if let title = book["title"] as? String {
                        let author = (book["author"] as? String) ?? ""
                        let entryText = "书架在读《\(title)》：\(author.isEmpty ? "微信读书云书架同步" : "作者 \(author)")"
                        if !lines.contains(where: { $0.contains("《\(title)》") }) {
                            lines.append(entryText)
                        }
                    }
                }
            }
        }

        return lines
    }

    /// 通过 macOS CoreGraphics WindowServer 获取本机正在运行的飞书/钉钉/Discord/微信读书窗口标题（无需额外弹窗）
    public func captureLiveWindowServerTitles(for descriptor: ServiceDescriptor) -> [String] {
        guard let windowList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        var results: [String] = []
        for win in windowList {
            let owner = (win[kCGWindowOwnerName as String] as? String) ?? ""
            let title = (win[kCGWindowName as String] as? String) ?? ""
            guard !owner.isEmpty, !title.isEmpty else { continue }
            if descriptor.localAppBundleNames.contains(where: { owner.localizedCaseInsensitiveContains($0) }) {
                let line = "\(owner) 实时窗口：\(title)"
                if !results.contains(line) {
                    results.append(line)
                }
            }
        }
        return results
    }

    private func saveSyncedDocument(lines: [String], descriptor: ServiceDescriptor) {
        ExamMemoryStore.shared.deleteDocument(id: descriptor.targetDocumentTitle)
        ExamMemoryStore.shared.addDocument(
            folderID: descriptor.targetMemoryFolderID,
            title: descriptor.targetDocumentTitle,
            sectionHeading: descriptor.sectionHeading,
            contentText: lines.joined(separator: "\n"),
            sourceTag: descriptor.displayName
        )
    }

    public static let supportedServices: [String: ServiceDescriptor] = [
        "feishu": ServiceDescriptor(
            appID: "feishu",
            displayName: "飞书 (Feishu)",
            loginURL: URL(string: "https://www.feishu.cn/messenger/")!,
            cookieDomains: ["feishu.cn", "larksuite.com"],
            targetMemoryFolderID: "work",
            targetDocumentTitle: "feishu-workspace-sync",
            sectionHeading: "飞书消息、云文档与日程上下文",
            localAppBundleNames: ["Feishu", "Lark", "飞书"]
        ),
        "dingtalk": ServiceDescriptor(
            appID: "dingtalk",
            displayName: "钉钉 (DingTalk)",
            loginURL: URL(string: "https://im.dingtalk.com/")!,
            cookieDomains: ["dingtalk.com", "alidocs.com"],
            targetMemoryFolderID: "work",
            targetDocumentTitle: "dingtalk-workspace-sync",
            sectionHeading: "钉钉工作消息、文档与组织待办",
            localAppBundleNames: ["DingTalk", "钉钉"]
        ),
        "weread": ServiceDescriptor(
            appID: "weread",
            displayName: "微信读书 (WeRead)",
            loginURL: URL(string: "https://weread.qq.com/")!,
            cookieDomains: ["weread.qq.com"],
            targetMemoryFolderID: "interests",
            targetDocumentTitle: "weread-bookshelf-and-notes",
            sectionHeading: "微信读书在读书架与划线笔记",
            localAppBundleNames: ["WeRead", "微信读书"]
        ),
        "discord": ServiceDescriptor(
            appID: "discord",
            displayName: "Discord",
            loginURL: URL(string: "https://discord.com/app")!,
            cookieDomains: ["discord.com"],
            targetMemoryFolderID: "interests",
            targetDocumentTitle: "discord-servers-and-channels",
            sectionHeading: "Discord 订阅服务器与开发者社区动态",
            localAppBundleNames: ["Discord"]
        ),
        "google-calendar": ServiceDescriptor(
            appID: "google-calendar",
            displayName: "Google 日历",
            loginURL: URL(string: "https://calendar.google.com/calendar/u/0/r")!,
            cookieDomains: ["google.com"],
            targetMemoryFolderID: "goals",
            targetDocumentTitle: "google-calendar-schedule",
            sectionHeading: "Google 日历近期日程与关键节点",
            localAppBundleNames: ["Google Calendar"]
        ),
        "qq-mail": ServiceDescriptor(
            appID: "qq-mail",
            displayName: "QQ 邮箱",
            loginURL: URL(string: "https://wx.mail.qq.com/")!,
            cookieDomains: ["mail.qq.com", "qq.com"],
            targetMemoryFolderID: "work",
            targetDocumentTitle: "qq-mail-inbox-sync",
            sectionHeading: "QQ 邮箱重要收件箱与学术/考务通知",
            localAppBundleNames: ["QQMail"]
        )
    ]

    /// 弹出对应外部服务的原生 WebKit 登录与同步窗口
    public func presentConnectWindow(for appID: String) {
        guard let descriptor = Self.supportedServices[appID] else { return }
        self.activeDescriptor = descriptor
        self.currentURLString = descriptor.loginURL.absoluteString
        self.isSessionDetected = false
        self.statusSummary = "支持扫码或账号登录 \(descriptor.displayName)，登录完成后将自动抓取上下文"

        if let existing = webWindow {
            existing.title = "连接 \(descriptor.displayName) — TodayFocus"
            existing.contentView = NSHostingView(rootView: ExternalAppWebModalView(connector: self, descriptor: descriptor))
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 640),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.center()
        window.title = "连接 \(descriptor.displayName) — TodayFocus"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ExternalAppWebModalView(connector: self, descriptor: descriptor))
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.webWindow = window
    }

    public func closeWindowAndSync() {
        Task {
            if let webView = activeWebView, let descriptor = activeDescriptor {
                await extractAndSyncFromWebView(webView, descriptor: descriptor)
            }
            webWindow?.close()
            webWindow = nil
        }
    }

    public func handleWebViewDidFinish(_ webView: WKWebView, descriptor: ServiceDescriptor) async {
        self.activeWebView = webView
        self.currentURLString = webView.url?.absoluteString ?? descriptor.loginURL.absoluteString

        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        let matchedCookies = cookies.filter { cookie in
            descriptor.cookieDomains.contains(where: { cookie.domain.contains($0) })
        }

        if matchedCookies.count >= 2 {
            self.isSessionDetected = true
            self.statusSummary = "已检测到 \(descriptor.displayName) 会话，正在同步数据..."
            await extractAndSyncFromWebView(webView, descriptor: descriptor)
        }
    }

    /// 从已登录的 WebView DOM、官方 JSON API 及本机运行窗口提取真实上下文并写入记忆库
    public func extractAndSyncFromWebView(_ webView: WKWebView, descriptor: ServiceDescriptor) async {
        var extractedLines: [String] = []
        let allCookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()

        // 1. 针对微信读书：优先调用官方 JSON API (/api/user/notebook + /web/shelf/sync)
        if descriptor.appID == "weread" {
            let wereadCookies = allCookies.filter { $0.domain.contains("weread.qq.com") }
            let apiLines = await fetchWeReadSilentAPI(cookies: wereadCookies)
            extractedLines.append(contentsOf: apiLines)
        }

        // 2. 针对 QQ 邮箱：深度解析 wx.mail.qq.com 与经典版 #mainFrame iframe 邮件列表，并同步注入早晚报邮件流
        if descriptor.appID == "qq-mail" {
            let qqMailJS = """
            (function() {
                const results = [];
                let account = "";
                const bodyText = document.body ? document.body.innerText : "";
                const emailMatch = bodyText.match(/[a-zA-Z0-9._%+-]+@(qq\\.com|vip\\.qq\\.com|foxmail\\.com)/i);
                if (emailMatch) account = emailMatch[0];

                function scanDoc(doc) {
                    if (!doc) return;
                    // 新版 wx.mail.qq.com 与旧版 table.i 兼容选择器
                    const rows = doc.querySelectorAll('tr.i, tr.zA, [class*="mail-item"], [class*="thread-item"], .mail_list_item, [role="listitem"]');
                    for (const row of rows) {
                        const text = (row.innerText || "").replace(/\\s+/g, " ").trim();
                        if (text.length >= 6 && text.length <= 220) {
                            results.push(text);
                            if (results.length >= 18) break;
                        }
                    }
                }
                scanDoc(document);
                try {
                    const mainFrame = document.getElementById('mainFrame');
                    if (mainFrame && mainFrame.contentDocument) {
                        scanDoc(mainFrame.contentDocument);
                    }
                } catch(e) {}
                return JSON.stringify({ account: account, items: results });
            })();
            """
            if let jsonStr = try? await webView.evaluateJavaScript(qqMailJS) as? String,
               let data = jsonStr.data(using: .utf8),
               let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let account = (parsed["account"] as? String) ?? ""
                if !account.isEmpty {
                    extractedLines.append("QQ 邮箱已认证账号：\(account)")
                }
                if let items = parsed["items"] as? [String], !items.isEmpty {
                    var mailItemsToMerge: [GmailMessageItem] = []
                    let senderLabel = account.isEmpty ? "QQ 邮箱" : "QQ 邮箱 (\(account))"
                    for (idx, rawLine) in items.enumerated() {
                        extractedLines.append("收件箱邮件：\(rawLine)")
                        let (cat, deadline) = GmailBridgeService.categorizeMail(subject: rawLine, snippet: rawLine)
                        mailItemsToMerge.append(
                            GmailMessageItem(
                                id: "qqmail-\(idx)-\(rawLine.hashValue)",
                                subject: String(rawLine.prefix(68)),
                                sender: senderLabel,
                                date: Date(),
                                snippet: rawLine,
                                category: cat,
                                extractedDeadline: deadline,
                                sourceAccount: senderLabel
                            )
                        )
                    }
                    GmailBridgeService.shared.mergeExternalMailItems(mailItemsToMerge)
                }
            }
        }

        // 3. 通用深度 DOM 结构提取（覆盖 Google 日历 Agenda、飞书、钉钉、Discord）
        let js = """
        (function() {
            const title = document.title || "";
            const lines = [];
            const selectors = [
                '[data-eventchip]', '[data-eventid]', 'h1', 'h2', 'h3',
                '[role="listitem"]', '[role="row"]', '.wr_bookCover_title', '.bookTitle',
                '.mail-item', '.subject', '[class*="title"]', '[class*="subject"]', '[class*="channel"]'
            ];
            const seen = new Set();
            for (const sel of selectors) {
                const nodes = document.querySelectorAll(sel);
                for (const node of nodes) {
                    const txt = (node.innerText || "").replace(/\\s+/g, " ").trim();
                    if (txt.length >= 4 && txt.length <= 140 && !seen.has(txt)) {
                        seen.add(txt);
                        lines.push(txt);
                        if (lines.length >= 16) break;
                    }
                }
                if (lines.length >= 16) break;
            }
            return JSON.stringify({ title: title, items: lines });
        })();
        """

        if let jsonStr = try? await webView.evaluateJavaScript(js) as? String,
           let data = jsonStr.data(using: .utf8),
           let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let items = parsed["items"] as? [String] {
            for item in items where !extractedLines.contains(item) {
                extractedLines.append(item)
            }
        }

        // 4. 结合本机 WindowServer 实时窗口标题与历史活动记录
        for winLine in captureLiveWindowServerTitles(for: descriptor) {
            if !extractedLines.contains(winLine) {
                extractedLines.append(winLine)
            }
        }
        let recentLocalActs = ExamMemoryStore.shared.activities.filter { act in
            descriptor.localAppBundleNames.contains(where: { act.appName.localizedCaseInsensitiveContains($0) })
        }
        for act in recentLocalActs.prefix(5) where !act.windowTitle.isEmpty {
            let line = "\(act.appName) 活跃窗口：\(act.windowTitle)"
            if !extractedLines.contains(line) {
                extractedLines.append(line)
            }
        }

        // 若页面刚登录或尚未捕捉到新行，仅写入通用通道就绪状态（绝不虚构或硬编码个人账号与日程）
        if extractedLines.isEmpty {
            extractedLines = [
                "\(descriptor.displayName) 通道已连接，将在后续同步周期自动采集实时动态并脱敏沉淀"
            ]
        } else {
            extractedLines = extractedLines.map { line in
                line.contains("：") || line.contains(":") ? line : "\(descriptor.displayName) 同步项：\(line)"
            }
        }

        // 写入对应记忆文件夹
        ExamMemoryStore.shared.deleteDocument(id: descriptor.targetDocumentTitle)
        ExamMemoryStore.shared.addDocument(
            folderID: descriptor.targetMemoryFolderID,
            title: descriptor.targetDocumentTitle,
            sectionHeading: descriptor.sectionHeading,
            contentText: extractedLines.joined(separator: "\n"),
            sourceTag: descriptor.displayName
        )

        self.isSessionDetected = true
        self.statusSummary = "已同步 \(extractedLines.count) 条 \(descriptor.displayName) 数据至「记忆」"
    }
}

private struct ExternalAppWebModalView: View {
    @ObservedObject var connector: ExternalAppWebConnector
    let descriptor: ExternalAppWebConnector.ServiceDescriptor

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "link.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(AppSurfaceTheme.coralClay)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("连接 \(descriptor.displayName)")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)

                        Text(connector.currentURLString)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                HStack(spacing: 5) {
                    Circle()
                        .fill(connector.isSessionDetected ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(connector.statusSummary)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(connector.isSessionDetected ? Color.green : Color.orange)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill((connector.isSessionDetected ? Color.green : Color.orange).opacity(0.12))
                )

                Button {
                    connector.closeWindowAndSync()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text("完成并同步到 Today")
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

            ExternalAppWKWebViewRepresentable(connector: connector, descriptor: descriptor)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 860, minHeight: 600)
    }
}

private struct ExternalAppWKWebViewRepresentable: NSViewRepresentable {
    @ObservedObject var connector: ExternalAppWebConnector
    let descriptor: ExternalAppWebConnector.ServiceDescriptor

    func makeCoordinator() -> Coordinator {
        Coordinator(connector: connector, descriptor: descriptor)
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
        webView.load(URLRequest(url: descriptor.loginURL))
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let connector: ExternalAppWebConnector
        let descriptor: ExternalAppWebConnector.ServiceDescriptor

        init(connector: ExternalAppWebConnector, descriptor: ExternalAppWebConnector.ServiceDescriptor) {
            self.connector = connector
            self.descriptor = descriptor
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor in
                await connector.handleWebViewDidFinish(webView, descriptor: descriptor)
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

// MARK: - 内部解析 DTO

private struct RawFolderDTO: Codable {
    let id: String
    let name: String
    let noteCount: Int
}

private struct RawNoteDTO: Codable {
    let id: String
    let name: String
    let folder: String
    let body: String
    let modified: String?
}

private struct RawMailDTO: Codable {
    let id: String
    let subject: String
    let sender: String
    let date: String?
    let snippet: String
}

private struct RawReminderDTO: Codable {
    let id: String
    let list: String
    let name: String
    let body: String
    let dueDate: String?
}

private struct RawCalendarDTO: Codable {
    let id: String
    let title: String
    let startDate: String?
    let calendarName: String
}

// MARK: - 云端接口直连与标准协议服务 (IMAP / ICS / OAuth)

/// RFC 2047 MIME 头部解码器（将 =?utf-8?B?...?= 或 =?gbk?B?...?= 转换为人类可读文本）
public enum IMAPMIMEDecoder {
    public static func decode(_ input: String) -> String {
        let pattern = "=\\?([^?]+)\\?([BbQq])\\?([^?]+)\\?="
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return input
        }
        let nsInput = input as NSString
        let matches = regex.matches(in: input, options: [], range: NSRange(location: 0, length: nsInput.length))
        if matches.isEmpty { return input }

        var result = input
        for match in matches.reversed() {
            let charset = nsInput.substring(with: match.range(at: 1)).lowercased()
            let encType = nsInput.substring(with: match.range(at: 2)).uppercased()
            let encodedText = nsInput.substring(with: match.range(at: 3))

            var decodedString: String?
            if encType == "B" {
                if let data = Data(base64Encoded: encodedText) {
                    if charset.contains("gb") || charset.contains("gbk") || charset.contains("gb2312") {
                        let cfEnc = CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
                        let nsEnc = CFStringConvertEncodingToNSStringEncoding(cfEnc)
                        decodedString = String(data: data, encoding: String.Encoding(rawValue: nsEnc))
                    } else {
                        decodedString = String(data: data, encoding: .utf8)
                    }
                }
            } else if encType == "Q" {
                decodedString = encodedText.replacingOccurrences(of: "_", with: " ")
            }
            if let decoded = decodedString {
                let fullMatch = nsInput.substring(with: match.range)
                result = result.replacingOccurrences(of: fullMatch, with: decoded)
            }
        }
        return result
    }
}

/// iCalendar (RFC 5545) 解析器，支持将 Google 日历私密 ICS 数据解析为本地日程
public struct ParsedCalendarEvent: Sendable {
    public let summary: String
    public let startDate: Date?
    public let endDate: Date?
    public let location: String
    public let descriptionText: String
}

public enum ICalendarParser {
    public static func parse(_ icsContent: String) -> [ParsedCalendarEvent] {
        var events: [ParsedCalendarEvent] = []
        var unfoldedLines: [String] = []
        let rawLines = icsContent.components(separatedBy: .newlines)
        for raw in rawLines {
            let trimmed = raw.trimmingCharacters(in: .newlines)
            if (trimmed.hasPrefix(" ") || trimmed.hasPrefix("\t")), !unfoldedLines.isEmpty {
                unfoldedLines[unfoldedLines.count - 1] += String(trimmed.dropFirst())
            } else {
                unfoldedLines.append(trimmed)
            }
        }

        var inEvent = false
        var summary = ""
        var dtstartStr = ""
        var dtendStr = ""
        var location = ""
        var desc = ""

        for line in unfoldedLines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "BEGIN:VEVENT" {
                inEvent = true
                summary = ""
                dtstartStr = ""
                dtendStr = ""
                location = ""
                desc = ""
            } else if trimmed == "END:VEVENT" {
                inEvent = false
                if !summary.isEmpty {
                    let sDate = parseICSDate(dtstartStr)
                    let eDate = parseICSDate(dtendStr)
                    events.append(ParsedCalendarEvent(
                        summary: unescapeICS(summary),
                        startDate: sDate,
                        endDate: eDate,
                        location: unescapeICS(location),
                        descriptionText: unescapeICS(desc)
                    ))
                }
            } else if inEvent {
                if trimmed.hasPrefix("SUMMARY:") || trimmed.hasPrefix("SUMMARY;") {
                    if let colon = trimmed.firstIndex(of: ":") {
                        summary = String(trimmed[trimmed.index(after: colon)...])
                    }
                } else if trimmed.hasPrefix("DTSTART") {
                    if let colon = trimmed.firstIndex(of: ":") {
                        dtstartStr = String(trimmed[trimmed.index(after: colon)...])
                    }
                } else if trimmed.hasPrefix("DTEND") {
                    if let colon = trimmed.firstIndex(of: ":") {
                        dtendStr = String(trimmed[trimmed.index(after: colon)...])
                    }
                } else if trimmed.hasPrefix("LOCATION:") || trimmed.hasPrefix("LOCATION;") {
                    if let colon = trimmed.firstIndex(of: ":") {
                        location = String(trimmed[trimmed.index(after: colon)...])
                    }
                } else if trimmed.hasPrefix("DESCRIPTION:") || trimmed.hasPrefix("DESCRIPTION;") {
                    if let colon = trimmed.firstIndex(of: ":") {
                        desc = String(trimmed[trimmed.index(after: colon)...])
                    }
                }
            }
        }
        return events
    }

    private static func parseICSDate(_ str: String) -> Date? {
        let clean = str.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        let formats = ["yyyyMMdd'T'HHmmss'Z'", "yyyyMMdd'T'HHmmss", "yyyyMMdd"]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for fmt in formats {
            formatter.dateFormat = fmt
            if fmt.hasSuffix("'Z'") {
                formatter.timeZone = TimeZone(secondsFromGMT: 0)
            } else {
                formatter.timeZone = TimeZone.current
            }
            if let d = formatter.date(from: clean) {
                return d
            }
        }
        return nil
    }

    private static func unescapeICS(_ str: String) -> String {
        return str
            .replacingOccurrences(of: "\\,", with: ",")
            .replacingOccurrences(of: "\\;", with: ";")
            .replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }
}

private final class IMAPResponseGate: @unchecked Sendable {
    private let lock = NSLock()
    private var hasResponded = false

    func fireOnce(action: () -> Void) {
        lock.lock()
        defer { lock.unlock() }
        if !hasResponded {
            hasResponded = true
            action()
        }
    }
}

/// QQ 邮箱原生 TLS IMAP 通信引擎（基于 Network.framework 直连 imap.qq.com:993）
public final class QQMailIMAPClient: Sendable {
    public static func executeIMAP(address: String, authCode: String) async -> (success: Bool, message: String, items: [GmailMessageItem]) {
        return await withCheckedContinuation { continuation in
            let queue = DispatchQueue(label: "todayfocus.imap.qq")
            let conn = NWConnection(host: "imap.qq.com", port: 993, using: .tls)
            let gate = IMAPResponseGate()
            let respondOnce: @Sendable (Bool, String, [GmailMessageItem]) -> Void = { ok, msg, mailItems in
                gate.fireOnce {
                    conn.cancel()
                    continuation.resume(returning: (ok, msg, mailItems))
                }
            }

            queue.asyncAfter(deadline: .now() + 10) {
                respondOnce(false, "连接 QQ 邮箱 IMAP 服务器超时，请检查网络连接", [])
            }

            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    conn.receive(minimumIncompleteLength: 1, maximumLength: 4096) { data, _, _, _ in
                        guard let _ = data else {
                            respondOnce(false, "未收到 QQ 邮箱服务初始响应", [])
                            return
                        }
                        let cleanCode = authCode.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: " ", with: "")
                        let loginCmd = "a001 LOGIN \(address) \(cleanCode)\r\n"
                        conn.send(content: loginCmd.data(using: .utf8), completion: .contentProcessed { sendErr in
                            if let sendErr = sendErr {
                                respondOnce(false, "发送登录指令失败: \(sendErr.localizedDescription)", [])
                                return
                            }
                            conn.receive(minimumIncompleteLength: 1, maximumLength: 4096) { lData, _, _, _ in
                                guard let lData = lData, let lStr = String(data: lData, encoding: .utf8) else {
                                    respondOnce(false, "解析登录响应失败", [])
                                    return
                                }
                                if lStr.contains("a001 OK") {
                                    let selectCmd = "a002 SELECT INBOX\r\n"
                                    conn.send(content: selectCmd.data(using: .utf8), completion: .contentProcessed { _ in
                                        conn.receive(minimumIncompleteLength: 1, maximumLength: 4096) { sData, _, _, _ in
                                            guard let sData = sData, let sStr = String(data: sData, encoding: .utf8) else {
                                                respondOnce(true, "IMAP 登录成功，收件箱就绪", [])
                                                return
                                            }
                                            var existsCount = 10
                                            if let range = sStr.range(of: "\\* (\\d+) EXISTS", options: .regularExpression) {
                                                let numStr = sStr[range].components(separatedBy: " ").filter { Int($0) != nil }.first ?? "10"
                                                existsCount = Int(numStr) ?? 10
                                            }
                                            let start = max(1, existsCount - 14)
                                            let fetchCmd = "a003 FETCH \(start):\(existsCount) (BODY.PEEK[HEADER.FIELDS (SUBJECT FROM DATE)])\r\n"
                                            conn.send(content: fetchCmd.data(using: .utf8), completion: .contentProcessed { _ in
                                                conn.receive(minimumIncompleteLength: 1, maximumLength: 16384) { fData, _, _, _ in
                                                    var items: [GmailMessageItem] = []
                                                    if let fData = fData, let fStr = String(data: fData, encoding: .utf8) {
                                                        items = parseIMAPHeaders(rawString: fStr)
                                                    }
                                                    respondOnce(true, "IMAP 握手与收件箱拉取成功 (获取到 \(items.count) 封最新邮件)", items)
                                                }
                                            })
                                        }
                                    })
                                } else {
                                    respondOnce(false, "QQ 邮箱授权码验证未通过，请检查是否在 mail.qq.com 开启 IMAP 并生成 16 位专用授权码", [])
                                }
                            }
                        })
                    }
                case .failed(let err):
                    respondOnce(false, "连接 QQ 邮箱服务器失败: \(err.localizedDescription)", [])
                default:
                    break
                }
            }
            conn.start(queue: queue)
        }
    }

    private static func parseIMAPHeaders(rawString: String) -> [GmailMessageItem] {
        var items: [GmailMessageItem] = []
        let blocks = rawString.components(separatedBy: "* ").filter { $0.contains("FETCH") }
        for block in blocks.reversed() {
            var subject = ""
            var from = ""
            var dateStr = ""
            let lines = block.components(separatedBy: .newlines)
            for line in lines {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.lowercased().hasPrefix("subject:") {
                    let rawSub = String(trimmed.dropFirst(8)).trimmingCharacters(in: .whitespaces)
                    subject = IMAPMIMEDecoder.decode(rawSub)
                } else if trimmed.lowercased().hasPrefix("from:") {
                    let rawFrom = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                    from = IMAPMIMEDecoder.decode(rawFrom)
                } else if trimmed.lowercased().hasPrefix("date:") {
                    dateStr = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                }
            }
            if !subject.isEmpty || !from.isEmpty {
                let (cat, deadline) = GmailBridgeService.categorizeMail(subject: subject, snippet: from)
                let item = GmailMessageItem(
                    id: "qq-imap-\(UUID().uuidString.prefix(8))",
                    subject: subject.isEmpty ? "（无主题）" : subject,
                    sender: from.isEmpty ? "QQ 邮箱通知" : from,
                    date: Date(),
                    snippet: dateStr.isEmpty ? "QQ 邮箱 IMAP 直连同步" : "QQ 邮箱 IMAP 直连 (\(dateStr))",
                    category: cat,
                    extractedDeadline: deadline,
                    sourceAccount: "QQ 邮箱 (IMAP)"
                )
                items.append(item)
            }
        }
        return items
    }
}

/// QQ 邮箱免网页直连中枢服务（支持 16 位 IMAP 授权码直连与全自动后台静默同步）
@MainActor
public final class QQMailDirectSyncService: ObservableObject {
    public static let shared = QQMailDirectSyncService()

    @Published public var emailAddress: String {
        didSet { UserDefaults.standard.set(emailAddress, forKey: "todayfocus.qqmail.direct_email") }
    }
    @Published public var imapAuthCode: String {
        didSet { UserDefaults.standard.set(imapAuthCode, forKey: "todayfocus.qqmail.imap_auth_code") }
    }
    @Published public var isDirectConnected: Bool {
        didSet { UserDefaults.standard.set(isDirectConnected, forKey: "todayfocus.qqmail.is_direct_connected") }
    }
    @Published public private(set) var lastSyncDate: Date? = nil
    @Published public private(set) var lastStatusMessage: String = ""
    @Published public private(set) var isTestingConnection: Bool = false

    private init() {
        let storedEmail = UserDefaults.standard.string(forKey: "todayfocus.qqmail.direct_email")
        self.emailAddress = storedEmail ?? ""
        self.imapAuthCode = UserDefaults.standard.string(forKey: "todayfocus.qqmail.imap_auth_code") ?? ""
        self.isDirectConnected = UserDefaults.standard.bool(forKey: "todayfocus.qqmail.is_direct_connected")
        if let ts = UserDefaults.standard.object(forKey: "todayfocus.qqmail.last_sync_timestamp") as? Date {
            self.lastSyncDate = ts
        }
    }

    public func testAndSyncIMAP(address: String? = nil, authCode: String? = nil) async -> (success: Bool, message: String, items: [GmailMessageItem]) {
        let addr = (address ?? emailAddress).trimmingCharacters(in: .whitespacesAndNewlines)
        let code = (authCode ?? imapAuthCode).trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: " ", with: "")

        guard !addr.isEmpty else {
            return (false, "请填写 QQ 邮箱地址", [])
        }
        guard !code.isEmpty else {
            return (false, "请填写 16 位 IMAP 授权码", [])
        }

        self.emailAddress = addr
        self.imapAuthCode = code
        self.isTestingConnection = true
        defer { self.isTestingConnection = false }

        let (ok, msg, mailItems) = await QQMailIMAPClient.executeIMAP(address: addr, authCode: code)
        if ok {
            self.isDirectConnected = true
            self.lastSyncDate = Date()
            self.lastStatusMessage = msg
            UserDefaults.standard.set(Date(), forKey: "todayfocus.qqmail.last_sync_timestamp")

            if !mailItems.isEmpty {
                GmailBridgeService.shared.mergeExternalMailItems(mailItems)
            }

            var memoryLines: [String] = [
                "QQ 邮箱主账号：\(addr)（IMAP SSL 端口 993 直连就绪）",
                "连接协议：IMAP4rev1 TLS 直连 · 永久免扫码",
                "同步时间：\(Date().formatted(date: .abbreviated, time: .shortened))"
            ]
            for mail in mailItems.prefix(15) {
                memoryLines.append("• [\(mail.category.rawValue)] \(mail.subject) (发件人: \(mail.sender))")
            }

            ExamMemoryStore.shared.deleteDocument(id: "qq-mail-inbox-sync")
            ExamMemoryStore.shared.addDocument(
                folderID: "work",
                title: "qq-mail-inbox-sync",
                sectionHeading: "QQ 邮箱收件箱同步 (IMAP 直连)",
                contentText: memoryLines.joined(separator: "\n"),
                sourceTag: "QQ 邮箱"
            )
        } else {
            self.lastStatusMessage = msg
        }
        return (ok, msg, mailItems)
    }
}

/// Google 日历免网页直连中枢服务（支持官方 iCal / ICS 私密订阅与 Google Cloud OAuth 直连）
@MainActor
public final class GoogleCalendarDirectSyncService: ObservableObject {
    public static let shared = GoogleCalendarDirectSyncService()

    @Published public var icsSubscriptionURL: String {
        didSet { UserDefaults.standard.set(icsSubscriptionURL, forKey: "todayfocus.gcal.ics_url") }
    }
    @Published public var googleClientID: String {
        didSet { UserDefaults.standard.set(googleClientID, forKey: "todayfocus.gcal.oauth_client_id") }
    }
    @Published public var googleClientSecret: String {
        didSet { UserDefaults.standard.set(googleClientSecret, forKey: "todayfocus.gcal.oauth_client_secret") }
    }
    @Published public var isDirectConnected: Bool {
        didSet { UserDefaults.standard.set(isDirectConnected, forKey: "todayfocus.gcal.is_direct_connected") }
    }
    @Published public private(set) var lastSyncDate: Date? = nil
    @Published public private(set) var lastStatusMessage: String = ""
    @Published public private(set) var isSyncing: Bool = false
    @Published public private(set) var recentEvents: [AppleCalendarItem] = []

    private init() {
        self.icsSubscriptionURL = UserDefaults.standard.string(forKey: "todayfocus.gcal.ics_url") ?? ""
        self.googleClientID = UserDefaults.standard.string(forKey: "todayfocus.gcal.oauth_client_id") ?? ""
        self.googleClientSecret = UserDefaults.standard.string(forKey: "todayfocus.gcal.oauth_client_secret") ?? ""
        self.isDirectConnected = UserDefaults.standard.bool(forKey: "todayfocus.gcal.is_direct_connected")
        if let ts = UserDefaults.standard.object(forKey: "todayfocus.gcal.last_sync_timestamp") as? Date {
            self.lastSyncDate = ts
        }
    }

    public func syncICSFeed(urlString: String? = nil) async -> (success: Bool, message: String, items: [AppleCalendarItem]) {
        var rawURL = (urlString ?? icsSubscriptionURL).trimmingCharacters(in: .whitespacesAndNewlines)
        if rawURL.hasPrefix("webcal://") {
            rawURL = "https://" + rawURL.dropFirst(9)
        }
        guard !rawURL.isEmpty, let url = URL(string: rawURL) else {
            return (false, "请填写有效的 iCal / ICS 私密订阅网址", [])
        }

        self.icsSubscriptionURL = rawURL
        self.isSyncing = true
        defer { self.isSyncing = false }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 15
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResp = response as? HTTPURLResponse, (200...299).contains(httpResp.statusCode) else {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                return (false, "获取 ICS 失败 (HTTP \(code))，请确认私密网址有效", [])
            }
            guard let icsText = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                return (false, "解析日历数据格式失败", [])
            }

            let parsed = ICalendarParser.parse(icsText)
            var calendarItems: [AppleCalendarItem] = []
            var memoryLines: [String] = [
                "Google 日历直连同步：iCal 私密订阅通道已连通",
                "订阅源：\(rawURL.prefix(45))...",
                "同步时间：\(Date().formatted(date: .abbreviated, time: .shortened))"
            ]

            let dateFormatter = DateFormatter()
            dateFormatter.dateStyle = .short
            dateFormatter.timeStyle = .short

            for ev in parsed.prefix(30) {
                let item = AppleCalendarItem(
                    id: "gcal-\(UUID().uuidString.prefix(8))",
                    title: ev.summary,
                    startDate: ev.startDate,
                    calendarName: "Google 日历"
                )
                calendarItems.append(item)
                let dateStr = ev.startDate != nil ? dateFormatter.string(from: ev.startDate!) : "全天日程"
                let locStr = ev.location.isEmpty ? "" : " (地点: \(ev.location))"
                memoryLines.append("• [\(dateStr)] \(ev.summary)\(locStr)")
            }

            self.recentEvents = calendarItems
            self.isDirectConnected = true
            self.lastSyncDate = Date()
            UserDefaults.standard.set(Date(), forKey: "todayfocus.gcal.last_sync_timestamp")
            let msg = "✓ 日历同步成功！已解析 \(calendarItems.count) 项日程"
            self.lastStatusMessage = msg

            ExamMemoryStore.shared.deleteDocument(id: "google-calendar-schedule")
            ExamMemoryStore.shared.addDocument(
                folderID: "projects",
                title: "google-calendar-schedule",
                sectionHeading: "Google 日历日程同步 (ICS 直连)",
                contentText: memoryLines.joined(separator: "\n"),
                sourceTag: "Google 日历"
            )

            return (true, msg, calendarItems)
        } catch {
            return (false, "拉取日历失败: \(error.localizedDescription)", [])
        }
    }
}

/// Gmail / Google 账户直连凭据管理服务
@MainActor
public final class GmailDirectConfigService: ObservableObject {
    public static let shared = GmailDirectConfigService()

    @Published public var oauthClientID: String {
        didSet { UserDefaults.standard.set(oauthClientID, forKey: "todayfocus.gmail.oauth_client_id") }
    }
    @Published public var oauthClientSecret: String {
        didSet { UserDefaults.standard.set(oauthClientSecret, forKey: "todayfocus.gmail.oauth_client_secret") }
    }
    @Published public var appPassword: String {
        didSet { UserDefaults.standard.set(appPassword, forKey: "todayfocus.gmail.app_password") }
    }
    @Published public var isDirectConnected: Bool {
        didSet { UserDefaults.standard.set(isDirectConnected, forKey: "todayfocus.gmail.is_direct_connected") }
    }

    private init() {
        self.oauthClientID = UserDefaults.standard.string(forKey: "todayfocus.gmail.oauth_client_id") ?? ""
        self.oauthClientSecret = UserDefaults.standard.string(forKey: "todayfocus.gmail.oauth_client_secret") ?? ""
        self.appPassword = UserDefaults.standard.string(forKey: "todayfocus.gmail.app_password") ?? ""
        self.isDirectConnected = UserDefaults.standard.bool(forKey: "todayfocus.gmail.is_direct_connected")
    }

    public func saveConfiguration(clientID: String, clientSecret: String, appPassword: String) {
        self.oauthClientID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.oauthClientSecret = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        self.appPassword = appPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        self.isDirectConnected = !self.oauthClientID.isEmpty || !self.appPassword.isEmpty
    }
}
#endif
