import XCTest
@testable import FocusSession
import FocusSessionCore

@MainActor
final class AppShellViewModelTests: XCTestCase {
    func testDefaultSelectionStartsAtTasks() {
        let viewModel = AppShellViewModel()

        XCTAssertEqual(viewModel.selectedSection, .tasks)
    }

    func testPreferenceLaunchSectionIsUsedWhenConfigurationDoesNotOverride() {
        let suiteName = UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let preferencesStore = AppPreferencesStore(userDefaults: defaults)
        preferencesStore.updateLaunchSection(.tasks)

        let viewModel = AppShellViewModel(preferencesStore: preferencesStore)

        XCTAssertEqual(viewModel.selectedSection, .tasks)
    }

    func testConfigurationLaunchSectionOverridesPreferenceLaunchSection() {
        let suiteName = UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let preferencesStore = AppPreferencesStore(userDefaults: defaults)
        preferencesStore.updateLaunchSection(.tasks)

        let viewModel = AppShellViewModel(
            configuration: AppLaunchConfiguration(
                environment: ["FOCUSSESSION_INITIAL_SECTION": "analytics"]
            ),
            preferencesStore: preferencesStore
        )

        XCTAssertEqual(viewModel.selectedSection, .analytics)
    }

    func testIncomingPlanDeepLinkSelectsPlanSection() {
        let viewModel = AppShellViewModel()

        viewModel.handleIncomingURL(FocusSessionDeepLink.planURL)

        XCTAssertEqual(viewModel.selectedSection, .plan)
    }

    func testIncomingUnknownDeepLinkKeepsCurrentSelection() {
        let viewModel = AppShellViewModel(
            configuration: AppLaunchConfiguration(
                environment: ["FOCUSSESSION_INITIAL_SECTION": "analytics"]
            )
        )

        viewModel.handleIncomingURL(URL(string: "todayfocus://notes")!)

        XCTAssertEqual(viewModel.selectedSection, .analytics)
    }

    func testSectionsExposePrimarySidebarDestinations() {
        XCTAssertEqual(
            AppSection.allCases.map(\.sidebarTitle),
            [
                "主页",
                "今日",
                "规划",
                "专注",
                "白噪音",
                "笔记",
                "记忆",
                "分析",
                "屏蔽",
                "我的",
                "设置"
            ]
        )
    }

    func testSectionTitlesAndSubtitlesAreLocalizedToChinese() {
        XCTAssertEqual(AppSection.home.title, "主页")
        XCTAssertEqual(AppSection.tasks.title, "今日")
        XCTAssertEqual(AppSection.plan.title, "规划")
        XCTAssertEqual(AppSection.currentSession.title, "当前专注")
        XCTAssertEqual(AppSection.analytics.title, "数据分析")
        XCTAssertEqual(AppSection.account.title, "个人主页")
        XCTAssertEqual(AppSection.settings.subtitle, "调整行为与集成功能。")
    }

    func testAppShellRoutesPlanSectionIntoDedicatedDashboard() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appShellFileURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/AppShell/AppShellView.swift")
        let appShellContents = try String(contentsOf: appShellFileURL, encoding: .utf8)

        XCTAssertTrue(
            appShellContents.contains("case .plan"),
            "The app shell should route the new Plan sidebar section."
        )
        XCTAssertTrue(
            appShellContents.contains("PlanDashboardView"),
            "The Plan section should render a dedicated dashboard instead of falling through to an existing screen."
        )
        XCTAssertTrue(
            appShellContents.contains("PlanDashboardView(viewModel: planViewModel, tasksViewModel: tasksViewModel, preferencesStore: preferencesStore)"),
            "The Plan screen should receive the shared tasks view model so it can open the full Today task composer from subtasks."
        )
        XCTAssertTrue(
            appShellContents.contains("case .account"),
            "The app shell should route the new account/profile section."
        )
        XCTAssertTrue(
            appShellContents.contains("AccountDashboardView(viewModel: accountViewModel)"),
            "The account section should render the profile dashboard."
        )
        XCTAssertFalse(
            appShellContents.contains("case .trash"),
            "The trash route should be removed from the app shell."
        )
    }

    func testAppShellPinsAccountAndSettingsToBottomUtilityFooter() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appShellFileURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/AppShell/AppShellView.swift")
        let appShellContents = try String(contentsOf: appShellFileURL, encoding: .utf8)

        XCTAssertTrue(
            appShellContents.contains("ForEach(primarySidebarSections)"),
            "The scrollable sidebar list should render only the primary sections."
        )
        XCTAssertTrue(
            appShellContents.contains("private var primarySidebarSections: [AppSection]"),
            "The app shell should define a dedicated primary section collection instead of relying on allCases for the whole sidebar."
        )
        XCTAssertTrue(
            appShellContents.contains("AppSection.allCases.filter { $0 != .account && $0 != .settings }"),
            "The primary sidebar collection should exclude both Account and Settings so they can render in a fixed footer."
        )
        XCTAssertTrue(
            appShellContents.contains("private var footerSidebarSections: [AppSection]"),
            "The app shell should define a dedicated footer collection for utility destinations."
        )
        XCTAssertTrue(
            appShellContents.contains("[.account, .settings]"),
            "The footer should contain the account avatar entry and settings entry."
        )
        XCTAssertFalse(
            appShellContents.contains("[.trash, .settings]"),
            "Trash should no longer appear in the footer."
        )
        XCTAssertTrue(
            appShellContents.contains("ForEach(footerSidebarSections)"),
            "The footer should render utility destinations separately from the scrollable list."
        )
        XCTAssertTrue(
            appShellContents.contains("sidebarUtilityRow(for: section)"),
            "Account and Settings should use a dedicated icon-only footer row style."
        )
    }

    func testAppShellUsesAnimatedLiquidSelectionForSidebar() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appShellFileURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/AppShell/AppShellView.swift")
        let appShellContents = try String(contentsOf: appShellFileURL, encoding: .utf8)

        XCTAssertTrue(
            appShellContents.contains("@Namespace private var sidebarSelectionAnimation"),
            "The sidebar should define a shared animation namespace so the active selection surface can slide between rows."
        )
        XCTAssertTrue(
            appShellContents.contains(#"matchedGeometryEffect(id: "sidebarSelectionBackground""#),
            "The selected sidebar row should render a shared background capsule for the liquid slide effect."
        )
        XCTAssertTrue(
            appShellContents.contains(#"matchedGeometryEffect(id: "sidebarSelectionAccent""#),
            "The leading accent should move with the shared selection surface instead of blinking in place."
        )
        XCTAssertTrue(
            appShellContents.contains("withAnimation(.spring("),
            "Sidebar section switches should use spring animation so the selection feels fluid when it moves."
        )
    }

    func testAppShellKeepsSidebarSwitchResponsiveWhileRefreshingSections() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appShellFileURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/AppShell/AppShellView.swift")
        let appShellContents = try String(contentsOf: appShellFileURL, encoding: .utf8)

        XCTAssertTrue(
            appShellContents.contains("withAnimation(.spring(response: 0.22"),
            "Sidebar selection should use a snappier spring so the switch does not feel delayed."
        )
        XCTAssertTrue(
            appShellContents.contains("Task { @MainActor in"),
            "Section refresh work should be deferred into an asynchronous task so the tab switch can render first."
        )
        XCTAssertTrue(
            appShellContents.contains("await Task.yield()"),
            "The app shell should yield once before reloading section data so the UI can commit the navigation change immediately."
        )
        XCTAssertTrue(
            appShellContents.contains("case .tasks:\n                    tasksViewModel.load()"),
            "Switching into Tasks should reload the task list so items created from Plan appear immediately."
        )
        XCTAssertTrue(
            appShellContents.contains("resolvedCurrentSessionViewModel.reloadData()"),
            "Task mutations should refresh the Current Session data source as well."
        )
        XCTAssertTrue(
            appShellContents.contains("resolvedPlanViewModel.load()"),
            "Task mutations should also refresh the Plan dashboard so derived subtask progress stays in sync."
        )
        XCTAssertTrue(
            appShellContents.contains("SharedTaskComposerSheet(viewModel: tasksViewModel)"),
            "The shared Today task composer should be hosted at the app shell level so both Plan and Tasks can present the same form."
        )
    }

    func testAppShellListensForOpenURLAndProjectDeclaresTodayFocusScheme() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appShellFileURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/AppShell/AppShellView.swift")
        let projectFileURL = root.appendingPathComponent("project.yml")
        let appShellContents = try String(contentsOf: appShellFileURL, encoding: .utf8)
        let projectContents = try String(contentsOf: projectFileURL, encoding: .utf8)

        XCTAssertTrue(appShellContents.contains(".onOpenURL { url in"))
        XCTAssertTrue(appShellContents.contains("viewModel.handleIncomingURL(url)"))
        XCTAssertTrue(projectContents.contains("CFBundleURLTypes"))
        XCTAssertTrue(projectContents.contains("CFBundleURLSchemes"))
        XCTAssertTrue(projectContents.contains("- todayfocus"))
    }

    func testAppShellRestoresAccountSessionOnAppear() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appShellFileURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/AppShell/AppShellView.swift")
        let appShellContents = try String(contentsOf: appShellFileURL, encoding: .utf8)

        XCTAssertTrue(appShellContents.contains("await accountViewModel.restoreSession()"))
    }

    func testAppShellDoesNotRouteFactorySection() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appShellFileURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/AppShell/AppShellView.swift")
        let appShellContents = try String(contentsOf: appShellFileURL, encoding: .utf8)

        XCTAssertFalse(appShellContents.contains("HomeGameView(viewModel: homeGameViewModel)"))
    }

    func testAppShellSharesAnalyticsViewModelAndRefreshesHistoryConsumersAfterSessionSubmit() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appShellFileURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/AppShell/AppShellView.swift")
        let appShellContents = try String(contentsOf: appShellFileURL, encoding: .utf8)

        XCTAssertTrue(
            appShellContents.contains("@StateObject private var analyticsViewModel"),
            "Analytics should use a shared view model instance so reflection submits refresh the current dashboard data immediately."
        )
        XCTAssertTrue(
            appShellContents.contains("AnalyticsDashboardView(viewModel: analyticsViewModel)"),
            "The analytics screen should render with the shared analytics view model instead of creating a fresh instance on each section switch."
        )
        XCTAssertTrue(
            appShellContents.contains("resolvedAnalyticsViewModel.load()"),
            "Session-history updates should refresh analytics as soon as the reflection submit writes a completed session."
        )
        XCTAssertTrue(
            appShellContents.contains("resolvedNotesViewModel.load()"),
            "Session-history updates should also refresh the Notes library after reflection submit."
        )
    }

    func testSettingsLaunchDestinationIncludesPlan() {
        XCTAssertTrue(
            AppSection.launchDestinationSections(on: .macOS).contains(.plan),
            "Startup settings should allow launching straight into Plan on macOS."
        )
        XCTAssertTrue(
            AppSection.launchDestinationSections(on: .iOS).contains(.plan),
            "Startup settings should allow launching straight into Plan on iOS."
        )
    }

    func testAppConfiguresCustomStatusItemWithCurrentSessionTitle() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appFileURL = root.appendingPathComponent("Apps/FocusSessionApp/FocusSessionApp.swift")
        let statusItemFileURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/AppShell/CurrentSessionStatusItemController.swift")
        let appContents = try String(contentsOf: appFileURL, encoding: .utf8)
        let statusItemContents = try String(contentsOf: statusItemFileURL, encoding: .utf8)

        XCTAssertTrue(
            appContents.contains("CurrentSessionStatusItemController"),
            "The app should expose a macOS status item controller so active focus work can surface in the system menu bar."
        )
        XCTAssertTrue(
            statusItemContents.contains("currentSessionViewModel.statusItemTitle(at:"),
            "The status item should use the dedicated live status title so it can show the active task text and countdown after Start Session."
        )
    }

    func testVisibleAppNameFallsBackToTodayFocus() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appFileURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/AppShell/CurrentSessionStatusItemController.swift")
        let projectFileURL = root.appendingPathComponent("project.yml")
        let infoPlistURL = root.appendingPathComponent("Apps/FocusSessionApp/Info.plist")

        let appContents = try String(contentsOf: appFileURL, encoding: .utf8)
        let projectContents = try String(contentsOf: projectFileURL, encoding: .utf8)
        let infoPlistContents = try String(contentsOf: infoPlistURL, encoding: .utf8)

        XCTAssertTrue(
            appContents.contains("Open TodayFocus"),
            "The menu bar action should use the user-facing app name TodayFocus."
        )
        XCTAssertTrue(
            projectContents.contains("CFBundleDisplayName: TodayFocus"),
            "The generated app display name should use TodayFocus."
        )
        XCTAssertTrue(
            projectContents.contains("PRODUCT_NAME: TodayFocus"),
            "The built app bundle should also be named TodayFocus so macOS surfaces the right title in the UI."
        )
        XCTAssertTrue(
            infoPlistContents.contains("<string>TodayFocus</string>"),
            "The source Info.plist should also fall back to TodayFocus so the user-facing app name stays consistent."
        )
    }

    func testAppKeepsFocusSessionModuleNameWhileShippingTodayFocusBundleName() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let projectFileURL = root.appendingPathComponent("project.yml")
        let projectContents = try String(contentsOf: projectFileURL, encoding: .utf8)

        XCTAssertTrue(
            projectContents.contains("PRODUCT_MODULE_NAME: FocusSession"),
            "The Swift module should stay FocusSession so the existing source and tests do not need a full import rename."
        )
        XCTAssertTrue(
            projectContents.contains("TEST_HOST: $(BUILT_PRODUCTS_DIR)/TodayFocus.app/Contents/MacOS/TodayFocus"),
            "The app test host should follow the renamed TodayFocus bundle and executable."
        )
    }

    func testAccountDashboardIncludesInlineBioAndWordCloudAndRemovesBulkyBioCard() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let accountViewURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/Account/AccountDashboardView.swift")
        let contents = try String(contentsOf: accountViewURL, encoding: .utf8)

        // 1. Inline bio editing directly under name
        XCTAssertTrue(
            contents.contains("isEditingBio"),
            "Account dashboard should support isEditingBio state."
        )
        XCTAssertTrue(
            contents.contains("点击添加个人简介") || contents.contains("点击编辑个人简介"),
            "Account dashboard should provide direct inline bio display and edit entry under the name."
        )

        // 2. Word cloud section
        XCTAssertTrue(
            contents.contains("personaWordCloudSection"),
            "Account dashboard should render the persona word cloud section."
        )
        XCTAssertTrue(
            contents.contains("注意力差") && contents.contains("容易分心"),
            "Word cloud generator should generate distraction warning tags when distractions are high."
        )
        XCTAssertTrue(
            contents.contains("懒惰") && contents.contains("拖延晚期"),
            "Word cloud generator should generate laziness warning tags when tasks remain incomplete."
        )
        XCTAssertTrue(
            contents.contains("深度专注") && contents.contains("心流大师"),
            "Word cloud generator should generate high-focus tags when focus quality is superior."
        )

        // 3. Bulky separate bio card is removed
        XCTAssertFalse(
            contents.contains("AppPromptedTextEditor"),
            "The separate bulky AppPromptedTextEditor card for bio should be removed in favor of inline editing."
        )
    }

    func testHomeDashboardIncludesTaskDurationHorizontalBarChart() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let tasksViewURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/Tasks/TasksDashboardView.swift")
        let contents = try String(contentsOf: tasksViewURL, encoding: .utf8)

        // 1. Section presence in body
        XCTAssertTrue(
            contents.contains("TaskDurationBarChartCard"),
            "Tasks dashboard should include TaskDurationBarChartCard."
        )

        // 2. Elements matching reference image
        XCTAssertTrue(
            contents.contains("任务耗时排行"),
            "Tasks dashboard should display the task duration ranking title."
        )
        XCTAssertTrue(
            contents.contains("chartAxis"),
            "Chart should render a top scale axis with ticks matching the reference image."
        )
        XCTAssertTrue(
            contents.contains("horizontalBarRow"),
            "Chart should render horizontal bars for task durations."
        )
        XCTAssertTrue(
            contents.contains("rankBadge") && contents.contains("NO."),
            "Chart should display NO.1, NO.2, NO.3 badges on the top 3 task bars."
        )

        // 3. Time Scope filters: 每日, 每周, 每月, 每年, with daily as default
        XCTAssertTrue(
            contents.contains("enum TaskDurationTimeScope") &&
            contents.contains("\"每日\"") &&
            contents.contains("\"每周\"") &&
            contents.contains("\"每月\"") &&
            contents.contains("\"每年\""),
            "Task duration ranking should provide daily, weekly, monthly, yearly scope options."
        )
        XCTAssertTrue(
            contents.contains("selectedDurationScope: TaskDurationTimeScope = .daily"),
            "Task duration ranking should default to daily."
        )
        XCTAssertTrue(
            contents.contains("durationScopeSelector"),
            "Chart header should include the durationScopeSelector for switching time periods."
        )
    }

    func testHomeDashboardAnxietyGaugeAndLevelEvaluation() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let homeViewURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/Home/HomeDashboardView.swift")
        let contents = try String(contentsOf: homeViewURL, encoding: .utf8)

        // 1. Verify removal of old golden glow and presence of rainbow gauge
        XCTAssertFalse(
            contents.contains("imperialGoldGradient"),
            "Home dashboard avatar should no longer use imperial gold gradient."
        )
        XCTAssertFalse(
            contents.contains("isGlowing"),
            "Home dashboard avatar should no longer have glowing animation state."
        )
        XCTAssertTrue(
            contents.contains("GaugeArcSegmentShape"),
            "Home dashboard should define GaugeArcSegmentShape for gauge rendering."
        )
        XCTAssertTrue(
            contents.contains("AnxietyGaugeSegment"),
            "Home dashboard should define AnxietyGaugeSegment."
        )
        XCTAssertTrue(
            contents.contains("AnxietyLevel"),
            "Home dashboard should define AnxietyLevel."
        )

        // 2. Verify all 5 anxiety levels
        XCTAssertEqual(AnxietyLevel.allCases.count, 5)
        XCTAssertEqual(AnxietyLevel.allCases.map(\.title), ["低", "中低", "中", "中高", "高"])

        // 3. Verify 5 segments geometry spanning 180° to 360° (upper semicircle)
        let segments = AnxietyGaugeSegment.allSegments
        XCTAssertEqual(segments.count, 5)
        XCTAssertEqual(segments.first?.startAngle.degrees ?? 0, 180.0, accuracy: 0.01)
        XCTAssertEqual(segments.last?.endAngle.degrees ?? 0, 360.0, accuracy: 0.01)

        // 4. Verify evaluation logic
        let calmLevel = HomeDashboardView.evaluateAnxietyLevel(
            records: [],
            tasks: [],
            todayFocusMinutes: 60
        )
        XCTAssertEqual(calmLevel, .low)

        // High anxiety test case: overdue and high priority tasks
        let calendar = Calendar.current
        let now = Date()
        let overdueDate = calendar.date(byAdding: .day, value: -2, to: now)!
        let overdueTasks = (0..<4).map { i in
            FocusTask(
                id: UUID(),
                title: "Overdue \(i)",
                estimatedMinutes: 25,
                priority: .high,
                endAt: overdueDate,
                isCompleted: false
            )
        }
        let highAnxietyLevel = HomeDashboardView.evaluateAnxietyLevel(
            records: [],
            tasks: overdueTasks,
            todayFocusMinutes: 0,
            referenceDate: now,
            calendar: calendar
        )
        XCTAssertTrue(highAnxietyLevel >= .mediumHigh)
    }

    func testHomeDashboardStartFocusTaskPickerAndCurrentSessionRestGrayOverlay() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        // 1. Verify HomeDashboardView start focus task picker popover
        let homeViewURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/Home/HomeDashboardView.swift")
        let homeContents = try String(contentsOf: homeViewURL, encoding: .utf8)

        XCTAssertTrue(
            homeContents.contains("isShowingStartFocusTaskPicker"),
            "Home dashboard should track state for showing task picker popover upon clicking 开始专注."
        )
        XCTAssertTrue(
            homeContents.contains("startFocusTaskPickerPopover"),
            "Home dashboard should define startFocusTaskPickerPopover for direct task selection."
        )
        XCTAssertTrue(
            homeContents.contains("handleStartFocus"),
            "Home dashboard should start focus session directly when a task in the box is clicked."
        )
        XCTAssertTrue(
            homeContents.contains("handleStartFreeFocus"),
            "Home dashboard should allow free focus directly from task picker box."
        )

        // 2. Verify CurrentSessionView top right "休息" button and semi-transparent gray overlay
        let currentSessionURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/CurrentSession/CurrentSessionView.swift")
        let sessionContents = try String(contentsOf: currentSessionURL, encoding: .utf8)

        XCTAssertTrue(
            sessionContents.contains("isResting"),
            "CurrentSessionView should have isResting computed property based on intention and break phase."
        )
        XCTAssertTrue(
            sessionContents.contains("\"休息\"") && sessionContents.contains("\"休息中\""),
            "CurrentSessionView top right button should display 休息 / 休息中."
        )
        XCTAssertTrue(
            sessionContents.contains("AppRestPalette.surfaceLight") || sessionContents.contains("Color(red: 0.35, green: 0.37, blue: 0.40)"),
            "CurrentSessionView should render resting card color when resting."
        )
        XCTAssertFalse(
            sessionContents.contains("Color(red: 0.35, green: 0.37, blue: 0.40)\n                        .opacity(0.35)\n                        .ignoresSafeArea()"),
            "CurrentSessionView should not tint entire screen below navigation bar when resting."
        )
    }

    func testAnxietyBreakdownEvaluationAndModalDataIntegrity() throws {
        // 1. Verify breakdown calculation in low anxiety scenario
        let calmBreakdown = HomeDashboardView.evaluateAnxietyBreakdown(
            records: [],
            tasks: [],
            todayFocusMinutes: 60
        )
        XCTAssertEqual(calmBreakdown.baseScore, 25.0)
        XCTAssertEqual(calmBreakdown.level, .low)
        XCTAssertTrue(calmBreakdown.clampedScore < 20.0)
        XCTAssertEqual(calmBreakdown.overdueTasksCount, 0)
        XCTAssertEqual(calmBreakdown.highPriorityIncompleteCount, 0)
        XCTAssertEqual(calmBreakdown.incompleteTasksCount, 0)

        // 2. Verify breakdown calculation in high anxiety scenario
        let calendar = Calendar.current
        let now = Date()
        let overdueDate = calendar.date(byAdding: .day, value: -3, to: now)!
        let overdueTasks = (0..<4).map { i in
            FocusTask(
                id: UUID(),
                title: "Urgent Task \(i)",
                estimatedMinutes: 30,
                priority: .high,
                endAt: overdueDate,
                isCompleted: false
            )
        }
        let highBreakdown = HomeDashboardView.evaluateAnxietyBreakdown(
            records: [],
            tasks: overdueTasks,
            todayFocusMinutes: 0,
            referenceDate: now,
            calendar: calendar
        )
        XCTAssertEqual(highBreakdown.overdueTasksCount, 4)
        XCTAssertEqual(highBreakdown.overdueScore, 25.0)
        XCTAssertEqual(highBreakdown.highPriorityIncompleteCount, 4)
        XCTAssertEqual(highBreakdown.highPriorityScore, 18.0)
        XCTAssertTrue(highBreakdown.clampedScore >= 60.0)
        XCTAssertTrue(highBreakdown.level >= .mediumHigh)

        // 3. Verify modal and explanation view code structure
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let homeViewURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/Home/HomeDashboardView.swift")
        let homeContents = try String(contentsOf: homeViewURL, encoding: .utf8)

        XCTAssertTrue(
            homeContents.contains("isShowingAnxietyExplanation"),
            "HomeDashboardView should track isShowingAnxietyExplanation state."
        )
        XCTAssertTrue(
            homeContents.contains("anxietyExplanationModal"),
            "HomeDashboardView should provide centered anxietyExplanationModal overlay."
        )
        XCTAssertTrue(
            homeContents.contains("AnxietyExplanationCard"),
            "HomeDashboardView should define AnxietyExplanationCard component."
        )
        XCTAssertTrue(
            homeContents.contains("数据来源") && homeContents.contains("算法构成与加权规则"),
            "AnxietyExplanationCard should explain both data sources and algorithm composition."
        )
        XCTAssertTrue(
            homeContents.contains("我知道了"),
            "AnxietyExplanationCard should provide primary confirmation dismissal button."
        )
    }
}
