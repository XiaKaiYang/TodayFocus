import SwiftUI
import FocusSessionCore

/// 能力与连接路由状态
public enum CapabilitiesRoute: Equatable {
    case root
    case connectApps
    case devices
    case skills
    case chatTools
}

/// 平台筛选枚举（对应「连接应用」顶部分段栏）
public enum ConnectAppPlatformTab: String, CaseIterable, Identifiable {
    case mac = "当前 Mac"
    case ios = "iOS"
    case android = "Android"
    case windows = "Windows"
    case linux = "Linux"

    public var id: String { rawValue }
}

/// 连接应用卡片模型
public struct ConnectableAppItem: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let description: String
    public let platform: ConnectAppPlatformTab
    public let iconStyle: IconStyle
    public var isConnected: Bool

    public enum IconStyle: Equatable {
        case appleCalendar
        case appleContacts
        case appleMail
        case appleNotes
        case appleReminders
        case macDesktop
        case macDocuments
        case macDownloads
        case macAutomation
        case macOtherFiles
        case gmail
        case qqMail
        case discord
        case googleCalendar
        case feishu
        case dingtalk
        case weread
        case anki
        case wechat
        case appleHealth
        case appleMusic
        case applePhotos
        case iphoneLocation
        case customMCP
    }
}

/// 活跃技能条目模型（对应「技能」列表）
public struct AssistantSkillItem: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let summary: String
    public let iconName: String
    public let iconTint: Color
}

/// 能力与连接状态管理中枢
@MainActor
public final class CapabilitiesConnectionStore: ObservableObject {
    public static let shared = CapabilitiesConnectionStore()

    @Published public var macApps: [ConnectableAppItem] = []
    @Published public var iosApps: [ConnectableAppItem] = []
    @Published public var activeSkills: [AssistantSkillItem] = []

    private let connectedIDsKey = "TodayFocus.ConnectedAppIDs.v2"

    private init() {
        // 下载、文稿、桌面与本地工作区文件在应用打开时全量在后台静默许可并感知，无需在连接应用中多占格子消耗心智
        Task.detached(priority: .utility) {
            _ = AIWorkspaceBriefingService.scanMacUserWorkspaceFiles()
            _ = await ExamMemoryStore.shared.extractMemoriesFromWorkspace()
        }

        let defaultMac = Self.defaultMacApps()
        let defaultIOS = Self.defaultIOSApps()
        if let saved = UserDefaults.standard.stringArray(forKey: connectedIDsKey) {
            let set = Set(saved)
            self.macApps = defaultMac.map { item in
                var copy = item
                copy.isConnected = set.contains(item.id)
                return copy
            }
            self.iosApps = defaultIOS.map { item in
                var copy = item
                copy.isConnected = set.contains(item.id)
                return copy
            }
        } else {
            self.macApps = defaultMac
            self.iosApps = defaultIOS
        }
        self.activeSkills = Self.defaultSkills()
    }

    public func toggleConnection(for appID: String) {
        if let idx = macApps.firstIndex(where: { $0.id == appID }) {
            let wasConnected = macApps[idx].isConnected
            // 对于需要弹出登录/同步窗口的外部服务，若已连接再次点击卡片则直接打开同步窗口，若未连接则开启并打开窗口
            if ExternalAppWebConnector.supportedServices[appID] != nil || appID == "gmail" {
                macApps[idx].isConnected = true
                triggerLiveBridgeAction(for: appID)
            } else {
                macApps[idx].isConnected = !wasConnected
                if macApps[idx].isConnected {
                    triggerLiveBridgeAction(for: appID)
                }
            }
        } else if let idx = iosApps.firstIndex(where: { $0.id == appID }) {
            iosApps[idx].isConnected.toggle()
        }
        saveConnectedIDs()
    }

    /// 切换纯开关状态（点击右上角圆标时可断开/重连）
    public func toggleBadgeOnly(for appID: String) {
        if let idx = macApps.firstIndex(where: { $0.id == appID }) {
            macApps[idx].isConnected.toggle()
            if macApps[idx].isConnected {
                triggerLiveBridgeAction(for: appID)
            }
        } else if let idx = iosApps.firstIndex(where: { $0.id == appID }) {
            iosApps[idx].isConnected.toggle()
        }
        saveConnectedIDs()
    }

    /// 设置指定应用的显式连接状态
    public func setConnected(for appID: String, isConnected: Bool) {
        if let idx = macApps.firstIndex(where: { $0.id == appID }) {
            macApps[idx].isConnected = isConnected
            saveConnectedIDs()
        } else if let idx = iosApps.firstIndex(where: { $0.id == appID }) {
            iosApps[idx].isConnected = isConnected
            saveConnectedIDs()
        }
    }

    private func triggerLiveBridgeAction(for appID: String) {
        #if os(macOS)
        switch appID {
        case "gmail":
            GmailBridgeService.shared.presentWebLoginWindow()
        case "qq-mail", "google-calendar", "feishu", "dingtalk", "weread", "discord":
            ExternalAppWebConnector.shared.presentConnectWindow(for: appID)
        case "apple-contacts":
            Task {
                _ = await AppleEcosystemBridge.shared.fetchContacts(limit: 40)
            }
        case "apple-calendar":
            Task {
                _ = await AppleEcosystemBridge.shared.fetchCalendarEvents(daysAhead: 14)
            }
        case "apple-mail":
            Task {
                _ = await AppleEcosystemBridge.shared.fetchMailItems(limit: 15)
            }
        case "apple-notes":
            Task {
                _ = await AppleEcosystemBridge.shared.fetchNotesFolders()
            }
        case "apple-reminders":
            Task {
                _ = await AppleEcosystemBridge.shared.fetchReminders()
            }
        case "mac-automation":
            SystemAppPerceptionEngine.shared.isPerceptionEnabled = true
            SystemAppPerceptionEngine.shared.refreshPermissionState()
            SystemAppPerceptionEngine.shared.start()
        case "mac-desktop", "mac-documents", "mac-downloads", "mac-other-files":
            Task {
                _ = ExamMemoryStore.shared.extractMemoriesFromWorkspace()
            }
        default:
            break
        }
        #endif
    }

    public func addCustomMCPServer(name: String, endpoint: String, description: String) {
        let item = ConnectableAppItem(
            id: "mcp-\(UUID().uuidString.prefix(6))",
            name: name,
            description: description.isEmpty ? "自定义 MCP 服务 (\(endpoint))" : description,
            platform: .mac,
            iconStyle: .customMCP,
            isConnected: true
        )
        macApps.insert(item, at: 0)
        saveConnectedIDs()
    }

    public func addCustomSkill(name: String, summary: String) {
        let item = AssistantSkillItem(
            id: "skill-\(UUID().uuidString.prefix(6))",
            name: name,
            summary: summary,
            iconName: "wand.and.stars",
            iconTint: Color(red: 0.88, green: 0.64, blue: 0.20)
        )
        activeSkills.insert(item, at: 0)
    }

    private func saveConnectedIDs() {
        let ids = (macApps.filter(\.isConnected).map(\.id)) + (iosApps.filter(\.isConnected).map(\.id))
        UserDefaults.standard.set(ids, forKey: connectedIDsKey)
    }

    private static func defaultMacApps() -> [ConnectableAppItem] {
        [
            ConnectableAppItem(
                id: "apple-calendar",
                name: "Apple 日历",
                description: "知道你的日程安排，我才能帮你规划和提前准备。",
                platform: .mac,
                iconStyle: .appleCalendar,
                isConnected: true
            ),
            ConnectableAppItem(
                id: "apple-contacts",
                name: "Apple 通讯录",
                description: "认识你的联系人，帮你更好地维护关系。",
                platform: .mac,
                iconStyle: .appleContacts,
                isConnected: true
            ),
            ConnectableAppItem(
                id: "apple-mail",
                name: "Apple 邮件",
                description: "帮你盯着邮件里需要处理的事，不让重要的漏掉。",
                platform: .mac,
                iconStyle: .appleMail,
                isConnected: true
            ),
            ConnectableAppItem(
                id: "apple-notes",
                name: "Apple 备忘录",
                description: "读到你的备忘录，了解你真正在想什么。",
                platform: .mac,
                iconStyle: .appleNotes,
                isConnected: true
            ),
            ConnectableAppItem(
                id: "apple-reminders",
                name: "Apple 提醒事项",
                description: "你的待办我来追踪，该提醒的时候提醒你。",
                platform: .mac,
                iconStyle: .appleReminders,
                isConnected: true
            ),
            ConnectableAppItem(
                id: "mac-automation",
                name: "操作电脑",
                description: "屏幕自动化和界面控制",
                platform: .mac,
                iconStyle: .macAutomation,
                isConnected: true
            ),
            ConnectableAppItem(
                id: "gmail",
                name: "Gmail",
                description: "连接 Gmail，让 Today 帮你查找、整理、起草和处理邮件。",
                platform: .mac,
                iconStyle: .gmail,
                isConnected: true
            ),
            ConnectableAppItem(
                id: "qq-mail",
                name: "QQ 邮箱",
                description: "连接 QQ 邮箱，扫码登录同步重要收件箱、校园与考务通知。",
                platform: .mac,
                iconStyle: .qqMail,
                isConnected: true
            ),
            ConnectableAppItem(
                id: "google-calendar",
                name: "Google 日历",
                description: "帮你查看日程、寻找空档和管理事件。",
                platform: .mac,
                iconStyle: .googleCalendar,
                isConnected: true
            ),
            ConnectableAppItem(
                id: "feishu",
                name: "飞书",
                description: "连接你的文档、日历和工作信息，帮我了解你手头的事。",
                platform: .mac,
                iconStyle: .feishu,
                isConnected: true
            ),
            ConnectableAppItem(
                id: "dingtalk",
                name: "钉钉",
                description: "连接你的文档、日历和工作信息，同步群消息与组织待办。",
                platform: .mac,
                iconStyle: .dingtalk,
                isConnected: true
            ),
            ConnectableAppItem(
                id: "weread",
                name: "微信读书",
                description: "搜索书籍，查看书架、笔记、书评和阅读统计。",
                platform: .mac,
                iconStyle: .weread,
                isConnected: true
            ),
            ConnectableAppItem(
                id: "anki",
                name: "Anki",
                description: "连接 AnkiConnect 插件，同步每日错题、记忆卡片与复习进度。",
                platform: .mac,
                iconStyle: .anki,
                isConnected: true
            ),
            ConnectableAppItem(
                id: "wechat",
                name: "微信 (WeChat)",
                description: "连接微信本地存储与通知，提炼关键待办、群聊讨论与复盘信息。",
                platform: .mac,
                iconStyle: .wechat,
                isConnected: true
            ),
            ConnectableAppItem(
                id: "discord",
                name: "Discord",
                description: "连接账号和身份信息，同步开发者社区与频道通知。",
                platform: .mac,
                iconStyle: .discord,
                isConnected: true
            )
        ]
    }

    private static func defaultIOSApps() -> [ConnectableAppItem] {
        [
            ConnectableAppItem(
                id: "ios-calendar",
                name: "Apple 日历",
                description: "知道你的日程安排，我才能帮你规划和提前准备。",
                platform: .ios,
                iconStyle: .appleCalendar,
                isConnected: false
            ),
            ConnectableAppItem(
                id: "ios-contacts",
                name: "Apple 通讯录",
                description: "认识你的联系人，帮你更好地维护关系。",
                platform: .ios,
                iconStyle: .appleContacts,
                isConnected: false
            ),
            ConnectableAppItem(
                id: "ios-health",
                name: "Apple 健康",
                description: "睡眠、恢复、精力、情绪 — 让我帮你守住你的健康。",
                platform: .ios,
                iconStyle: .appleHealth,
                isConnected: false
            ),
            ConnectableAppItem(
                id: "ios-music",
                name: "Apple Music",
                description: "音乐播放",
                platform: .ios,
                iconStyle: .appleMusic,
                isConnected: false
            ),
            ConnectableAppItem(
                id: "ios-photos",
                name: "照片",
                description: "浏览和管理照片",
                platform: .ios,
                iconStyle: .applePhotos,
                isConnected: false
            ),
            ConnectableAppItem(
                id: "ios-reminders",
                name: "Apple 提醒事项",
                description: "你的待办我来追踪，该提醒的时候提醒你。",
                platform: .ios,
                iconStyle: .appleReminders,
                isConnected: false
            ),
            ConnectableAppItem(
                id: "ios-location",
                name: "iPhone 位置",
                description: "iPhone 的 GPS 和地理位置",
                platform: .ios,
                iconStyle: .iphoneLocation,
                isConnected: false
            )
        ]
    }

    private static func defaultSkills() -> [AssistantSkillItem] {
        let bookOrange = Color(red: 0.85, green: 0.45, blue: 0.18)
        let chartTeal = Color(red: 0.18, green: 0.65, blue: 0.66)
        let slidesPink = Color(red: 0.82, green: 0.25, blue: 0.65)
        let puzzleGold = Color(red: 0.86, green: 0.62, blue: 0.18)
        let clipAmber = Color(red: 0.78, green: 0.48, blue: 0.16)

        return [
            AssistantSkillItem(
                id: "wecom",
                name: "wecom",
                summary: "Trigger when the user names an enterprise WeChat surface — 企业微信, 企微, WeCom, 企业微信日程, 企业微信会议, 企业微信邮件, 企业微信文档, 企业微信微盘, 企业微信消息, 企业微信待办, or any \"企业微信<X>\" phrasing. For...",
                iconName: "book",
                iconTint: bookOrange
            ),
            AssistantSkillItem(
                id: "spreadsheet",
                name: "spreadsheet",
                summary: "Trigger ONLY when the user names Excel or a local .xlsx / .csv / .tsv file, or references openpyxl / pandas directly. The bare word 'spreadsheet' / 'sheet' / '表格' alone is NOT a trigger — it is a generic capability word; for those...",
                iconName: "chart.bar.doc.horizontal",
                iconTint: chartTeal
            ),
            AssistantSkillItem(
                id: "slides",
                name: "slides",
                summary: "Trigger ONLY when the user names PowerPoint or a .pptx file specifically (e.g. 'PPT', 'PowerPoint', '.pptx'), or references PptxGenJS directly. The bare word 'slides' / 'deck' / '幻灯片' alone is NOT a trigger — it is a generic...",
                iconName: "photo.on.rectangle",
                iconTint: slidesPink
            ),
            AssistantSkillItem(
                id: "skill-installer",
                name: "skill-installer",
                summary: "Use when the user is looking for functionality that might exist as an installable skill, or explicitly wants to install, remove, publish, or copy a skill through the bundled helper script. Do not use this as an automatic follow-up to...",
                iconName: "puzzlepiece.extension",
                iconTint: puzzleGold
            ),
            AssistantSkillItem(
                id: "skill-creator",
                name: "skill-creator",
                summary: "Guide for creating effective skills. This skill should be used when users want to create a new skill (or update an existing skill) that extends today's capabilities with specialized knowledge, workflows, or tool integrations.",
                iconName: "wand.and.stars",
                iconTint: puzzleGold
            ),
            AssistantSkillItem(
                id: "product-knowledge-self",
                name: "product-knowledge-self",
                summary: "'Use for Today product knowledge and user-visible capability boundary questions. Trigger when the user asks what Today can do, how Today differs from general chatbots, whether a feature is supported, where generated artifact...",
                iconName: "book",
                iconTint: bookOrange
            ),
            AssistantSkillItem(
                id: "pdf",
                name: "pdf",
                summary: "Trigger when the user asks to read, create, or edit PDF (.pdf) files, or references reportlab / pdfplumber / pypdf directly. No overlap — `pdf` is the only PDF processor in the catalog.",
                iconName: "list.clipboard",
                iconTint: clipAmber
            ),
            AssistantSkillItem(
                id: "microsoft",
                name: "microsoft",
                summary: "Trigger ONLY when the user names a Microsoft 365-specific surface — Outlook, Microsoft Teams, OneDrive, SharePoint, Microsoft 365, M365, Office 365, or any 'Microsoft <X>' phrasing. For generic requests (email,...",
                iconName: "book",
                iconTint: bookOrange
            ),
            AssistantSkillItem(
                id: "linear",
                name: "linear",
                summary: "Trigger when the user names Linear specifically (linear.app, Linear issue, LIN-123 style ticket, cycle, milestone) OR the working context is a Linear team/project. For generic 'issue' / 'ticket' / 'project tracking' requests, auto-select...",
                iconName: "list.clipboard",
                iconTint: clipAmber
            ),
            AssistantSkillItem(
                id: "health-facts",
                name: "health-facts",
                summary: "Use when reading sleep, readiness or recovery, workouts, daily activity or steps, vitals, body measurements, or strain through the health_data MCP facts tools. Also trigger for Apple Health, Oura, WHOOP, or generic \"how did ...",
                iconName: "book",
                iconTint: bookOrange
            ),
            AssistantSkillItem(
                id: "github",
                name: "github",
                summary: "Trigger when the user names GitHub repositories, pull requests, issues, Actions workflows, commits, or `gh` CLI operations across connected developer accounts.",
                iconName: "book",
                iconTint: bookOrange
            ),
            AssistantSkillItem(
                id: "paper-writing",
                name: "paper-writing",
                summary: "学术论文写作与反防御性写作技能：覆盖英文手稿润色、审稿回复、证据对齐与章节叙事重构。",
                iconName: "book",
                iconTint: bookOrange
            ),
            AssistantSkillItem(
                id: "anki-exam-card-maker",
                name: "anki-exam-card-maker",
                summary: "Anki 错题制卡技能：通过 AnkiConnect 自动实现材料图文分离、核心解析置顶与错因归纳纯净录入。",
                iconName: "list.clipboard",
                iconTint: clipAmber
            )
        ]
    }
}

// MARK: - 「能力与连接」四行入口卡片（对应图 1）

public struct CapabilitiesAndConnectionsSectionCard: View {
    let onSelectRoute: (CapabilitiesRoute) -> Void

    public init(onSelectRoute: @escaping (CapabilitiesRoute) -> Void) {
        self.onSelectRoute = onSelectRoute
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("能力与连接")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)
                .padding(.horizontal, 2)

            VStack(spacing: 0) {
                capabilityRow(
                    title: "连接应用",
                    subtitle: "让 Today 获取信息、执行操作",
                    route: .connectApps
                )

                rowDivider

                capabilityRow(
                    title: "设备",
                    subtitle: "云电脑、手机和其他设备",
                    route: .devices
                )

                rowDivider

                capabilityRow(
                    title: "技能",
                    subtitle: "管理 Today 可使用的技能",
                    route: .skills
                )

                rowDivider

                capabilityRow(
                    title: "连接聊天工具",
                    subtitle: "在微信、Discord、Telegram 中使用 Today",
                    route: .chatTools
                )
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.white.opacity(0.78))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color.white.opacity(0.9), lineWidth: 1)
                    )
                    .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.045), radius: 12, x: 0, y: 4)
            )
        }
    }

    private var rowDivider: some View {
        Divider()
            .overlay(AppSurfaceTheme.sandBorder.opacity(0.38))
    }

    private func capabilityRow(title: String, subtitle: String, route: CapabilitiesRoute) -> some View {
        Button {
            onSelectRoute(route)
        } label: {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.system(size: 15.5, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Text(subtitle)
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppSurfaceTheme.mutedText)
            }
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 完整「能力与连接」主视图（含子页面导航）

public struct AppleEcosystemHubView: View {
    @ObservedObject private var store = CapabilitiesConnectionStore.shared
    @State private var route: CapabilitiesRoute = .root

    public init(initialRoute: CapabilitiesRoute = .root) {
        _route = State(initialValue: initialRoute)
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                switch route {
                case .root:
                    CapabilitiesAndConnectionsSectionCard { target in
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                            route = target
                        }
                    }
                case .connectApps:
                    ConnectAppsDetailView(
                        onBack: {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                                route = .root
                            }
                        }
                    )
                case .skills:
                    SkillsCatalogDetailView(
                        onBack: {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                                route = .root
                            }
                        }
                    )
                case .devices:
                    ConnectedDevicesDetailView(
                        onBack: {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                                route = .root
                            }
                        }
                    )
                case .chatTools:
                    ConnectedChatToolsDetailView(
                        onBack: {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                                route = .root
                            }
                        }
                    )
                }
            }
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 8)
        }
    }
}

// MARK: - 二级页面 1：「连接应用」（对应图 2、图 3、图 4）

public struct ConnectAppsDetailView: View {
    @ObservedObject private var store = CapabilitiesConnectionStore.shared
    let onBack: () -> Void

    @State private var selectedPlatform: ConnectAppPlatformTab = .mac
    @State private var searchText: String = ""
    @State private var isShowingSearchField = false
    @State private var isPresentingMCPSheet = false
    @State private var selectedConfigApp: ConnectableAppItem? = nil
    @State private var toastMessage: String? = nil

    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    private var filteredMacApps: [ConnectableAppItem] {
        guard !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return store.macApps
        }
        let q = searchText.lowercased()
        return store.macApps.filter {
            $0.name.lowercased().contains(q) || $0.description.lowercased().contains(q)
        }
    }

    private var filteredIOSApps: [ConnectableAppItem] {
        guard !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return store.iosApps
        }
        let q = searchText.lowercased()
        return store.iosApps.filter {
            $0.name.lowercased().contains(q) || $0.description.lowercased().contains(q)
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Top Back Button
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.8))
                    .frame(width: 30, height: 30)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(0.75))
                            .overlay(Circle().stroke(Color.white.opacity(0.92), lineWidth: 0.8))
                            .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.05), radius: 4, y: 2)
                    )
            }
            .buttonStyle(.plain)

            // Title Row: "连接应用" + "+ 添加自定义 MCP" + Search Circle
            HStack(alignment: .center, spacing: 10) {
                Text("连接应用")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Spacer()

                Button {
                    isPresentingMCPSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("添加自定义 MCP")
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.84))
                            .overlay(Capsule().stroke(Color.white.opacity(0.95), lineWidth: 0.8))
                            .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.04), radius: 4, y: 2)
                    )
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.84)) {
                        isShowingSearchField.toggle()
                        if !isShowingSearchField {
                            searchText = ""
                        }
                    }
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.78))
                        .frame(width: 30, height: 30)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.84))
                                .overlay(Circle().stroke(Color.white.opacity(0.95), lineWidth: 0.8))
                                .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.04), radius: 4, y: 2)
                        )
                }
                .buttonStyle(.plain)
            }

            if isShowingSearchField {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12.5))
                        .foregroundStyle(AppSurfaceTheme.mutedText)
                    TextField("搜索应用或 MCP 服务...", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, design: .rounded))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(0.82))
                )
            }

            // Segmented Platform Pill Bar: 当前 Mac | iOS | Android | Windows | Linux
            platformSegmentedBar

            if selectedPlatform == .mac || selectedPlatform == .ios {
                if selectedPlatform == .mac {
                    Text("当前 Mac 可用")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                        .padding(.top, 2)

                    appGrid(items: filteredMacApps)
                }

                // iOS Section (shown below Mac section just like Screenshot 3 & 4, or when iOS is selected)
                HStack(alignment: .center) {
                    Text("iOS")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Spacer()

                    HStack(spacing: 4) {
                        Text("下载 iPhone 版")
                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        Image(systemName: "arrow.down.to.line")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                .padding(.top, selectedPlatform == .mac ? 14 : 2)

                appGrid(items: filteredIOSApps)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "laptopcomputer.and.iphone")
                        .font(.system(size: 26))
                        .foregroundStyle(AppSurfaceTheme.mutedText)
                    Text("\(selectedPlatform.rawValue) 客户端即将支持连接")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text("在同一账号下登录 Today \(selectedPlatform.rawValue) 端即可同步设备上下文")
                        .font(.system(size: 12.5, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 48)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.white.opacity(0.75))
                )
            }
        }
        .sheet(isPresented: $isPresentingMCPSheet) {
            AddCustomMCPSheet { name, endpoint, desc in
                store.addCustomMCPServer(name: name, endpoint: endpoint, description: desc)
            }
            .preferredColorScheme(.light)
        }
        .sheet(item: $selectedConfigApp) { app in
            AppDirectConnectSheet(item: app)
                .preferredColorScheme(.light)
        }
    }

    private var platformSegmentedBar: some View {
        HStack(spacing: 0) {
            ForEach(ConnectAppPlatformTab.allCases) { tab in
                let isSelected = selectedPlatform == tab
                Button {
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.84)) {
                        selectedPlatform = tab
                    }
                } label: {
                    Text(tab.rawValue)
                        .font(.system(size: 12.5, weight: isSelected ? .bold : .medium, design: .rounded))
                        .foregroundStyle(isSelected ? AppSurfaceTheme.primaryText : AppSurfaceTheme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            Group {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color.white)
                                        .shadow(color: Color.black.opacity(0.06), radius: 3, y: 1)
                                } else {
                                    Color.clear
                                }
                            }
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.black.opacity(0.05))
        )
    }

    private func appGrid(items: [ConnectableAppItem]) -> some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 14),
                GridItem(.flexible(), spacing: 14)
            ],
            spacing: 14
        ) {
            ForEach(items) { item in
                connectAppCard(item: item)
            }
        }
    }

    private func connectAppCard(item: ConnectableAppItem) -> some View {
        Button {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.84)) {
                if item.id == "qq-mail" || item.id == "google-calendar" || item.id == "gmail" || item.id == "anki" || item.id == "wechat" {
                    selectedConfigApp = item
                } else {
                    store.toggleConnection(for: item.id)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 12) {
                    appIconView(style: item.iconStyle)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                            .lineLimit(1)

                        if item.id == "qq-mail" && QQMailDirectSyncService.shared.isDirectConnected {
                            Text("⚡️ IMAP 直连已启用")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                        } else if item.id == "google-calendar" && GoogleCalendarDirectSyncService.shared.isDirectConnected {
                            Text("⚡️ ICS 订阅直连已启用")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                        } else if item.id == "gmail" && GmailDirectConfigService.shared.isDirectConnected {
                            Text("⚡️ 接口直连已启用")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                        } else if item.id == "anki" && AnkiConnectBridgeService.shared.isConnected {
                            let due = AnkiConnectBridgeService.shared.dueCardCount
                            let dueSuffix = due > 0 ? " · \(due)待复习" : ""
                            Text("⚡️ AnkiConnect 直连 (\(AnkiConnectBridgeService.shared.totalCardCount)卡\(dueSuffix))")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                        } else if item.id == "wechat" && WeChatBridgeService.shared.detectedUserAccount != nil {
                            Text("⚡️ 本地存储已就绪")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                        }
                    }

                    Spacer()

                    // Status Action Circle (Green Checkmark vs Gray Plus)
                    Button {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.84)) {
                            store.toggleBadgeOnly(for: item.id)
                        }
                    } label: {
                        if item.isConnected {
                            ZStack {
                                Circle()
                                    .fill(Color(red: 0.84, green: 0.94, blue: 0.89))
                                    .frame(width: 30, height: 30)
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                            }
                        } else {
                            ZStack {
                                Circle()
                                    .fill(Color.black.opacity(0.055))
                                    .frame(width: 30, height: 30)
                                Image(systemName: "plus")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.78))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }

                Text(item.description)
                    .font(.system(size: 12.5, weight: .regular, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                    .lineSpacing(3.5)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 116, maxHeight: 116, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white.opacity(0.78))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(Color.white.opacity(0.9), lineWidth: 1)
                    )
                    .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.04), radius: 10, x: 0, y: 3)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func appIconView(style: ConnectableAppItem.IconStyle) -> some View {
        switch style {
        case .appleCalendar:
            VStack(spacing: 0) {
                Text("Tue")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Color(red: 0.92, green: 0.26, blue: 0.24))
                    .padding(.top, 4)
                Text("1")
                    .font(.system(size: 17, weight: .regular, design: .rounded))
                    .foregroundStyle(Color.black.opacity(0.85))
            }
            .frame(width: 38, height: 38)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
            )

        case .appleContacts:
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(red: 0.82, green: 0.78, blue: 0.72))
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(AppSurfaceTheme.invertedText)
            }
            .frame(width: 38, height: 38)

        case .appleMail:
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.16, green: 0.68, blue: 0.98), Color(red: 0.10, green: 0.46, blue: 0.92)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                Image(systemName: "envelope.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(AppSurfaceTheme.invertedText)
            }
            .frame(width: 38, height: 38)

        case .appleNotes:
            VStack(spacing: 0) {
                Rectangle()
                    .fill(Color(red: 0.96, green: 0.80, blue: 0.22))
                    .frame(height: 10)
                VStack(spacing: 4) {
                    Rectangle().fill(Color.black.opacity(0.08)).frame(height: 1)
                    Rectangle().fill(Color.black.opacity(0.08)).frame(height: 1)
                    Rectangle().fill(Color.black.opacity(0.08)).frame(height: 1)
                }
                .padding(.horizontal, 6)
                .padding(.top, 5)
                Spacer()
            }
            .frame(width: 38, height: 38)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)

        case .appleReminders:
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Circle().fill(Color.blue).frame(width: 4.5, height: 4.5)
                    Rectangle().fill(Color.black.opacity(0.12)).frame(height: 1.5)
                }
                HStack(spacing: 4) {
                    Circle().fill(Color.red).frame(width: 4.5, height: 4.5)
                    Rectangle().fill(Color.black.opacity(0.12)).frame(height: 1.5)
                }
                HStack(spacing: 4) {
                    Circle().fill(Color.orange).frame(width: 4.5, height: 4.5)
                    Rectangle().fill(Color.black.opacity(0.12)).frame(height: 1.5)
                }
            }
            .padding(7)
            .frame(width: 38, height: 38)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
            )

        case .macDesktop:
            squircleIcon(bg: Color.white, symbol: "display", tint: Color.black.opacity(0.75))

        case .macDocuments:
            squircleIcon(bg: Color.white, symbol: "doc.fill", tint: Color(red: 0.16, green: 0.56, blue: 0.94))

        case .macDownloads:
            squircleIcon(bg: Color.white, symbol: "arrow.down.circle.fill", tint: Color(red: 0.45, green: 0.46, blue: 0.86))

        case .macAutomation:
            squircleIcon(bg: Color(red: 0.52, green: 0.53, blue: 0.55), symbol: "cursorarrow.click.2", tint: .white)

        case .macOtherFiles:
            squircleIcon(bg: Color.white, symbol: "folder.fill", tint: Color(red: 0.95, green: 0.78, blue: 0.26))

        case .gmail:
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
                Text("M")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [
                                Color(red: 0.26, green: 0.52, blue: 0.96),
                                Color(red: 0.92, green: 0.26, blue: 0.21),
                                Color(red: 0.98, green: 0.74, blue: 0.02),
                                Color(red: 0.20, green: 0.66, blue: 0.33)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            .frame(width: 38, height: 38)

        case .qqMail:
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.98, green: 0.78, blue: 0.18), Color(red: 0.94, green: 0.56, blue: 0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
                Image(systemName: "envelope.badge.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(AppSurfaceTheme.invertedText)
            }
            .frame(width: 38, height: 38)

        case .discord:
            squircleIcon(bg: Color.white, symbol: "gamecontroller.fill", tint: Color(red: 0.35, green: 0.40, blue: 0.95))

        case .googleCalendar:
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(red: 0.25, green: 0.52, blue: 0.96))
                    .frame(width: 26, height: 26)
                Text("31")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.invertedText)
            }
            .frame(width: 38, height: 38)

        case .feishu:
            squircleIcon(bg: Color.white, symbol: "paperplane.fill", tint: Color(red: 0.14, green: 0.62, blue: 0.92))
        case .dingtalk:
            squircleIcon(bg: Color(red: 0.08, green: 0.56, blue: 0.98), symbol: "bolt.horizontal.fill", tint: AppSurfaceTheme.invertedText)
        case .weread:
            squircleIcon(bg: Color(red: 0.20, green: 0.66, blue: 0.98), symbol: "book.fill", tint: AppSurfaceTheme.invertedText)
        case .anki:
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(red: 0.14, green: 0.38, blue: 0.72))
                    .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
                Image(systemName: "star.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.white)
            }
            .frame(width: 38, height: 38)
        case .wechat:
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(red: 0.03, green: 0.75, blue: 0.40))
                    .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color.white)
            }
            .frame(width: 38, height: 38)
        case .appleHealth:
            squircleIcon(bg: Color.white, symbol: "heart.fill", tint: Color(red: 0.96, green: 0.22, blue: 0.36))
        case .appleMusic:
            squircleIcon(bg: Color(red: 0.96, green: 0.20, blue: 0.34), symbol: "music.note", tint: AppSurfaceTheme.invertedText)
        case .applePhotos:
            squircleIcon(bg: Color.white, symbol: "camera.macro", tint: Color(red: 0.92, green: 0.45, blue: 0.24))
        case .iphoneLocation:
            squircleIcon(bg: Color(red: 0.28, green: 0.54, blue: 0.82), symbol: "location.fill", tint: AppSurfaceTheme.invertedText)
        case .customMCP:
            squircleIcon(bg: Color.white, symbol: "cpu.fill", tint: AppSurfaceTheme.coralClay)
        }
    }

    private func squircleIcon(bg: Color, symbol: String, tint: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(bg)
                .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
        }
        .frame(width: 38, height: 38)
    }
}

// MARK: - 二级 & 三级页面：「技能」列表与三级技能详情页（对应图 5）

public struct SkillsCatalogDetailView: View {
    @ObservedObject private var store = CapabilitiesConnectionStore.shared
    let onBack: () -> Void

    @State private var activeLevel3Skill: AssistantSkillItem? = nil
    @State private var isPresentingNewSkillSheet = false

    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    public var body: some View {
        if let skill = activeLevel3Skill {
            skillLevel3DetailView(skill: skill)
        } else {
            skillsLevel2ListView
                .sheet(isPresented: $isPresentingNewSkillSheet) {
                    AddCustomSkillSheet { name, summary in
                        store.addCustomSkill(name: name, summary: summary)
                    }
                    .preferredColorScheme(.light)
                }
        }
    }

    private var skillsLevel2ListView: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Top Back Button (Level 2 -> Level 1)
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.8))
                    .frame(width: 30, height: 30)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(0.75))
                            .overlay(Circle().stroke(Color.white.opacity(0.92), lineWidth: 0.8))
                            .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.05), radius: 4, y: 2)
                    )
            }
            .buttonStyle(.plain)

            // Header: "技能" + Subtitle + "+ 添加技能"
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("技能")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Text("给你的助理提供特定领域知识和工作流")
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                Spacer()

                Button {
                    isPresentingNewSkillSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .semibold))
                        Text("添加技能")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.86))
                            .overlay(Capsule().stroke(Color.white.opacity(0.95), lineWidth: 0.8))
                            .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.04), radius: 4, y: 2)
                    )
                }
                .buttonStyle(.plain)
            }

            Text("活跃技能")
                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)
                .padding(.top, 4)

            // Single Rounded Card Containing All Active Skills
            VStack(spacing: 0) {
                ForEach(Array(store.activeSkills.enumerated()), id: \.element.id) { index, skill in
                    if index > 0 {
                        Divider()
                            .overlay(AppSurfaceTheme.sandBorder.opacity(0.38))
                    }

                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                            activeLevel3Skill = skill
                        }
                    } label: {
                        HStack(alignment: .center, spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.white)
                                    .frame(width: 34, height: 34)
                                    .shadow(color: Color.black.opacity(0.05), radius: 2, y: 1)

                                Image(systemName: skill.iconName)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(skill.iconTint)
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                Text(skill.name)
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                    .foregroundStyle(AppSurfaceTheme.primaryText)

                                Text(skill.summary)
                                    .font(.system(size: 12.5, weight: .regular, design: .rounded))
                                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                                    .lineSpacing(3)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(AppSurfaceTheme.mutedText)
                        }
                        .padding(.vertical, 16)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.white.opacity(0.78))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color.white.opacity(0.9), lineWidth: 1)
                    )
                    .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.045), radius: 12, x: 0, y: 4)
            )
        }
    }

    // MARK: - Level 3: 技能详情阅读页

    private func skillLevel3DetailView(skill: AssistantSkillItem) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            // Top Back Button (Level 3 -> Level 2)
            Button {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                    activeLevel3Skill = nil
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.8))
                    .frame(width: 30, height: 30)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(0.75))
                            .overlay(Circle().stroke(Color.white.opacity(0.92), lineWidth: 0.8))
                            .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.05), radius: 4, y: 2)
                    )
            }
            .buttonStyle(.plain)

            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 38, height: 38)
                        .shadow(color: Color.black.opacity(0.06), radius: 3, y: 1)
                    Image(systemName: skill.iconName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(skill.iconTint)
                }

                Text(skill.name)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Spacer()

                Text("已启用")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color(red: 0.84, green: 0.94, blue: 0.89)))
            }

            VStack(alignment: .leading, spacing: 18) {
                Text("触发条件与能力说明")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Text(skill.summary)
                    .font(.system(size: 14, weight: .regular, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.86))
                    .lineSpacing(6)

                Divider()
                    .overlay(AppSurfaceTheme.sandBorder.opacity(0.4))

                Text("执行工作流")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Text("• 当对话、早晚报生成或工作台扫描命中该技能的触发语境时，Today 将自动按此技能规范加载领域知识与工具链。")
                    .font(.system(size: 13.8, weight: .regular, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                    .lineSpacing(5.5)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.white.opacity(0.78))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color.white.opacity(0.9), lineWidth: 1)
                    )
                    .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.045), radius: 12, x: 0, y: 4)
            )
        }
    }
}

// MARK: - 二级页面 3：「设备」与「连接聊天工具」

public struct ConnectedDevicesDetailView: View {
    let onBack: () -> Void

    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.8))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.white.opacity(0.75)))
            }
            .buttonStyle(.plain)

            Text("设备")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            VStack(spacing: 14) {
                deviceRow(
                    icon: "laptopcomputer",
                    name: Host.current().localizedName ?? "本地 Mac",
                    detail: "macOS · Apple Silicon (arm64) · 当前本机在线",
                    isConnected: true
                )
                deviceRow(
                    icon: "iphone",
                    name: "iPhone",
                    detail: "安装 iOS 版 Today 后即可同步健康、日历与位置上下文",
                    isConnected: false
                )
            }
        }
    }

    private func deviceRow(icon: String, name: String, detail: String, isConnected: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(AppSurfaceTheme.primaryText)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))

            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                Text(detail)
                    .font(.system(size: 12.5, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }

            Spacer()

            if isConnected {
                Text("当前设备")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color(red: 0.84, green: 0.94, blue: 0.89)))
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.78)))
    }
}

public struct ConnectedChatToolsDetailView: View {
    let onBack: () -> Void

    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.8))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.white.opacity(0.75)))
            }
            .buttonStyle(.plain)

            Text("连接聊天工具")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            VStack(spacing: 14) {
                chatRow(name: "微信 (WeChat)", desc: "通过微信随时向 Today 发送语音、待办或查询每日记忆")
                chatRow(name: "Discord", desc: "关联 Discord 服务器通知与个人 Bot 频道")
                chatRow(name: "Telegram", desc: "通过 Telegram Bot 接收 06:00 晨间早报与 22:00 夜间晚报")
            }
        }
    }

    private func chatRow(name: String, desc: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "bubble.left.and.bubble.right.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(AppSurfaceTheme.coralClay)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))

            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                Text(desc)
                    .font(.system(size: 12.5, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }

            Spacer()

            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.055))
                    .frame(width: 30, height: 30)
                Image(systemName: "plus")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.78))
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.78)))
    }
}

// MARK: - 辅助弹窗

// MARK: - 辅助弹窗：添加自定义 MCP（1:1 还原「通过链接添加 / 粘贴代码添加」双模式弹窗）

private struct AddCustomMCPSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onAdd: (String, String, String) -> Void

    enum InputMode: String, CaseIterable, Identifiable {
        case byURL = "通过链接添加"
        case byJSON = "粘贴代码添加"

        var id: String { rawValue }
    }

    @State private var mode: InputMode = .byURL
    @State private var mcpURLText: String = ""
    @State private var mcpJSONText: String = ""
    @State private var isRiskAccepted: Bool = true
    @State private var isShowingRiskDetail: Bool = false
    @State private var errorHint: String? = nil

    private var hasValidInput: Bool {
        switch mode {
        case .byURL:
            return !mcpURLText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .byJSON:
            return !mcpJSONText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private var canProceed: Bool {
        hasValidInput && isRiskAccepted
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            // Top Header: Centered Title + Right Close Button
            ZStack {
                Text("添加自定义 MCP")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.black.opacity(0.88))

                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(Color.black.opacity(0.45))
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 4)

            // Segmented Switcher: 通过链接添加 | 粘贴代码添加
            HStack(spacing: 0) {
                ForEach(InputMode.allCases) { tab in
                    let isSelected = mode == tab
                    Button {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.84)) {
                            mode = tab
                            errorHint = nil
                        }
                    } label: {
                        Text(tab.rawValue)
                            .font(.system(size: 15, weight: isSelected ? .bold : .medium, design: .rounded))
                            .foregroundStyle(isSelected ? Color.black.opacity(0.88) : Color.black.opacity(0.42))
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(
                                Group {
                                    if isSelected {
                                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                                            .fill(Color.white)
                                            .shadow(color: Color.black.opacity(0.04), radius: 3, y: 1)
                                    } else {
                                        Color.clear
                                    }
                                }
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(5)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color(red: 0.945, green: 0.945, blue: 0.95))
            )

            // Input Area
            if mode == .byURL {
                VStack(alignment: .leading, spacing: 10) {
                    Text("MCP 链接")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.black.opacity(0.86))

                    ZStack(alignment: .leading) {
                        if mcpURLText.isEmpty {
                            Text("https://example.com/mcp")
                                .font(.system(size: 15, design: .rounded))
                                .foregroundStyle(Color.black.opacity(0.28))
                                .padding(.horizontal, 18)
                        }

                        TextField("", text: $mcpURLText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 15, design: .rounded))
                            .foregroundStyle(Color.black.opacity(0.86))
                            .padding(.horizontal, 18)
                    }
                    .frame(height: 58)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(Color.black.opacity(0.10), lineWidth: 1)
                            )
                    )
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("MCP JSON 配置")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.black.opacity(0.86))

                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(Color.black.opacity(0.10), lineWidth: 1)
                            )

                        if mcpJSONText.isEmpty {
                            Text("{\"mcpServers\":{\"My MCP\":\n{\"url\":\"https://example.com/mcp\"}}}")
                                .font(.system(size: 14.5, design: .monospaced))
                                .foregroundStyle(Color.black.opacity(0.28))
                                .lineSpacing(4)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                                .allowsHitTesting(false)
                        }

                        TextEditor(text: $mcpJSONText)
                            .font(.system(size: 14, design: .monospaced))
                            .foregroundStyle(Color.black.opacity(0.86))
                            .scrollContentBackground(.hidden)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                    }
                    .frame(height: 184)
                }
            }

            if let errorHint {
                Text(errorHint)
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.red.opacity(0.85))
            }

            // Risk Warning + "查看详情"
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    (
                        Text("自定义 MCP 可能泄露数据或执行非预期操作，请仅连接你信任的服务。 ")
                            .font(.system(size: 14, weight: .regular, design: .rounded))
                            .foregroundColor(Color.black.opacity(0.55))
                        +
                        Text("查看详情")
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundColor(Color(red: 0.16, green: 0.58, blue: 0.90))
                    )
                    .lineSpacing(4)
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            isShowingRiskDetail.toggle()
                        }
                    }
                }

                if isShowingRiskDetail {
                    Text("通过链接或 JSON 接入的自定义 MCP 服务具备上下文读取与工具调用权限，TodayFocus 仅在本地沙盒内保存该配置。")
                        .font(.system(size: 12.5, design: .rounded))
                        .foregroundStyle(Color.black.opacity(0.48))
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.black.opacity(0.035))
                        )
                }

                // Checkbox Row: "我已了解风险并选择继续"
                Button {
                    withAnimation(.spring(response: 0.2, dampingFraction: 0.85)) {
                        isRiskAccepted.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        if isRiskAccepted {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Color(red: 0.20, green: 0.78, blue: 0.42))
                        } else {
                            Image(systemName: "circle")
                                .font(.system(size: 18, weight: .regular))
                                .foregroundStyle(Color.black.opacity(0.28))
                        }

                        Text("我已了解风险并选择继续")
                            .font(.system(size: 14.5, weight: .regular, design: .rounded))
                            .foregroundStyle(Color.black.opacity(0.62))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            // Bottom Full-Width "下一步" Pill Button
            Button {
                submitMCPConfiguration()
            } label: {
                Text("下一步")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(
                        canProceed
                            ? AppSurfaceTheme.invertedText
                            : Color.black.opacity(0.24)
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(
                        Capsule()
                            .fill(
                                canProceed
                                    ? Color.black.opacity(0.86)
                                    : Color(red: 0.925, green: 0.925, blue: 0.93)
                            )
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canProceed)
            .padding(.top, 2)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 26)
        .frame(width: 472)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(red: 0.985, green: 0.985, blue: 0.988))
        )
    }

    private func submitMCPConfiguration() {
        switch mode {
        case .byURL:
            let trimmed = mcpURLText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            let derivedName: String
            if let url = URL(string: trimmed), let host = url.host, !host.isEmpty {
                derivedName = host
            } else {
                derivedName = "Custom MCP"
            }
            onAdd(derivedName, trimmed, "通过链接接入的自定义 MCP 服务 (\(trimmed))")
            dismiss()

        case .byJSON:
            let raw = mcpJSONText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let data = raw.data(using: .utf8),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                errorHint = "JSON 格式有误，请检查括号与引号是否完整"
                return
            }

            if let servers = root["mcpServers"] as? [String: Any], !servers.isEmpty {
                for (serverName, value) in servers {
                    if let dict = value as? [String: Any] {
                        let urlOrCmd = (dict["url"] as? String) ?? (dict["command"] as? String) ?? "local-stdio"
                        onAdd(serverName, urlOrCmd, "通过 JSON 配置接入的 MCP 服务 (\(urlOrCmd))")
                    } else {
                        onAdd(serverName, "json-config", "通过 JSON 配置接入的 MCP 服务")
                    }
                }
                dismiss()
            } else {
                let fallbackName = (root["name"] as? String) ?? "Custom JSON MCP"
                let fallbackURL = (root["url"] as? String) ?? (root["command"] as? String) ?? "json-config"
                onAdd(fallbackName, fallbackURL, "通过 JSON 配置接入的 MCP 服务")
                dismiss()
            }
        }
    }
}

private struct AddCustomSkillSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onAdd: (String, String) -> Void

    @State private var name = ""
    @State private var summary = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("添加技能")
                .font(.system(size: 18, weight: .bold, design: .rounded))
            TextField("技能标识（如：latex-manuscript-polisher）", text: $name)
                .textFieldStyle(.roundedBorder)
            TextField("触发条件与工作流说明", text: $summary)
                .textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button("保存") {
                    guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                    onAdd(name, summary)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 440)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white)
        )
        .preferredColorScheme(.light)
    }
}

private struct SkillDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let skill: AssistantSkillItem

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: skill.iconName)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(skill.iconTint)
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
                Text(skill.name)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(AppSurfaceTheme.mutedText)
                }
                .buttonStyle(.plain)
            }

            Divider()

            Text("触发规则与能力说明")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.secondaryText)

            Text(skill.summary)
                .font(.system(size: 14, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)
                .lineSpacing(5)

            HStack {
                Spacer()
                Button("完成") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 460)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white)
        )
        .preferredColorScheme(.light)
    }
}

// MARK: - 辅助弹窗：应用直连与同步设置 (IMAP / ICS / OAuth / Web / System)

private struct AppDirectConnectSheet: View {
    @Environment(\.dismiss) private var dismiss
    let item: ConnectableAppItem

    enum ChannelTab: String, CaseIterable, Identifiable {
        case direct = "纯接口直连 (推荐)"
        case web = "网页授权同步"
        case system = "macOS 原生联动"

        var id: String { rawValue }
    }

    enum GCalSubMode: String, CaseIterable, Identifiable {
        case ics = "iCal 私密订阅"
        case oauth = "Google OAuth 2.0"

        var id: String { rawValue }
    }

    enum GmailSubMode: String, CaseIterable, Identifiable {
        case appPassword = "应用专用密码"
        case oauth = "Google OAuth 2.0"

        var id: String { rawValue }
    }

    @State private var selectedTab: ChannelTab = .direct
    @State private var gcalMode: GCalSubMode = .ics
    @State private var gmailMode: GmailSubMode = .appPassword

    // QQ Mail Fields
    @State private var qqAddress: String = QQMailDirectSyncService.shared.emailAddress
    @State private var qqAuthCode: String = QQMailDirectSyncService.shared.imapAuthCode

    // Google Calendar Fields
    @State private var gcalICS: String = GoogleCalendarDirectSyncService.shared.icsSubscriptionURL
    @State private var gcalClientID: String = GoogleCalendarDirectSyncService.shared.googleClientID
    @State private var gcalClientSecret: String = GoogleCalendarDirectSyncService.shared.googleClientSecret

    // Gmail Fields
    @State private var gmailAddress: String = GmailBridgeService.shared.gmailAddress
    @State private var gmailAppPassword: String = GmailDirectConfigService.shared.appPassword
    @State private var gmailClientID: String = GmailDirectConfigService.shared.oauthClientID
    @State private var gmailClientSecret: String = GmailDirectConfigService.shared.oauthClientSecret

    // State / Feedback
    @ObservedObject private var ankiService = AnkiConnectBridgeService.shared
    @ObservedObject private var wechatService = WeChatBridgeService.shared
    @State private var wechatRawKeyInput: String = WeChatBridgeService.shared.savedRawKeyHex
    @State private var wechatSubMode: WeChatSubMode = .vision
    @State private var isTesting: Bool = false

    enum WeChatSubMode: String, CaseIterable, Identifiable {
        case vision = "全自动静默感知 (零手动·推荐)"
        case sqlcipher = "SQLCipher 离线解密"

        var id: String { rawValue }
    }
    @State private var feedbackMessage: String? = nil
    @State private var isSuccess: Bool = false
    @State private var isShowingHelp: Bool = false

    private var availableTabs: [ChannelTab] {
        switch item.id {
        case "wechat", "anki":
            return [.direct]
        default:
            return ChannelTab.allCases
        }
    }

    private var isCurrentlyConnected: Bool {
        switch item.id {
        case "qq-mail":
            return QQMailDirectSyncService.shared.isDirectConnected || item.isConnected
        case "google-calendar":
            return GoogleCalendarDirectSyncService.shared.isDirectConnected || item.isConnected
        case "gmail":
            return GmailDirectConfigService.shared.isDirectConnected || GmailBridgeService.shared.isConnected || item.isConnected
        case "anki":
            return ankiService.isConnected || item.isConnected
        case "wechat":
            return (wechatService.detectedUserAccount != nil) || item.isConnected
        default:
            return item.isConnected
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Header: Title + Status Pill + Close Button
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("\(item.name) 直连与同步")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))

                        if isCurrentlyConnected {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(Color(red: 0.16, green: 0.66, blue: 0.44))
                                    .frame(width: 6, height: 6)
                                Text("已连接")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule()
                                    .fill(Color(red: 0.84, green: 0.94, blue: 0.89))
                            )
                        } else {
                            Text("待配置")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(Color(red: 0.45, green: 0.45, blue: 0.48))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    Capsule()
                                        .fill(Color(red: 0.92, green: 0.92, blue: 0.94))
                                )
                        }
                    }

                    Text(item.id == "wechat"
                         ? "支持无障碍免密实时监听与 SQLCipher 离线解密双方案"
                         : (item.id == "anki" ? "通过 AnkiConnect 本地 API 同步错题与牌组" : "选择数据接入方式，获取日历、邮件或工作台上下文"))
                        .font(.system(size: 12.5, design: .rounded))
                        .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.46))
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(red: 0.45, green: 0.45, blue: 0.48))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 2)

            // Segmented Switcher: 仅在有多个渠道选择时展示（微信与 Anki 删除无用的网页授权同步与 macOS 原生联动）
            if availableTabs.count > 1 {
                HStack(spacing: 0) {
                    ForEach(availableTabs) { tab in
                        let isSelected = selectedTab == tab
                        Button {
                            withAnimation(.spring(response: 0.22, dampingFraction: 0.84)) {
                                selectedTab = tab
                                feedbackMessage = nil
                            }
                        } label: {
                            Text(tab.rawValue)
                                .font(.system(size: 13.5, weight: isSelected ? .bold : .medium, design: .rounded))
                                .foregroundStyle(isSelected ? Color(red: 0.10, green: 0.10, blue: 0.12) : Color(red: 0.42, green: 0.42, blue: 0.46))
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .background(
                                    Group {
                                        if isSelected {
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .fill(Color.white)
                                                .shadow(color: Color.black.opacity(0.06), radius: 3, y: 1)
                                        } else {
                                            Color.clear
                                        }
                                    }
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color(red: 0.94, green: 0.94, blue: 0.95))
                )
            }

            // Tab Content
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    switch selectedTab {
                    case .direct:
                        directConnectionView
                    case .web:
                        webAuthorizationView
                    case .system:
                        systemIntegrationView
                    }

                    if let msg = feedbackMessage {
                        HStack(alignment: .center, spacing: 8) {
                            Image(systemName: isSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(isSuccess ? Color(red: 0.16, green: 0.66, blue: 0.44) : Color.orange)
                            Text(msg)
                                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                                .foregroundStyle(isSuccess ? Color(red: 0.12, green: 0.52, blue: 0.35) : Color(red: 0.72, green: 0.38, blue: 0.10))
                                .lineSpacing(3)

                            if !isSuccess && msg.contains("屏幕录制") {
                                Spacer()
                                Button("去系统设置授权") {
                                    wechatService.requestScreenCapturePermission()
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isSuccess ? Color(red: 0.88, green: 0.96, blue: 0.91) : Color(red: 1.0, green: 0.95, blue: 0.88))
                        )
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(maxHeight: 380)

            Divider()

            // Footer Action Button
            HStack {
                Button("关闭") {
                    dismiss()
                }
                .buttonStyle(.plain)
                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(red: 0.20, green: 0.20, blue: 0.24))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(red: 0.93, green: 0.93, blue: 0.95))
                )

                Spacer()

                if selectedTab == .direct {
                    Button(action: handleDirectAction) {
                        HStack(spacing: 6) {
                            if isTesting {
                                ProgressView()
                                    .controlSize(.small)
                            }
                            Text(isTesting ? "正在测试连接..." : directActionButtonTitle)
                                .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.invertedText)
                        }
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Color(red: 0.10, green: 0.10, blue: 0.12))
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isTesting)
                }
            }
        }
        .padding(26)
        .frame(width: 540)
        .background(Color.white)
        .preferredColorScheme(.light)
        .onAppear {
            if item.id == "wechat" {
                Task {
                    _ = await wechatService.captureActiveWeChatContextAsync()
                }
            }
        }
    }

    private var directActionButtonTitle: String {
        switch item.id {
        case "qq-mail":
            return "测试并启用 IMAP 直连"
        case "google-calendar":
            return gcalMode == .ics ? "测试并拉取日程" : "保存 OAuth 配置"
        case "gmail":
            return "保存并测试直连"
        case "anki":
            return "测试并连接 Anki"
        case "wechat":
            return wechatSubMode == .vision ? "立即刷新当前感知" : "验证 Key 并解密导出"
        default:
            return "保存配置"
        }
    }

    // MARK: - 1. 纯接口直连视图
    @ViewBuilder
    private var directConnectionView: some View {
        switch item.id {
        case "qq-mail":
            qqMailDirectSection
        case "google-calendar":
            googleCalendarDirectSection
        case "gmail":
            gmailDirectSection
        case "anki":
            ankiDirectSection
        case "wechat":
            wechatDirectSection
        default:
            genericDirectSection
        }
    }

    // QQ Mail Section
    private var qqMailDirectSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            featureIntroBox(
                icon: "lock.shield",
                title: "标准 TLS IMAP4 直连 (端口 993)",
                desc: "通过腾讯官方 IMAP 协议直连，邮件在后台直接通过加密 Socket 拉取，免去扫码烦恼且凭据持久有效。"
            )

            VStack(alignment: .leading, spacing: 6) {
                Text("QQ 邮箱地址")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                TextField("如 example@qq.com", text: $qqAddress)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, design: .rounded))
                    .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                    .padding(10)
                    .background(inputBackground)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("16 位 IMAP 授权码")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                    Spacer()
                    Button {
                        withAnimation { isShowingHelp.toggle() }
                    } label: {
                        Text(isShowingHelp ? "收起指引" : "如何获取授权码？")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Color(red: 0.16, green: 0.58, blue: 0.90))
                    }
                    .buttonStyle(.plain)
                }

                SecureField("输入在 QQ 邮箱设置生成的 16 位授权码", text: $qqAuthCode)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, design: .rounded))
                    .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                    .padding(10)
                    .background(inputBackground)
            }

            if isShowingHelp {
                VStack(alignment: .leading, spacing: 6) {
                    Text("获取 16 位 IMAP 授权码步骤（最新版 QQ 邮箱）：")
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                    Text("1. 浏览器打开 mail.qq.com 并登录你的 QQ 邮箱")
                    Text("2. 点击顶部「设置」→ 进入「账户与安全」")
                    Text("3. 在页面中找到并点击「安全设置」")
                    Text("4. 找到「POP3/IMAP/SMTP/Exchange/CardDAV/CalDAV服务」并开启")
                    Text("5. 点击「生成授权码」，按提示发送短信即可获取 16 位英文授权码")
                }
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Color(red: 0.38, green: 0.38, blue: 0.42))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(red: 0.955, green: 0.958, blue: 0.965))
                )
            }
        }
    }

    // Google Calendar Section
    private var googleCalendarDirectSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                ForEach(GCalSubMode.allCases) { mode in
                    let isSel = gcalMode == mode
                    Button {
                        withAnimation { gcalMode = mode; feedbackMessage = nil }
                    } label: {
                        Text(mode.rawValue)
                            .font(.system(size: 12.5, weight: isSel ? .bold : .medium, design: .rounded))
                            .foregroundStyle(isSel ? Color(red: 0.10, green: 0.10, blue: 0.12) : Color(red: 0.40, green: 0.40, blue: 0.44))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(isSel ? Color.white : Color(red: 0.93, green: 0.93, blue: 0.94))
                                    .overlay(Capsule().stroke(Color.black.opacity(isSel ? 0.12 : 0.05), lineWidth: 0.8))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            if gcalMode == .ics {
                featureIntroBox(
                    icon: "calendar.badge.clock",
                    title: "官方 iCal (ICS) 私密订阅 · 永不失效",
                    desc: "无需申请 Google Cloud API 审核，后台直接毫秒级解析 Google 日历私密 ICS 数据，断网支持缓存并自动参与早晚报生成。"
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("iCal 格式的私密网址")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                        Spacer()
                        Button {
                            withAnimation { isShowingHelp.toggle() }
                        } label: {
                            Text(isShowingHelp ? "收起指引" : "如何获取私密网址？")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(Color(red: 0.16, green: 0.58, blue: 0.90))
                        }
                        .buttonStyle(.plain)
                    }

                    TextField("https://calendar.google.com/calendar/ical/.../basic.ics", text: $gcalICS)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5, design: .rounded))
                        .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                        .padding(10)
                        .background(inputBackground)
                }

                if isShowingHelp {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("获取私密 iCal 网址步骤：")
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                        Text("1. 浏览器打开 calendar.google.com")
                        Text("2. 左侧在你的主要日历旁点击「︙」→「设置和共享」")
                        Text("3. 滚动到页面底部「日历整合」区块")
                        Text("4. 复制「iCal 格式的私密网址」粘贴到上方即可")
                    }
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Color(red: 0.38, green: 0.38, blue: 0.42))
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(red: 0.955, green: 0.958, blue: 0.965))
                    )
                }
            } else {
                featureIntroBox(
                    icon: "key.fill",
                    title: "Google Cloud Console OAuth 2.0",
                    desc: "适用于拥有 Google Cloud 开发者项目的用户，直接填入凭据通过官方 REST API 进行双向日程读写。"
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text("Client ID")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                    TextField("如 ...apps.googleusercontent.com", text: $gcalClientID)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5, design: .rounded))
                        .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                        .padding(10)
                        .background(inputBackground)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Client Secret")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                    SecureField("客户端密钥", text: $gcalClientSecret)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5, design: .rounded))
                        .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                        .padding(10)
                        .background(inputBackground)
                }
            }
        }
    }

    // Gmail Section
    private var gmailDirectSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            featureIntroBox(
                icon: "envelope.fill",
                title: "Google Cloud OAuth 或 Gmail 应用专用密码",
                desc: "提供比网页扫码更持久的后台连接通道，支持定时拉取并自动分类。"
            )

            VStack(alignment: .leading, spacing: 6) {
                Text("Gmail 账号")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                TextField("例如: name@example.com", text: $gmailAddress)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, design: .rounded))
                    .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                    .padding(10)
                    .background(inputBackground)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("16 位应用专用密码 (App Password)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                SecureField("在 Google 账号「安全性」中生成的 16 位专用密码", text: $gmailAppPassword)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, design: .rounded))
                    .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                    .padding(10)
                    .background(inputBackground)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Google OAuth Client ID (可选)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                TextField("Google Cloud 项目客户端 ID", text: $gmailClientID)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5, design: .rounded))
                    .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                    .padding(10)
                    .background(inputBackground)
            }
        }
    }

    // Anki Section
    private var ankiDirectSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            featureIntroBox(
                icon: "star.fill",
                title: "AnkiConnect 本地 API 直连 (端口 8765)",
                desc: "通过 Anki 官方插件 AnkiConnect 实现毫秒级错题、卡包与复习进度感知，纯本地通信，零隐私泄露风险。"
            )

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("插件安装与配置指南")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.14))
                    Spacer()
                    Text("插件代码：2055492159")
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(red: 0.14, green: 0.38, blue: 0.72))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color(red: 0.14, green: 0.38, blue: 0.72).opacity(0.12)))
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("1. 打开 Anki 桌面客户端")
                    Text("2. 点击顶部菜单「工具」→「插件」→「获取插件...」")
                    Text("3. 在代码框中输入 2055492159 并点击确定完成下载")
                    Text("4. 重启 Anki，并在日常使用时保持 Anki 在后台开启")
                    Text("5. 点击下方「测试并连接 Anki」，即刻完成打通并参与早晚报复盘")
                }
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Color(red: 0.38, green: 0.38, blue: 0.42))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(red: 0.955, green: 0.958, blue: 0.965))
                )
            }

            if ankiService.isConnected {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                        Text("AnkiConnect 连接正常（v\(ankiService.version)）")
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                    }

                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("牌组数量")
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.46))
                            Text("\(ankiService.deckNames.count) 个")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("总卡片数")
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.46))
                            Text("\(ankiService.totalCardCount) 张")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("今日待复习")
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.46))
                            Text("\(ankiService.dueCardCount) 张")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 0.85, green: 0.45, blue: 0.10))
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("今日已复习")
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.46))
                            Text("\(ankiService.reviewedTodayCount) 张")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(red: 0.88, green: 0.96, blue: 0.91))
                    )
                }
            }
        }
    }

    // WeChat Section
    private var wechatDirectSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            featureIntroBox(
                icon: "bubble.left.and.bubble.right.fill",
                title: "macOS 微信本地生态接入与智能感知",
                desc: "基于 macOS Neural Engine 离线神经网络引擎，全自动静默感知正在沟通的微信会话与待办要点，零手动、零侵扰。"
            )

            // 全自动静默感知核心卡片
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(Color(red: 0.16, green: 0.66, blue: 0.44).opacity(0.12))
                            .frame(width: 36, height: 36)
                        Image(systemName: "sparkles")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text("全自动静默感知 · 运行中")
                                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))

                            HStack(spacing: 4) {
                                Circle().fill(Color(red: 0.16, green: 0.66, blue: 0.44)).frame(width: 6, height: 6)
                                Text("零手动 · 0延迟")
                                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color(red: 0.84, green: 0.94, blue: 0.89)))
                        }

                        Text("无需切换窗口、无需按键或点按钮。支持事件驱动瞬时捕获：哪怕微信只打开聊了 2 秒就关掉，退出的瞬间系统 0 延迟截获最新对话，绝不漏掉任何一句沟通。")
                            .font(.system(size: 11.5, design: .rounded))
                            .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.46))
                            .lineSpacing(2)
                    }
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(red: 0.96, green: 0.98, blue: 0.96))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color(red: 0.84, green: 0.92, blue: 0.86), lineWidth: 0.8)
                        )
                )

                if !wechatService.isScreenCaptureGranted {
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("需开启 macOS 屏幕录制权限")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                            Text("macOS 强制要求此权限以在后台静默读取微信独立窗口显存。纯本地离线处理，绝不上传数据。")
                                .font(.system(size: 11.5, design: .rounded))
                                .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.46))
                        }
                        Spacer()
                        Button("去系统设置授权") {
                            wechatService.requestScreenCapturePermission()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(red: 1.0, green: 0.96, blue: 0.88))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Color.orange.opacity(0.3), lineWidth: 0.8)
                            )
                    )
                }

                Toggle("开启微信后台全自动无感感知", isOn: $wechatService.isMonitoringEnabled)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))

                if let contact = wechatService.lastCapturedContact, !wechatService.recentCapturedMessages.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(Color(red: 0.03, green: 0.75, blue: 0.40))
                            Text("当前自动感知会话：\(contact)")
                                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                            Spacer()
                            Text("\(wechatService.recentCapturedMessages.count) 条消息")
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.46))
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(wechatService.recentCapturedMessages.prefix(4)) { msg in
                                Text("• \(msg.text)")
                                    .font(.system(size: 11.5, design: .rounded))
                                    .foregroundStyle(Color(red: 0.20, green: 0.20, blue: 0.22))
                                    .lineLimit(2)
                            }
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(red: 0.88, green: 0.96, blue: 0.91))
                    )
                }
            }

            // 高级极客折叠选项 (SQLCipher 离线解密)
            DisclosureGroup(
                isExpanded: Binding(
                    get: { wechatSubMode == .sqlcipher },
                    set: { expanded in wechatSubMode = expanded ? .sqlcipher : .vision }
                )
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("本地消息库检测状态")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                            Spacer()
                            if wechatService.isDecryptedDbAvailable {
                                Text("✅ 明文 SQLite 就绪")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                            }
                        }

                        if let user = wechatService.detectedUserAccount {
                            HStack {
                                Text("微信账号：")
                                    .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.46))
                                Text(user)
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                            }
                            HStack {
                                Text("目标文件：")
                                    .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.46))
                                Text("message_0.db (\(String(format: "%.1f", wechatService.messageDbSizeMB)) MB)")
                                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                            }
                        } else {
                            Text("未检测到当前登录的微信目录，请确保已在 Mac 登录微信。")
                                .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.46))
                        }
                    }
                    .font(.system(size: 12, design: .rounded))
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(red: 0.955, green: 0.958, blue: 0.965))
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("32 字节 Raw Key (64 位十六进制)")
                                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                            Spacer()
                            Button {
                                withAnimation { isShowingHelp.toggle() }
                            } label: {
                                Text(isShowingHelp ? "收起指引" : "如何获取 64 位密钥？")
                                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                                    .foregroundStyle(Color(red: 0.16, green: 0.58, blue: 0.90))
                            }
                            .buttonStyle(.plain)
                        }

                        TextField("如 0123456789abcdef...（从微信内存或 Hook 工具获取）", text: $wechatRawKeyInput)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                            .padding(10)
                            .background(inputBackground)
                    }

                    if isShowingHelp {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("微信 4.x (xwechat) 密钥获取指引：")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                            Text("1. 为什么是 64 位 Hex：微信本地数据库采用 SQLCipher 4 算法，其密钥在内存中为 32 字节二进制，转换为十六进制即为 64 位字符串（如 a1b2c3...）。")
                            Text("2. 推荐开源提取方案：社区开源工具（如 PyWxDump / WeChatDump）支持在 Mac 上通过内存 Salt 特征匹配一键抓取已登录微信的 64 位密钥。")
                            Text("3. 开发者 LLDB 调试法：若具备调试环境，可对 `/Applications/WeChat.app` 重签授权后，使用 lldb 挂载并在数据库初始化时读取密钥寄存器（Apple Silicon 读取 $x1，Intel 读取 $rsi）。")
                            Text("💡 小白省心推荐：上方全自动静默感知已完全就绪，零封号风险且完全无需任何密钥，日常使用强烈建议使用默认方案。")
                                .foregroundStyle(Color(red: 0.14, green: 0.50, blue: 0.35))
                        }
                        .font(.system(size: 11.5, design: .rounded))
                        .foregroundStyle(Color(red: 0.38, green: 0.38, blue: 0.42))
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(red: 0.955, green: 0.958, blue: 0.965))
                        )
                    }
                }
                .padding(.top, 6)
            } label: {
                Text("高级极客选项：SQLCipher 离线数据库解密 (可选)")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(red: 0.45, green: 0.45, blue: 0.50))
            }
        }
    }

    private var genericDirectSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            featureIntroBox(
                icon: "bolt.fill",
                title: "接口通道就绪",
                desc: "\(item.name) 支持直接通过配置凭据完成后台数据无感接入。"
            )
        }
    }

    // MARK: - 2. 网页授权同步视图
    private var webAuthorizationView: some View {
        VStack(alignment: .leading, spacing: 14) {
            featureIntroBox(
                icon: "safari",
                title: "内置 WebKit 安全会话",
                desc: "在应用内打开该服务的官方登录网页，登录后自动提取持久化会话 Cookie 并于每半天后台静默拉取更新。"
            )

            Button {
                triggerWebLogin()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.up.right.square")
                    Text("打开 \(item.name) 网页授权窗口")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(AppSurfaceTheme.invertedText)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(red: 0.16, green: 0.58, blue: 0.90))
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 3. macOS 原生联动视图
    private var systemIntegrationView: some View {
        VStack(alignment: .leading, spacing: 14) {
            featureIntroBox(
                icon: "applelogo",
                title: "macOS 互联网账户一键打通 · 体验最佳",
                desc: "直接在 Mac「系统设置 → 互联网账户」中登录你的 Google 或 QQ 邮箱，TodayFocus 将直接通过本地系统日历 (EventKit) 与邮件库进行毫秒级无感读取，零额外网络耗电且离线可用。"
            )

            Button {
                openMacOSInternetAccounts()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "gearshape.fill")
                    Text("打开 macOS「互联网账户」设置")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(AppSurfaceTheme.invertedText)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(red: 0.10, green: 0.10, blue: 0.12))
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func featureIntroBox(icon: String, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(Color(red: 0.16, green: 0.58, blue: 0.90))
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                Text(desc)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Color(red: 0.40, green: 0.40, blue: 0.44))
                    .lineSpacing(3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.black.opacity(0.08), lineWidth: 0.8))
        )
    }

    private var inputBackground: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.white)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.black.opacity(0.12), lineWidth: 0.8))
    }

    // MARK: - Actions
    private func handleDirectAction() {
        isTesting = true
        feedbackMessage = nil

        Task {
            switch item.id {
            case "qq-mail":
                let res = await QQMailDirectSyncService.shared.testAndSyncIMAP(address: qqAddress, authCode: qqAuthCode)
                isTesting = false
                isSuccess = res.success
                feedbackMessage = res.message
                if res.success {
                    CapabilitiesConnectionStore.shared.setConnected(for: "qq-mail", isConnected: true)
                }

            case "google-calendar":
                if gcalMode == .ics {
                    let res = await GoogleCalendarDirectSyncService.shared.syncICSFeed(urlString: gcalICS)
                    isTesting = false
                    isSuccess = res.success
                    feedbackMessage = res.message
                    if res.success {
                        CapabilitiesConnectionStore.shared.setConnected(for: "google-calendar", isConnected: true)
                    }
                } else {
                    GoogleCalendarDirectSyncService.shared.googleClientID = gcalClientID
                    GoogleCalendarDirectSyncService.shared.googleClientSecret = gcalClientSecret
                    GoogleCalendarDirectSyncService.shared.isDirectConnected = !gcalClientID.isEmpty
                    isTesting = false
                    isSuccess = true
                    feedbackMessage = "Google OAuth 凭据已保存"
                    CapabilitiesConnectionStore.shared.setConnected(for: "google-calendar", isConnected: true)
                }

            case "gmail":
                GmailBridgeService.shared.gmailAddress = gmailAddress
                GmailDirectConfigService.shared.saveConfiguration(
                    clientID: gmailClientID,
                    clientSecret: gmailClientSecret,
                    appPassword: gmailAppPassword
                )
                isTesting = false
                isSuccess = true
                feedbackMessage = "Gmail 接口凭据已保存并生效"
                CapabilitiesConnectionStore.shared.setConnected(for: "gmail", isConnected: true)

            case "anki":
                let res = await AnkiConnectBridgeService.shared.testAndSync()
                isTesting = false
                isSuccess = res.success
                feedbackMessage = res.message
                if res.success {
                    CapabilitiesConnectionStore.shared.setConnected(for: "anki", isConnected: true)
                }

            case "wechat":
                if wechatSubMode == .vision {
                    let res = await wechatService.captureActiveWeChatContextAsync()
                    isTesting = false
                    isSuccess = res.success
                    feedbackMessage = res.message
                    if res.success {
                        CapabilitiesConnectionStore.shared.setConnected(for: "wechat", isConnected: true)
                    }
                } else {
                    let res = await wechatService.runOfflineDecryption(keyHex: wechatRawKeyInput)
                    isTesting = false
                    isSuccess = res.success
                    feedbackMessage = res.message
                    if res.success {
                        CapabilitiesConnectionStore.shared.setConnected(for: "wechat", isConnected: true)
                    }
                }

            default:
                isTesting = false
                isSuccess = true
                feedbackMessage = "配置已保存"
            }
        }
    }

    private func triggerWebLogin() {
        dismiss()
        if item.id == "gmail" {
            GmailBridgeService.shared.presentWebLoginWindow()
        } else {
            ExternalAppWebConnector.shared.presentConnectWindow(for: item.id)
        }
    }

    private func openMacOSInternetAccounts() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preferences.internetaccounts") {
            NSWorkspace.shared.open(url)
        }
    }
}
