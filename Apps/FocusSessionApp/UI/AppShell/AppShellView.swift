import FocusSessionCore
import SwiftUI

@MainActor
final class AppShellViewModel: ObservableObject {
    @Published var selectedSection: AppSection?

    init(
        configuration: AppLaunchConfiguration = .current,
        preferencesStore: AppPreferencesStore? = nil
    ) {
        selectedSection = AppSection.resolvedLaunchSection(
            preferredSection: configuration.initialSection
                ?? preferencesStore?.preferences.launchSection,
            on: .macOS
        )
    }

    func handleIncomingURL(_ url: URL) {
        guard let destination = FocusSessionDeepLink.destination(for: url) else {
            return
        }

        switch destination {
        case .plan:
            selectedSection = .plan
        }
    }
}

struct AppShellView: View {
    @StateObject private var viewModel: AppShellViewModel
    @StateObject private var preferencesStore: AppPreferencesStore
    @StateObject private var soundCenter: SoundCenter
    @StateObject private var currentSessionViewModel: CurrentSessionViewModel
    @StateObject private var tasksViewModel: TasksViewModel
    @StateObject private var planViewModel: PlanViewModel
    @StateObject private var whiteNoiseViewModel: WhiteNoiseViewModel
    @StateObject private var notesViewModel: NotesLibraryViewModel
    @StateObject private var analyticsViewModel: AnalyticsViewModel
    @StateObject private var blockerViewModel: BlockerViewModel
    @StateObject private var settingsViewModel: SettingsViewModel
    @StateObject private var accountViewModel: AccountViewModel
    @StateObject private var supervisionCoordinator: SupervisionCoordinator
    @StateObject private var healthReminderManager: HealthReminderManager
    @StateObject private var homeGameViewModel: HomeGameViewModel
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var sectionRefreshTask: Task<Void, Never>?
    @State private var isHoveringTopBar = false
    @Namespace private var sidebarSelectionAnimation

    init(
        configuration: AppLaunchConfiguration = .current,
        preferencesStore: AppPreferencesStore? = nil,
        blockerViewModel: BlockerViewModel? = nil,
        currentSessionViewModel: CurrentSessionViewModel? = nil,
        tasksViewModel: TasksViewModel? = nil,
        soundCenter: SoundCenter? = nil,
        healthReminderManager: HealthReminderManager? = nil,
        homeGameViewModel: HomeGameViewModel? = nil
    ) {
        let resolvedPreferencesStore = preferencesStore ?? AppPreferencesStore()
        let resolvedSoundCenter = soundCenter ?? SoundCenter()
        let resolvedAnalyticsViewModel = AnalyticsViewModel()
        let resolvedNotesViewModel = NotesLibraryViewModel()
        let resolvedCurrentSessionViewModel = currentSessionViewModel
            ?? CurrentSessionViewModel(
                preferencesStore: resolvedPreferencesStore,
                soundEffectPlayer: resolvedSoundCenter,
                onHistoryChanged: {
                    resolvedAnalyticsViewModel.load()
                    resolvedNotesViewModel.load()
                }
            )
        let resolvedPlanViewModel = PlanViewModel(defaultMonthSpan: 12)
        let resolvedBlockerViewModel = blockerViewModel
            ?? (configuration.usesBlockerDemo ? BlockerViewModel.demo() : BlockerViewModel())
        #if os(macOS)
        SystemAppPerceptionEngine.shared.blockerCoordinator = resolvedBlockerViewModel.coordinator
        #endif
        let resolvedTasksViewModel = tasksViewModel ?? TasksViewModel(
            onStartTask: { task, subtask in
                resolvedCurrentSessionViewModel.selectTask(task, subtask: subtask)
            },
            onTasksChanged: {
                resolvedCurrentSessionViewModel.reloadData()
                resolvedPlanViewModel.load()
            },
            soundEffectPlayer: resolvedSoundCenter
        )
        let resolvedWhiteNoiseViewModel = WhiteNoiseViewModel(
            preferencesStore: resolvedPreferencesStore,
            soundCenter: resolvedSoundCenter
        )
        let resolvedHomeGameViewModel: HomeGameViewModel
        if let homeGameViewModel {
            resolvedHomeGameViewModel = homeGameViewModel
        } else {
            let home = HomeGameViewModel(session: resolvedCurrentSessionViewModel)
            resolvedCurrentSessionViewModel.onFocusSettled = { [weak home] receipt in
                home?.enqueueSettlement(receipt)
            }
            resolvedHomeGameViewModel = home
        }
        let resolvedAccountViewModel = AccountViewModel()
        let resolvedSupervisionCoordinator = SupervisionCoordinator(
            accountViewModel: resolvedAccountViewModel
        )
        let resolvedSettingsViewModel = SettingsViewModel(
            preferencesStore: resolvedPreferencesStore,
            onDataChanged: {
                resolvedCurrentSessionViewModel.reloadData()
                resolvedTasksViewModel.load()
                resolvedPlanViewModel.load()
                resolvedNotesViewModel.load()
                resolvedAnalyticsViewModel.load()
                resolvedBlockerViewModel.load()
            }
        )
        resolvedSettingsViewModel.bindSupervisionCoordinator(resolvedSupervisionCoordinator)

        _viewModel = StateObject(
            wrappedValue: AppShellViewModel(
                configuration: configuration,
                preferencesStore: resolvedPreferencesStore
            )
        )
        _preferencesStore = StateObject(wrappedValue: resolvedPreferencesStore)
        _soundCenter = StateObject(wrappedValue: resolvedSoundCenter)
        _currentSessionViewModel = StateObject(
            wrappedValue: resolvedCurrentSessionViewModel
        )
        _tasksViewModel = StateObject(
            wrappedValue: resolvedTasksViewModel
        )
        _planViewModel = StateObject(wrappedValue: resolvedPlanViewModel)
        _whiteNoiseViewModel = StateObject(wrappedValue: resolvedWhiteNoiseViewModel)
        _notesViewModel = StateObject(wrappedValue: resolvedNotesViewModel)
        _analyticsViewModel = StateObject(wrappedValue: resolvedAnalyticsViewModel)
        _blockerViewModel = StateObject(wrappedValue: resolvedBlockerViewModel)
        _settingsViewModel = StateObject(wrappedValue: resolvedSettingsViewModel)
        _accountViewModel = StateObject(wrappedValue: resolvedAccountViewModel)
        _supervisionCoordinator = StateObject(wrappedValue: resolvedSupervisionCoordinator)
        let resolvedHealthReminderManager = healthReminderManager ?? HealthReminderManager(preferencesStore: resolvedPreferencesStore)
        resolvedSettingsViewModel.bindHealthReminderManager(resolvedHealthReminderManager)

        _healthReminderManager = StateObject(
            wrappedValue: resolvedHealthReminderManager
        )
        _homeGameViewModel = StateObject(wrappedValue: resolvedHomeGameViewModel)
    }

    var body: some View {
        ZStack(alignment: .top) {
            AppCanvasBackground(isDimmed: isFocusingActive)
                .ignoresSafeArea(.all)

            GeometryReader { geometry in
                let widthTier = AppResponsiveWidthTier.shell(for: geometry.size.width)

                VStack(spacing: 0) {
                    if !isFocusFullscreen {
                        topNavigationBar(geometry: geometry, widthTier: widthTier)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    detailView(for: viewModel.selectedSection ?? .tasks)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transaction { transaction in
                            transaction.animation = nil
                        }
                        .brightness(isNonFocusSectionDimmed ? -0.20 : 0)
                        .colorMultiply(isNonFocusSectionDimmed ? Color(white: 0.65) : Color.white)
                        .overlay {
                            if isNonFocusSectionDimmed {
                                ZStack {
                                    Color.black.opacity(0.35)
                                    RadialGradient(
                                        colors: [Color.clear, Color.black.opacity(0.28)],
                                        center: .center,
                                        startRadius: 200,
                                        endRadius: 850
                                    )
                                }
                                .allowsHitTesting(false)
                                .transition(.opacity)
                            }
                        }
                        .overlay(alignment: .bottom) {
                            if isNonFocusSectionDimmed {
                                Button {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                        viewModel.selectedSection = .currentSession
                                    }
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "timer")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(AppSurfaceTheme.coralClay)

                                        Text("正在专注中 · 点击返回专注页面")
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .foregroundStyle(AppSurfaceTheme.invertedText)

                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(AppSurfaceTheme.invertedText.opacity(0.70))
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 9)
                                    .background(
                                        Capsule()
                                            .fill(AppOverlayPalette.scrim.opacity(0.92))
                                            .overlay(
                                                Capsule()
                                                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
                                            )
                                            .shadow(color: Color.black.opacity(0.35), radius: 10, y: 4)
                                    )
                                }
                                .buttonStyle(.plain)
                                .padding(.bottom, 20)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                        .animation(.easeInOut(duration: 0.28), value: isNonFocusSectionDimmed)
                        .animation(.easeInOut(duration: 0.28), value: isFocusFullscreen)
                }
            }

            if let prompt = healthReminderManager.activePrompt {
                HealthReminderPopupCard(
                    prompt: prompt,
                    manager: healthReminderManager
                )
                .padding(.top, isFocusFullscreen ? 36 : 18)
                .transition(.asymmetric(
                    insertion: .move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.94)),
                    removal: .move(edge: .top).combined(with: .opacity)
                ))
                .zIndex(999)
            }

            if let verdict = currentSessionViewModel.activeDistractionVerdict {
                AIDistractionAlertModal(
                    verdict: verdict,
                    targetGoal: currentSessionViewModel.currentIntention,
                    onDismiss: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            currentSessionViewModel.dismissDistractionAlert()
                        }
                    },
                    onPauseSession: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            currentSessionViewModel.pauseSessionFromDistraction()
                        }
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .zIndex(1001)
            }
        }
        .animation(.spring(response: 0.38, dampingFraction: 0.8), value: healthReminderManager.activePrompt)
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: currentSessionViewModel.activeDistractionVerdict != nil)
        .environment(\.isAppDimmed, isFocusingActive)
        .focusEffectDisabled()
        .sheet(isPresented: taskSheetBinding) {
            SharedTaskComposerSheet(viewModel: tasksViewModel)
        }
        .background(WindowChromeConfigurator(isDimmed: isFocusingActive))
        .background(
            AppMenuTitleSynchronizer(
                title: currentSessionViewModel.menuBarTitle,
                highlightsActiveTask: {
                    switch currentSessionViewModel.sessionState.phase {
                    case .focusing, .focusPaused, .breakRunning, .breakPaused:
                        true
                    case .idle, .reflecting, .completed, .abandoned:
                        false
                    }
                }(),
                onCommitTask: { taskTitle in
                    _ = tasksViewModel.quickCreateTask(title: taskTitle)
                }
            )
        )
        .onAppear {
            syncBlockerWithSession()
            syncBackgroundSound()
            healthReminderManager.requestPermissionIfNeeded()
            Task {
                await accountViewModel.restoreSession()
                await settingsViewModel.refreshSupervisionEligibility()
            }
        }
        .onOpenURL { url in
            viewModel.handleIncomingURL(url)
        }
        .onChange(of: currentSessionViewModel.sessionState.phase) { _, _ in
            syncBlockerWithSession()
            syncBackgroundSound()
        }
        .onChange(of: preferencesStore.preferences.autoEnableBlockerDuringFocus) { _, _ in
            syncBlockerWithSession()
        }
        .onChange(of: preferencesStore.preferences) { _, _ in
            syncBackgroundSound()
        }
        .onChange(of: accountViewModel.state) { _, _ in
            Task {
                await settingsViewModel.refreshSupervisionEligibility()
            }
        }
        .onChange(of: viewModel.selectedSection) { _, newSection in
            guard let newSection else { return }
            sectionRefreshTask?.cancel()
            sectionRefreshTask = Task { @MainActor in
                await Task.yield()
                try? await Task.sleep(nanoseconds: 100_000_000)
                guard !Task.isCancelled else { return }
                switch newSection {
                case .home:
                    tasksViewModel.load()
                    analyticsViewModel.load()
                    planViewModel.load()
                case .plan:
                    planViewModel.load()
                case .tasks:
                    tasksViewModel.load()
                case .account:
                    tasksViewModel.load()
                    analyticsViewModel.load()
                case .currentSession:
                    currentSessionViewModel.reloadData()
                case .whiteNoise:
                    break
                case .notes:
                    notesViewModel.load()
                case .memories:
                    ExamMemoryStore.shared.loadData()
                case .analytics:
                    analyticsViewModel.load()
                case .blocker, .settings:
                    break
                }
            }
        }
        .onDisappear {
            sectionRefreshTask?.cancel()
        }
    }

    private func shellSidebarWidth(for widthTier: AppResponsiveWidthTier) -> CGFloat {
        switch widthTier {
        case .compact:
            188
        case .regular:
            220
        case .expanded:
            240
        }
    }

    private var isFocusFullscreen: Bool {
        viewModel.selectedSection == .currentSession && currentSessionViewModel.isFullscreen
    }

    private var isNonFocusSectionDimmed: Bool {
        isFocusingActive
            && viewModel.selectedSection != .currentSession
    }

    private var isFocusingActive: Bool {
        (currentSessionViewModel.sessionState.phase == .focusing ||
         currentSessionViewModel.sessionState.phase == .focusPaused) &&
        currentSessionViewModel.intention != "休息"
    }

    private var allPrimarySidebarSections: [AppSection] {
        AppSection.allCases.filter { $0 != .account && $0 != .settings }
    }

    private var primarySidebarSections: [AppSection] {
        allPrimarySidebarSections.filter { $0 != .whiteNoise && $0 != .blocker && $0 != .analytics }
    }

    // The previous footer was [.account, .settings], now Account is accessed via Home avatar/name.
    private var footerSidebarSections: [AppSection] {
        [.settings]
    }

    @ViewBuilder
    private func detailView(for section: AppSection) -> some View {
        switch section {
        case .home:
            HomeDashboardView(
                accountViewModel: accountViewModel,
                tasksViewModel: tasksViewModel,
                analyticsViewModel: analyticsViewModel,
                planViewModel: planViewModel,
                currentSessionViewModel: currentSessionViewModel
            ) { targetSection in
                viewModel.selectedSection = targetSection
            }
        case .plan:
            PlanDashboardView(viewModel: planViewModel, tasksViewModel: tasksViewModel, preferencesStore: preferencesStore)
        case .currentSession:
            CurrentSessionView(viewModel: currentSessionViewModel, preferencesStore: preferencesStore)
        case .whiteNoise:
            WhiteNoiseDashboardView(viewModel: whiteNoiseViewModel)
        case .blocker:
            BlockerSettingsView(viewModel: blockerViewModel)
        case .tasks:
            TasksDashboardView(
                viewModel: tasksViewModel,
                analyticsViewModel: analyticsViewModel,
                isShortcutBlocked: healthReminderManager.activePrompt != nil
                    || currentSessionViewModel.activeDistractionVerdict != nil
            ) {
                viewModel.selectedSection = .currentSession
            }
        case .notes:
            NotesLibraryView(viewModel: notesViewModel)
        case .memories:
            MemoriesLibraryView()
        case .analytics:
            AnalyticsDashboardView(viewModel: analyticsViewModel)
        case .account:
            AccountDashboardView(viewModel: accountViewModel)
        case .settings:
            SettingsDashboardView(
                viewModel: settingsViewModel,
                whiteNoiseViewModel: whiteNoiseViewModel,
                blockerViewModel: blockerViewModel
            )
        }
    }

    private var taskSheetBinding: Binding<Bool> {
        Binding(
            get: { tasksViewModel.isPresentingCreateSheet },
            set: { isPresented in
                if !isPresented {
                    tasksViewModel.dismissCreateSheet()
                }
            }
        )
    }

    private func syncBlockerWithSession() {
        blockerViewModel.syncSessionPhase(
            currentSessionViewModel.sessionState.phase,
            autoEnableDuringFocus: preferencesStore.preferences.autoEnableBlockerDuringFocus
        )
    }

    private func syncBackgroundSound() {
        let preferences = preferencesStore.preferences

        guard preferences.backgroundSoundEnabled else {
            soundCenter.stopLoop()
            return
        }

        switch currentSessionViewModel.sessionState.phase {
        case .focusing:
            soundCenter.startLoop(
                named: preferences.sessionSoundName,
                volume: preferences.sessionSoundVolume
            )
        case .breakRunning:
            soundCenter.startLoop(
                named: preferences.breakSoundName,
                volume: preferences.breakSoundVolume
            )
        case .focusPaused, .breakPaused:
            soundCenter.pauseLoop()
        case .idle, .reflecting, .completed, .abandoned:
            soundCenter.stopLoop()
        }
    }

    private func topNavigationBar(geometry: GeometryProxy, widthTier: AppResponsiveWidthTier) -> some View {
        ZStack {
            // Neumorphic Soft UI segmented control capsule container - strictly centered horizontally in window
            HStack(spacing: 0) {
                ForEach(primarySidebarSections) { section in
                    if section != primarySidebarSections.first {
                        let isAdjacent = isSegmentAdjacentToSelected(section)
                        Rectangle()
                            .fill(isFocusingActive ? Color.white.opacity(0.08) : Color.black.opacity(isAdjacent ? 0.0 : 0.08))
                            .frame(width: 0.5, height: 16)
                    }
                    sidebarRow(for: section)
                }
            }
            .padding(4)
            .background(
                Capsule(style: .continuous)
                    .fill(isFocusingActive ? AppOverlayPalette.chrome.opacity(0.85) : AppSurfaceTheme.sandRaised)
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(isFocusingActive ? Color.white.opacity(0.12) : Color.black.opacity(0.04), lineWidth: 0.5)
                    )
                    .shadow(color: isFocusingActive ? Color.black.opacity(0.3) : AppSurfaceTheme.lightShadow, radius: 4, x: -2, y: -2)
                    .shadow(color: isFocusingActive ? Color.black.opacity(0.4) : AppSurfaceTheme.darkShadow, radius: 6, x: 2, y: 3)
            )
            .focusable(false)

            // Trailing utilities (Account & Settings)
            HStack(spacing: 0) {
                Spacer()

                HStack(spacing: 8) {
                    ForEach(footerSidebarSections) { section in
                        sidebarUtilityRow(for: section)
                    }
                }
                .padding(.trailing, 16)
            }
        }
        .frame(height: 48)
        .frame(maxWidth: .infinity)
        .background(Color.clear)
        .opacity(isFocusingActive ? (isHoveringTopBar ? 0.92 : 0.22) : 1.0)
        .animation(.easeInOut(duration: 0.25), value: isHoveringTopBar)
        .animation(.easeInOut(duration: 0.35), value: isFocusingActive)
        .onHover { hovering in
            isHoveringTopBar = hovering
        }
    }

    private func isSegmentAdjacentToSelected(_ section: AppSection) -> Bool {
        guard let selected = viewModel.selectedSection else { return false }
        if section == selected { return true }
        guard let currentIndex = primarySidebarSections.firstIndex(of: section),
              currentIndex > 0 else { return false }
        let prevSection = primarySidebarSections[currentIndex - 1]
        return prevSection == selected
    }

    private func sidebarRow(for section: AppSection) -> some View {
        let isSelected = section == (viewModel.selectedSection ?? .tasks)

        return Button {
            guard viewModel.selectedSection != section else { return }
            withAnimation(.spring(response: 0.22, dampingFraction: 0.82, blendDuration: 0.12)) {
                viewModel.selectedSection = section
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: section.symbolName)
                    .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                    .foregroundStyle(
                        isSelected ? AppSurfaceTheme.invertedText : (isFocusingActive ? Color.white.opacity(0.65) : AppSurfaceTheme.secondaryText)
                    )
                    .frame(width: 16)

                Text(section.sidebarTitle)
                    .font(
                        .system(
                            size: 13,
                            weight: isSelected ? .bold : .medium,
                            design: .rounded
                        )
                    )
                    .foregroundStyle(
                        isSelected ? AppSurfaceTheme.invertedText : (isFocusingActive ? Color.white.opacity(0.65) : AppSurfaceTheme.secondaryText)
                    )
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 13)
            .contentShape(Capsule(style: .continuous))
            .background {
                if isSelected {
                    Capsule(style: .continuous)
                        .fill(AppSurfaceTheme.coralGradient)
                        .shadow(color: AppSurfaceTheme.coralGlow, radius: 5, y: 2.5)
                        .matchedGeometryEffect(id: "sidebarSelectionBackground", in: sidebarSelectionAnimation)
                }
            }
            .overlay(alignment: .bottom) {
                if isSelected {
                    Color.clear
                        .frame(width: 16, height: 0)
                        .matchedGeometryEffect(id: "sidebarSelectionAccent", in: sidebarSelectionAnimation)
                }
            }
        }
        .buttonStyle(.plain)
        .focusable(false)
        .focusEffectDisabled()
    }

    private func sidebarUtilityRow(for section: AppSection) -> some View {
        let isSelected = section == (viewModel.selectedSection ?? .tasks)
        let symbolName: String = {
            if section == .account {
                return accountViewModel.isSignedIn ? "person.crop.circle.fill" : "person.crop.circle"
            }
            return section.symbolName
        }()

        return Button {
            guard viewModel.selectedSection != section else { return }
            withAnimation(.spring(response: 0.22, dampingFraction: 0.82, blendDuration: 0.12)) {
                viewModel.selectedSection = section
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: symbolName)
                    .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                    .foregroundStyle(
                        isSelected ? AppSurfaceTheme.invertedText : (isFocusingActive ? Color.white.opacity(0.65) : AppSurfaceTheme.secondaryText)
                    )
                    .frame(width: 16, height: 16)

                Text(section.sidebarTitle)
                    .font(
                        .system(
                            size: 13,
                            weight: isSelected ? .bold : .medium,
                            design: .rounded
                        )
                    )
                    .foregroundStyle(
                        isSelected ? AppSurfaceTheme.invertedText : (isFocusingActive ? Color.white.opacity(0.65) : AppSurfaceTheme.secondaryText)
                    )
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 12)
            .background(
                Group {
                    if isSelected {
                        Capsule(style: .continuous)
                            .fill(AppSurfaceTheme.coralGradient)
                            .shadow(color: AppSurfaceTheme.coralGlow, radius: 5, y: 2.5)
                    } else {
                        Capsule(style: .continuous)
                            .fill(isFocusingActive ? AppOverlayPalette.chrome.opacity(0.85) : AppSurfaceTheme.sandRaised)
                            .overlay(
                                Capsule(style: .continuous)
                                    .stroke(isFocusingActive ? Color.white.opacity(0.12) : Color.black.opacity(0.04), lineWidth: 0.5)
                            )
                            .shadow(color: isFocusingActive ? Color.black.opacity(0.3) : AppSurfaceTheme.lightShadow, radius: 3, x: -1.5, y: -1.5)
                            .shadow(color: isFocusingActive ? Color.black.opacity(0.4) : AppSurfaceTheme.darkShadow, radius: 4, x: 2, y: 2)
                    }
                }
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .focusEffectDisabled()
        .help(section.title)
    }
}
