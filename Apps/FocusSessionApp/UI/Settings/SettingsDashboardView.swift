import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case whiteNoise
    case blocker
    case aiSupervision
    case perception
    case ecosystem

    var id: String { rawValue }
}

/// 全局设置视图（一、二、三级渐进式层钻架构）
struct SettingsDashboardView: View {
    enum SettingsRoute: Equatable {
        // Level 1 Root
        case root

        // Level 2: 能力与连接
        case connectApps
        case devices
        case skills
        case chatTools

        // Level 2 & Level 3: 智能感知与简报
        case aiSupervision
        case aiSupervisionEngine      // Level 3
        case aiSupervisionSampling    // Level 3
        case perception
        case perceptionDetail         // Level 3
        case briefingSchedule
        case briefingRulesDetail      // Level 3
        case agentObservability       // Level 2: Agent 可观测性看板
        case mcpServers               // Level 2: 标准 MCP 工具生态与动态发现

        // Level 2 & Level 3: 专注与健康守护
        case blocker
        case whiteNoise
        case healthReminders
        case healthReminderKegel      // Level 3
        case healthReminderWater      // Level 3

        // Level 2: 通用偏好
        case startup
    }

    @StateObject private var viewModel: SettingsViewModel
    @StateObject private var whiteNoiseViewModel: WhiteNoiseViewModel
    @StateObject private var blockerViewModel: BlockerViewModel
    @State private var route: SettingsRoute = .root

    init(
        viewModel: SettingsViewModel,
        whiteNoiseViewModel: WhiteNoiseViewModel? = nil,
        blockerViewModel: BlockerViewModel? = nil,
        initialTab: SettingsTab = .general
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        _whiteNoiseViewModel = StateObject(wrappedValue: whiteNoiseViewModel ?? WhiteNoiseViewModel())
        _blockerViewModel = StateObject(wrappedValue: blockerViewModel ?? BlockerViewModel())

        let resolvedTab = ProcessInfo.processInfo.environment["FOCUSSESSION_INITIAL_SETTINGS_TAB"].flatMap {
            SettingsTab(rawValue: $0)
        } ?? initialTab

        let initialRoute: SettingsRoute
        switch resolvedTab {
        case .general:
            initialRoute = .root
        case .whiteNoise:
            initialRoute = .whiteNoise
        case .blocker:
            initialRoute = .blocker
        case .aiSupervision:
            initialRoute = .aiSupervision
        case .perception:
            initialRoute = .perception
        case .ecosystem:
            initialRoute = .connectApps
        }
        _route = State(initialValue: initialRoute)
    }

    var body: some View {
        ZStack {
            AppCanvasBackground()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .font(.callout)
                            .foregroundStyle(AppDangerPalette.text)
                    }

                    contentForCurrentRoute
                }
                .frame(maxWidth: 760, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, 28)
                .padding(.top, 20)
                .padding(.bottom, 40)
            }
        }
    }

    @ViewBuilder
    private var contentForCurrentRoute: some View {
        switch route {
        case .root:
            level1RootView

        // MARK: Level 2 — 能力与连接
        case .connectApps:
            ConnectAppsDetailView {
                navigateBack(to: .root)
            }
        case .devices:
            ConnectedDevicesDetailView {
                navigateBack(to: .root)
            }
        case .skills:
            SkillsCatalogDetailView {
                navigateBack(to: .root)
            }
        case .chatTools:
            ConnectedChatToolsDetailView {
                navigateBack(to: .root)
            }

        // MARK: Level 2 & Level 3 — AI 视觉监督与感知
        case .aiSupervision:
            aiSupervisionLevel2View
        case .aiSupervisionEngine, .aiSupervisionSampling:
            aiSupervisionLevel3View
        case .perception:
            perceptionLevel2View
        case .perceptionDetail:
            perceptionLevel3View
        case .briefingSchedule:
            briefingScheduleLevel2View
        case .briefingRulesDetail:
            briefingRulesLevel3View
        case .agentObservability:
            agentObservabilityLevel2View
        case .mcpServers:
            mcpServersLevel2View

        // MARK: Level 2 & Level 3 — 专注与健康守护
        case .blocker:
            blockerLevel2View
        case .whiteNoise:
            whiteNoiseLevel2View
        case .healthReminders:
            healthRemindersLevel2View
        case .healthReminderKegel:
            healthReminderLevel3DetailView(isKegel: true)
        case .healthReminderWater:
            healthReminderLevel3DetailView(isKegel: false)

        // MARK: Level 2 — 启动与界面偏好
        case .startup:
            startupLevel2View
        }
    }

    private func navigate(to target: SettingsRoute) {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
            route = target
        }
    }

    private func navigateBack(to target: SettingsRoute) {
        withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
            route = target
        }
    }

    // MARK: - Shared UI Components

    private func settingsGroupCard<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)
                .padding(.horizontal, 2)

            VStack(spacing: 0) {
                content()
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 6)
            .background(settingsCardSurface)
        }
    }

    private var settingsCardSurface: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(Color.white.opacity(0.78))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.white.opacity(0.9), lineWidth: 1)
            )
            .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.045), radius: 12, x: 0, y: 4)
    }

    private var rowDivider: some View {
        Divider()
            .overlay(AppSurfaceTheme.sandBorder.opacity(0.38))
    }

    private func drillDownRow(
        title: String,
        subtitle: String,
        badgeText: String? = nil,
        isBadgeHighlighted: Bool = false,
        target: SettingsRoute
    ) -> some View {
        Button {
            navigate(to: target)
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

                if let badgeText {
                    Text(badgeText)
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(
                            isBadgeHighlighted
                                ? Color(red: 0.16, green: 0.66, blue: 0.44)
                                : AppSurfaceTheme.secondaryText
                        )
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(
                                    isBadgeHighlighted
                                        ? Color(red: 0.84, green: 0.94, blue: 0.89)
                                        : Color.black.opacity(0.05)
                                )
                        )
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppSurfaceTheme.mutedText)
            }
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func backButtonHeader(
        title: String,
        subtitle: String? = nil,
        backTarget: SettingsRoute
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Button {
                navigateBack(to: backTarget)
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

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
            }
        }
    }

    // MARK: - Level 1: 设置主视图

    private var level1RootView: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(AppText.tr("app.section.settings.title"))
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)
                .padding(.horizontal, 2)

            // 1. 能力与连接（与参考图 1 完全一致）
            CapabilitiesAndConnectionsSectionCard { capRoute in
                switch capRoute {
                case .root:
                    navigate(to: .root)
                case .connectApps:
                    navigate(to: .connectApps)
                case .devices:
                    navigate(to: .devices)
                case .skills:
                    navigate(to: .skills)
                case .chatTools:
                    navigate(to: .chatTools)
                }
            }

            // 2. 智能感知与早晚报
            settingsGroupCard(title: "智能感知与简报") {
                drillDownRow(
                    title: "AI 视觉监督",
                    subtitle: "专注期间通过本地 Ollama 或云端多模态模型研判屏幕专注状态",
                    badgeText: viewModel.preferences.aiVisionEnabled ? "已开启" : "未开启",
                    isBadgeHighlighted: viewModel.preferences.aiVisionEnabled,
                    target: .aiSupervision
                )

                rowDivider

                drillDownRow(
                    title: "全天候跨应用感知",
                    subtitle: "无感记录文献阅读、代码开发与课程进度，支撑每日记忆沉淀",
                    badgeText: "在线",
                    isBadgeHighlighted: true,
                    target: .perception
                )

                rowDivider

                drillDownRow(
                    title: "早晚报与自动归档",
                    subtitle: "06:00 晨间早报 · 22:00 夜间晚报与每日记忆自动归档 · Gmail 12h 扫描",
                    badgeText: "06:00 / 22:00",
                    isBadgeHighlighted: false,
                    target: .briefingSchedule
                )

                rowDivider

                drillDownRow(
                    title: "Agent 可观测性看板",
                    subtitle: "查看视觉快路径命中率、Pass^5 可靠性、KV Cache 遥测与睡眠学习回滚",
                    badgeText: "Pass^5 \(Int(AIVisionCoordinator.shared.observabilityMetrics.passPower5Reliability * 100))%",
                    isBadgeHighlighted: true,
                    target: .agentObservability
                )

                rowDivider

                drillDownRow(
                    title: "MCP 工具生态与动态发现",
                    subtitle: "基于 JSON-RPC 2.0 管理 Anki/搜索/日历内置适配器与外部 HTTP MCP Server",
                    badgeText: "\(MCPClientHub.shared.discoveredTools.count) 工具",
                    isBadgeHighlighted: !MCPClientHub.shared.discoveredTools.isEmpty,
                    target: .mcpServers
                )
            }

            // 3. 专注与自律守护
            settingsGroupCard(title: "专注与健康守护") {
                drillDownRow(
                    title: "防分心屏蔽",
                    subtitle: "管理专注期间自动拦截的软件与娱乐网站黑名单",
                    target: .blocker
                )

                rowDivider

                drillDownRow(
                    title: "白噪音与环境声场",
                    subtitle: "配置专注背景音、雨声白噪音与计时提示音偏好",
                    target: .whiteNoise
                )

                rowDivider

                drillDownRow(
                    title: "健康节律提醒",
                    subtitle: "智能习惯自适应提醒 · 提肛运动与喝水定时打卡",
                    badgeText: (viewModel.preferences.kegelReminderEnabled || viewModel.preferences.waterReminderEnabled) ? "运行中" : "已关闭",
                    isBadgeHighlighted: viewModel.preferences.kegelReminderEnabled || viewModel.preferences.waterReminderEnabled,
                    target: .healthReminders
                )
            }

            // 4. 通用偏好
            settingsGroupCard(title: "通用偏好") {
                drillDownRow(
                    title: "启动与计划展示",
                    subtitle: "设置应用启动默认进入的页面与计划子任务展开方式",
                    badgeText: viewModel.preferences.launchSection.title,
                    target: .startup
                )
            }
        }
    }

    // MARK: - Level 2 & Level 3: AI 视觉监督

    private var aiSupervisionLevel2View: some View {
        VStack(alignment: .leading, spacing: 18) {
            backButtonHeader(
                title: "AI 视觉监督",
                subtitle: "在专注进行时，由多模态视觉大模型根据屏幕画面研判是否处于目标心流状态",
                backTarget: .root
            )

            // Master Toggle Card
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("开启 AI 屏幕专注实时审计")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text("开启后将在专注期间按设定间隔抽帧分析，不会上传无关隐私内容")
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { viewModel.preferences.aiVisionEnabled },
                    set: { viewModel.setAIVisionEnabled($0) }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(AppSurfaceTheme.coralClay)
            }
            .padding(22)
            .background(settingsCardSurface)

            // Drill-down into Level 3 Engine & Sampling settings
            settingsGroupCard(title: "模型引擎与采样策略") {
                drillDownRow(
                    title: "推理引擎与 API 配置",
                    subtitle: viewModel.preferences.aiVisionEngineType == "cloud"
                        ? "当前使用云端 API (\(viewModel.preferences.aiVisionCloudModel))"
                        : "当前使用本地 Ollama 视觉引擎 (\(viewModel.preferences.aiVisionLocalModel))",
                    badgeText: viewModel.preferences.aiVisionEngineType == "cloud" ? "云端引擎" : "本地引擎",
                    isBadgeHighlighted: true,
                    target: .aiSupervisionEngine
                )

                rowDivider

                drillDownRow(
                    title: "采样频率与防抖灵敏度",
                    subtitle: "抽帧间隔 \(Int(viewModel.preferences.aiVisionSamplingIntervalSeconds)) 秒 · 连续分心判定阈值 \(viewModel.preferences.aiVisionDebounceThreshold) 次",
                    target: .aiSupervisionSampling
                )
            }
        }
    }

    private var aiSupervisionLevel3View: some View {
        VStack(alignment: .leading, spacing: 18) {
            backButtonHeader(
                title: route == .aiSupervisionEngine ? "推理引擎与 API 配置" : "采样频率与防抖灵敏度",
                subtitle: "调整视觉大模型连接参数、本地/云端切换与隐私排除应用列表",
                backTarget: .aiSupervision
            )

            AIVisionSettingsView(viewModel: viewModel)
        }
    }

    // MARK: - Level 2 & Level 3: 全天候跨应用感知

    private var perceptionLevel2View: some View {
        VStack(alignment: .leading, spacing: 18) {
            backButtonHeader(
                title: "全天候跨应用感知",
                subtitle: "自动感知阅读的论文 PDF、代码工程与网页材料，每晚 22:00 聚合沉淀至每日记忆",
                backTarget: .root
            )

            settingsGroupCard(title: "感知引擎与权限配置") {
                drillDownRow(
                    title: "三级感知架构与隐私白名单",
                    subtitle: "查看 JXA 原生桥接、辅助功能窗口标题与 Vision OCR 兜底状态，管理排除应用",
                    badgeText: "配置详情",
                    isBadgeHighlighted: true,
                    target: .perceptionDetail
                )
            }
        }
    }

    private var perceptionLevel3View: some View {
        VStack(alignment: .leading, spacing: 18) {
            backButtonHeader(
                title: "三级感知架构与隐私白名单",
                subtitle: "管理跨 App 学习感知开关、系统授权状态与隐私排除规则",
                backTarget: .perception
            )

            PerceptionSettingsView()
        }
    }

    // MARK: - Level 2: Agent 可观测性看板 & 标准 MCP 工具生态

    private var agentObservabilityLevel2View: some View {
        VStack(alignment: .leading, spacing: 18) {
            backButtonHeader(
                title: "Agent 可观测性看板",
                subtitle: "实时监控视觉快路径命中率、Pass^5 业务可靠性、LLM 延迟/缓存遥测与记忆睡眠学习回滚",
                backTarget: .root
            )

            AgentObservabilityDashboardView(compact: false)
        }
    }

    private var mcpServersLevel2View: some View {
        VStack(alignment: .leading, spacing: 18) {
            backButtonHeader(
                title: "MCP 工具生态与动态发现",
                subtitle: "管理内置生态 MCP 适配器与外部 Streamable HTTP MCP Server，动态向参谋 Agent 暴露工具",
                backTarget: .root
            )

            MCPServersSettingsView()
        }
    }

    // MARK: - Level 2 & Level 3: 早晚报与自动归档

    private var briefingScheduleLevel2View: some View {
        VStack(alignment: .leading, spacing: 18) {
            backButtonHeader(
                title: "早晚报与自动归档",
                subtitle: "管理 Today 每日早晚简报生成时刻、Gmail 自动扫描周期与每日记忆归档规则",
                backTarget: .root
            )

            settingsGroupCard(title: "定时任务与调度规则") {
                drillDownRow(
                    title: "06:00 晨间早报 & 22:00 夜间晚报规则",
                    subtitle: "查看早晚报数据源、22:00 每日记忆自动归档逻辑与 Gmail 12 小时周期扫描详情",
                    badgeText: "已启用",
                    isBadgeHighlighted: true,
                    target: .briefingRulesDetail
                )
            }
        }
    }

    private var briefingRulesLevel3View: some View {
        VStack(alignment: .leading, spacing: 18) {
            backButtonHeader(
                title: "早晚报与记忆归档规则",
                subtitle: "Today 全自动日程梳理、邮件降噪与夜间记忆沉淀流水线",
                backTarget: .briefingSchedule
            )

            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("06:00 晨间早报")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text("每天早上 06:00 自动结合昨日工作台进度、Gmail 学术/考务邮件、Apple 日历与提醒事项生成当日优先行动清单。")
                        .font(.system(size: 13.5, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .lineSpacing(4)
                }

                Divider().overlay(AppSurfaceTheme.sandBorder.opacity(0.4))

                VStack(alignment: .leading, spacing: 6) {
                    Text("22:00 夜间晚报与每日记忆归档")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text("每晚 22:00 自动汇总全天专注投入、跨软件推进节点与晚间最新邮件，生成夜间晚报并同步归档至「记忆 -> 每日记忆」文件夹。")
                        .font(.system(size: 13.5, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .lineSpacing(4)
                }

                Divider().overlay(AppSurfaceTheme.sandBorder.opacity(0.4))

                VStack(alignment: .leading, spacing: 6) {
                    Text("Gmail 每 12 小时后台扫描")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text("定期后台同步已授权的 Gmail 邮箱，自动识别关键日程节点与跟进事项，并将推广和低优推送归入静默降噪区。")
                        .font(.system(size: 13.5, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .lineSpacing(4)
                }
            }
            .padding(24)
            .background(settingsCardSurface)
        }
    }

    // MARK: - Level 2: 防分心屏蔽 & 白噪音

    private var blockerLevel2View: some View {
        VStack(alignment: .leading, spacing: 18) {
            backButtonHeader(
                title: "防分心屏蔽",
                subtitle: "管理专注期间的应用与网站防分心拦截规则",
                backTarget: .root
            )

            BlockerSettingsView(viewModel: blockerViewModel)
        }
    }

    private var whiteNoiseLevel2View: some View {
        VStack(alignment: .leading, spacing: 18) {
            backButtonHeader(
                title: "白噪音与环境声场",
                subtitle: "调整专注背景声、提示音与混音音量偏好",
                backTarget: .root
            )

            WhiteNoiseDashboardView(viewModel: whiteNoiseViewModel)
        }
    }

    // MARK: - Level 2 & Level 3: 健康节律提醒

    private var healthRemindersLevel2View: some View {
        VStack(alignment: .leading, spacing: 18) {
            backButtonHeader(
                title: "健康节律提醒",
                subtitle: "无论是否开启专注，应用打开期间均全程持续运行提醒，智能记忆打卡习惯并自适应优化节律",
                backTarget: .root
            )

            // Adaptive master card
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("智能习惯自适应提醒")
                            .font(.system(size: 15.5, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                        Text("推荐")
                            .font(.system(size: 10.5, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.green.opacity(0.16)))
                            .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                    }
                    Text("根据点击「已经提肛 / 已经喝水」的频率，动态微调提醒间隔，减少打扰")
                        .font(.system(size: 12.5, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { viewModel.isHealthReminderAdaptiveEnabled },
                    set: { viewModel.setHealthReminderAdaptiveEnabled($0) }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(AppSurfaceTheme.coralClay)
            }
            .padding(22)
            .background(settingsCardSurface)

            // Level 2 -> Level 3 drill-down rows for Kegel & Water reminders
            settingsGroupCard(title: "单项提醒配置") {
                drillDownRow(
                    title: "提肛运动提醒",
                    subtitle: "基准间隔 \(viewModel.preferences.kegelReminderIntervalMinutes) 分钟 · 今日已打卡 \(viewModel.todayKegelCount) 次",
                    badgeText: viewModel.preferences.kegelReminderEnabled ? "已开启" : "已关闭",
                    isBadgeHighlighted: viewModel.preferences.kegelReminderEnabled,
                    target: .healthReminderKegel
                )

                rowDivider

                drillDownRow(
                    title: "喝水提醒",
                    subtitle: "基准间隔 \(viewModel.preferences.waterReminderIntervalMinutes) 分钟 · 今日已打卡 \(viewModel.todayWaterCount) 次",
                    badgeText: viewModel.preferences.waterReminderEnabled ? "已开启" : "已关闭",
                    isBadgeHighlighted: viewModel.preferences.waterReminderEnabled,
                    target: .healthReminderWater
                )
            }
        }
    }

    private func healthReminderLevel3DetailView(isKegel: Bool) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            backButtonHeader(
                title: isKegel ? "提肛运动提醒" : "喝水提醒",
                subtitle: "调整基准提醒间隔、测试全屏弹窗通知与查看自适应节律",
                backTarget: .healthReminders
            )

            VStack(alignment: .leading, spacing: 14) {
                if isKegel {
                    HealthReminderRow(
                        icon: "💪",
                        name: "提肛运动",
                        isEnabled: viewModel.preferences.kegelReminderEnabled,
                        intervalMinutes: viewModel.preferences.kegelReminderIntervalMinutes,
                        adaptiveInterval: viewModel.adaptiveKegelIntervalMinutes,
                        isAdaptiveEnabled: viewModel.isHealthReminderAdaptiveEnabled,
                        todayCount: viewModel.todayKegelCount,
                        nextReminderFormatted: viewModel.nextKegelTimeFormatted,
                        minInterval: 15,
                        maxInterval: 120,
                        intervalStep: 15,
                        onToggle: { viewModel.setKegelReminderEnabled($0) },
                        onUpdateInterval: { viewModel.updateKegelReminderIntervalMinutes($0) },
                        onTest: { viewModel.triggerTestKegelReminder() }
                    )
                } else {
                    HealthReminderRow(
                        icon: "💧",
                        name: "喝水提醒",
                        isEnabled: viewModel.preferences.waterReminderEnabled,
                        intervalMinutes: viewModel.preferences.waterReminderIntervalMinutes,
                        adaptiveInterval: viewModel.adaptiveWaterIntervalMinutes,
                        isAdaptiveEnabled: viewModel.isHealthReminderAdaptiveEnabled,
                        todayCount: viewModel.todayWaterCount,
                        nextReminderFormatted: viewModel.nextWaterTimeFormatted,
                        minInterval: 15,
                        maxInterval: 120,
                        intervalStep: 15,
                        onToggle: { viewModel.setWaterReminderEnabled($0) },
                        onUpdateInterval: { viewModel.updateWaterReminderIntervalMinutes($0) },
                        onTest: { viewModel.triggerTestWaterReminder() }
                    )
                }
            }
            .padding(22)
            .background(settingsCardSurface)
        }
    }

    // MARK: - Level 2: 启动与计划展示

    private var startupLevel2View: some View {
        VStack(alignment: .leading, spacing: 18) {
            backButtonHeader(
                title: "启动与计划展示",
                subtitle: AppText.tr("Pick the section the app should land on when there is no explicit launch override."),
                backTarget: .root
            )

            StartupSection(viewModel: viewModel)
        }
    }
}

private struct StartupSection: View {
    @ObservedObject var viewModel: SettingsViewModel

    private var launchDestinationOptions: [AppDropdownOption<AppSection>] {
        AppSection.launchDestinationSections(on: AppPlatform.current).map { section in
            AppDropdownOption(value: section, title: section.title)
        }
    }

    private var planGoalLaunchExpansionOptions: [AppDropdownOption<PlanGoalLaunchExpansion>] {
        [
            AppDropdownOption(value: .collapsed, title: "Default Collapsed"),
            AppDropdownOption(value: .expanded, title: "Default Expanded")
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Text(AppText.tr("Launch Destination"))
                    .font(.headline)
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                AppDropdownField(
                    selection: viewModel.preferences.launchSection,
                    selectedTitle: viewModel.preferences.launchSection.title,
                    options: launchDestinationOptions,
                    height: 44,
                    cornerRadius: 16,
                    fillColor: AppSurfaceTheme.taskSelectorWarmBorder.opacity(0.035),
                    strokeColor: AppSurfaceTheme.taskSelectorWarmBorder.opacity(0.40),
                    textColor: AppSurfaceTheme.primaryText,
                    glyphColor: AppSurfaceTheme.taskSelectorWarmGlyph,
                    subtitleColor: AppSurfaceTheme.secondaryText,
                    popoverTint: AppSurfacePalette.popoverTint
                ) { section in
                    viewModel.updateLaunchSection(section)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text(AppText.tr("Plan Goal Subtasks"))
                    .font(.headline)
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                AppDropdownField(
                    selection: viewModel.preferences.planGoalLaunchExpansion,
                    selectedTitle: viewModel.preferences.planGoalLaunchExpansion.title,
                    options: planGoalLaunchExpansionOptions,
                    height: 44,
                    cornerRadius: 16,
                    fillColor: AppSurfaceTheme.taskSelectorWarmBorder.opacity(0.035),
                    strokeColor: AppSurfaceTheme.taskSelectorWarmBorder.opacity(0.40),
                    textColor: AppSurfaceTheme.primaryText,
                    glyphColor: AppSurfaceTheme.taskSelectorWarmGlyph,
                    subtitleColor: AppSurfaceTheme.secondaryText,
                    popoverTint: AppSurfacePalette.popoverTint
                ) { expansion in
                    viewModel.updatePlanGoalLaunchExpansion(expansion)
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .topLeading)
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

private struct HealthReminderRow: View {
    let icon: String
    let name: String
    let isEnabled: Bool
    let intervalMinutes: Int
    let adaptiveInterval: Int
    let isAdaptiveEnabled: Bool
    let todayCount: Int
    let nextReminderFormatted: String?
    let minInterval: Int
    let maxInterval: Int
    let intervalStep: Int
    let onToggle: (Bool) -> Void
    let onUpdateInterval: (Int) -> Void
    let onTest: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(icon)
                    .font(.system(size: 20))

                Text(name)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                if isEnabled {
                    HStack(spacing: 6) {
                        Text("· 今日 \(todayCount) 次")
                            .font(.system(size: 12))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)

                        if let next = nextReminderFormatted {
                            Text("· 下次: \(next)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(AppSurfaceTheme.coralClay)
                        }
                    }
                }

                Spacer()

                if isEnabled {
                    Button {
                        onTest()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "bell.badge")
                                .font(.system(size: 10.5))
                            Text("测试弹窗")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(Color.black.opacity(0.04))
                        )
                    }
                    .buttonStyle(.plain)
                }

                Toggle("", isOn: Binding(
                    get: { isEnabled },
                    set: { onToggle($0) }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(AppSurfaceTheme.coralClay)
            }

            if isEnabled {
                HStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Text("基准间隔")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)

                        HStack(spacing: 6) {
                            Button {
                                onUpdateInterval(max(minInterval, intervalMinutes - intervalStep))
                            } label: {
                                Image(systemName: "minus")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(intervalMinutes <= minInterval ? AppSurfaceTheme.mutedText : AppSurfaceTheme.primaryText)
                                    .frame(width: 24, height: 24)
                                    .background(Circle().fill(Color.black.opacity(0.05)))
                            }
                            .buttonStyle(.plain)
                            .disabled(intervalMinutes <= minInterval)

                            Text("\(intervalMinutes) 分钟")
                                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                                .frame(minWidth: 56)

                            Button {
                                onUpdateInterval(min(maxInterval, intervalMinutes + intervalStep))
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(intervalMinutes >= maxInterval ? AppSurfaceTheme.mutedText : AppSurfaceTheme.primaryText)
                                    .frame(width: 24, height: 24)
                                    .background(Circle().fill(Color.black.opacity(0.05)))
                            }
                            .buttonStyle(.plain)
                            .disabled(intervalMinutes >= maxInterval)
                        }
                    }

                    if isAdaptiveEnabled {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Color(red: 0.16, green: 0.66, blue: 0.44))
                            Text("自适应间隔: \(adaptiveInterval) 分钟")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color(red: 0.84, green: 0.94, blue: 0.89)))
                    }
                }
            }
        }
    }
}
