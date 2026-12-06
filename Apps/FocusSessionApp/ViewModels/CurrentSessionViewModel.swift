import Foundation
import Combine
import FocusSessionCore
import SwiftData
import UserNotifications
#if os(macOS)
import AppKit
#endif

@MainActor
struct RecentSessionSummary: Identifiable, Equatable {
    let id: UUID
    let title: String
    let notePreview: String
    let relativeEndedText: String
    let durationText: String
    let wasCompleted: Bool

    @MainActor private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter
    }()

    init(record: FocusSessionRecord, referenceDate: Date) {
        let trimmedIntention = record.intention.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = (record.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let roundedMinutes = max(1, Int(ceil(Double(record.durationSeconds) / 60)))

        id = record.id
        title = trimmedIntention.isEmpty ? AppText.tr("Untitled Session") : trimmedIntention
        notePreview = trimmedNotes
        relativeEndedText = Self.relativeFormatter.localizedString(for: record.endedAt, relativeTo: referenceDate)
        durationText = AppText.format("%d min", roundedMinutes)
        wasCompleted = record.wasCompleted
    }
}

struct PendingReflectionSession: Equatable {
    let intention: String
    let segments: [FocusTimeSegment]

    var startedAt: Date {
        segments.first?.startedAt ?? Date()
    }

    var endedAt: Date {
        segments.last?.endedAt ?? Date()
    }

    var totalFocusedSeconds: Int {
        segments.reduce(0) { $0 + $1.durationSeconds }
    }
}

struct FocusSettlementReceipt: Equatable, Sendable {
    let recordID: UUID
    let focusedMinutes: Int
    let endedAt: Date
    let intention: String
}

private enum ReflectionSubmissionBehavior {
    case completeTask
    case continueEpisode
}

struct CurrentSessionTaskSelection: Identifiable, Hashable {
    let taskID: UUID
    let subtaskID: UUID?
    let selectorTitle: String
    let activeTitle: String
    let estimatedMinutes: Int
    let isCountUp: Bool

    var id: SelectionID {
        SelectionID(taskID: taskID, subtaskID: subtaskID)
    }

    init(task: FocusTask, subtask: TaskSubtask? = nil) {
        taskID = task.id
        subtaskID = subtask?.id
        estimatedMinutes = task.estimatedMinutes
        isCountUp = task.isCountUp

        if let subtask {
            selectorTitle = "\(task.title) / \(subtask.title)"
            activeTitle = subtask.title
        } else {
            selectorTitle = task.title
            activeTitle = task.title
        }
    }

    static func == (lhs: CurrentSessionTaskSelection, rhs: CurrentSessionTaskSelection) -> Bool {
        lhs.taskID == rhs.taskID && lhs.subtaskID == rhs.subtaskID
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(taskID)
        hasher.combine(subtaskID)
    }

    struct SelectionID: Hashable {
        let taskID: UUID
        let subtaskID: UUID?
    }
}

@MainActor
final class CurrentSessionViewModel: ObservableObject {
    @Published var intention = ""
    @Published var sessionNotes = ""
    @Published var durationMinutes = 25
    @Published private(set) var availableTasks: [FocusTask] = []
    @Published private(set) var availableTaskSelections: [CurrentSessionTaskSelection] = []
    @Published private(set) var selectedTaskSelection: CurrentSessionTaskSelection?
    @Published private(set) var sessionState = SessionState.idle
    @Published private(set) var recentSessions: [RecentSessionSummary] = []
    @Published private(set) var selectedReflectionMood: SessionReflectionMood?
    @Published private(set) var errorMessage: String?
    @Published private(set) var currentTickDate: Date = Date()
    @Published private(set) var remainingTimeDisplay: String = "25:00"
    @Published private(set) var currentProgress: Double = 0.0
    @Published var isCountUpMode: Bool = false
    @Published var isFullscreen: Bool = false
    private var cachedAllCompletedSessions: [FocusSessionRecord] = []
    private var sessionTimer: AnyCancellable?
    private let snapshotStore: RuntimeSnapshotStore?
    private let focusSessionRepository: FocusSessionRepository
    private let tasksRepository: TasksRepository
    private let linkedTaskSettlementCoordinator: LinkedTaskSettlementCoordinator
    private let preferencesStore: AppPreferencesStore?
    private let soundEffectPlayer: SoundEffectPlaying?
    private let now: () -> Date
    private let onHistoryChanged: (() -> Void)?
    var onFocusSettled: ((FocusSettlementReceipt) -> Void)?
    @Published private(set) var activeSegmentStartedAt: Date?
    @Published private(set) var currentPauseStartedAt: Date?
    @Published private(set) var completedSegmentsInCurrentSession: [FocusTimeSegment] = []
    private(set) var sessionOriginalStartedAt: Date?
    private var accumulatedFocusSeconds = 0
    private var pendingReflectionSession: PendingReflectionSession?
    private var reflectionSubmissionBehavior: ReflectionSubmissionBehavior = .completeTask
    private var cancellables = Set<AnyCancellable>()

    init(
        snapshotStore: RuntimeSnapshotStore? = RuntimeSnapshotStore.defaultLocal(),
        focusSessionRepository: FocusSessionRepository? = nil,
        tasksRepository: TasksRepository? = nil,
        linkedTaskSettlementCoordinator: LinkedTaskSettlementCoordinator? = nil,
        preferencesStore: AppPreferencesStore? = nil,
        soundEffectPlayer: SoundEffectPlaying? = nil,
        now: @escaping () -> Date = Date.init,
        onHistoryChanged: (() -> Void)? = nil
    ) {
        self.snapshotStore = snapshotStore
        self.preferencesStore = preferencesStore
        self.soundEffectPlayer = soundEffectPlayer
        self.onHistoryChanged = onHistoryChanged
        if let focusSessionRepository {
            self.focusSessionRepository = focusSessionRepository
        } else {
            self.focusSessionRepository = FocusSessionRepository(
                modelContext: ModelContext(FocusSessionModelContainer.shared)
            )
        }
        let resolvedTasksRepository: TasksRepository
        if let tasksRepository {
            resolvedTasksRepository = tasksRepository
        } else {
            resolvedTasksRepository = TasksRepository(
                modelContext: ModelContext(FocusSessionModelContainer.shared)
            )
        }
        self.tasksRepository = resolvedTasksRepository
        self.linkedTaskSettlementCoordinator = linkedTaskSettlementCoordinator ?? LinkedTaskSettlementCoordinator(
            tasksRepository: resolvedTasksRepository
        )
        self.now = now
        durationMinutes = preferencesStore?.preferences.defaultFocusDurationMinutes ?? 25

        var lastRecentSessionsLimit = preferencesStore?.preferences.recentSessionsLimit ?? 8
        preferencesStore?.$preferences
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] preferences in
                guard let self else { return }
                if self.canConfigureSession, self.durationMinutes != preferences.defaultFocusDurationMinutes {
                    self.durationMinutes = preferences.defaultFocusDurationMinutes
                }
                if lastRecentSessionsLimit != preferences.recentSessionsLimit {
                    lastRecentSessionsLimit = preferences.recentSessionsLimit
                    self.refreshRecentSessions()
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .focusTasksDidChange)
            .sink { [weak self] _ in
                self?.reloadData()
            }
            .store(in: &cancellables)

        reloadAvailableTasks()
        refreshRecentSessions()
        updateRemainingTimeDisplay(at: self.now())
        syncSessionTimer()
    }

    var currentIntention: String {
        sessionState.snapshot?.intention ?? intention
    }

    var isEffectiveCountUp: Bool {
        isCountUpMode || (sessionState.snapshot?.plannedDurationSeconds ?? 0) >= 86400 || (selectedTaskSelection?.isCountUp ?? false)
    }

    static let defaultMenuBarTitle = "T"

    var hasIncompleteTodayTasks: Bool {
        !availableTasks.isEmpty
    }

    var menuBarTitle: String {
        guard shouldExposeTaskInMenuBar else {
            return Self.defaultMenuBarTitle
        }

        let trimmedTitle = currentIntention.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedTitle.isEmpty ? Self.defaultMenuBarTitle : trimmedTitle
    }

    func statusItemTitle(at currentDate: Date) -> String {
        guard shouldExposeTaskInMenuBar else {
            return Self.defaultMenuBarTitle
        }

        let trimmedTitle = currentIntention.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmedTitle.isEmpty ? Self.defaultMenuBarTitle : trimmedTitle
        let timeText = isEffectiveCountUp ? elapsedTimeText(at: currentDate) : remainingTimeText(at: currentDate)
        return "\(title) · \(timeText)"
    }

    var selectedTaskID: UUID? {
        selectedTaskSelection?.taskID
    }

    var selectedTaskSubtaskID: UUID? {
        selectedTaskSelection?.subtaskID
    }

    var selectedTaskTitle: String? {
        selectedTaskSelection?.selectorTitle
    }

    var canStartSelectedTaskSession: Bool {
        canConfigureSession && selectedTaskSelection != nil && durationMinutes > 0
    }

    var showReflectionComposer: Bool {
        sessionState.phase == .reflecting
    }

    var canConfigureSession: Bool {
        switch sessionState.phase {
        case .idle, .completed, .abandoned:
            true
        case .focusing, .focusPaused, .breakRunning, .breakPaused, .reflecting:
            false
        }
    }

    var canPauseSession: Bool {
        sessionState.phase == .focusing
    }

    var canResumeSession: Bool {
        sessionState.phase == .focusPaused
    }

    var canFinishSession: Bool {
        switch sessionState.phase {
        case .focusing, .focusPaused:
            true
        case .idle, .breakRunning, .breakPaused, .reflecting, .completed, .abandoned:
            false
        }
    }

    var canExtendSession: Bool {
        switch sessionState.phase {
        case .focusing, .focusPaused:
            true
        case .idle, .breakRunning, .breakPaused, .reflecting, .completed, .abandoned:
            false
        }
    }

    var canAbandonSession: Bool {
        switch sessionState.phase {
        case .focusing, .focusPaused, .breakRunning, .breakPaused:
            true
        case .idle, .reflecting, .completed, .abandoned:
            false
        }
    }

    func toggleFullscreen() {
        isFullscreen.toggle()
        if isFullscreen {
            WindowFullscreenHelper.enterFullScreen()
        } else {
            WindowFullscreenHelper.exitFullScreen()
        }
    }

    func exitFullscreen() {
        guard isFullscreen else { return }
        isFullscreen = false
        WindowFullscreenHelper.exitFullScreen()
    }

    func syncFullscreenState(isWindowFullScreen: Bool) {
        if isFullscreen != isWindowFullScreen {
            isFullscreen = isWindowFullScreen
        }
    }

    var canPrepareNextSession: Bool {
        switch sessionState.phase {
        case .completed, .abandoned:
            true
        case .idle, .focusing, .focusPaused, .breakRunning, .breakPaused, .reflecting:
            false
        }
    }

    var phaseText: String {
        switch sessionState.phase {
        case .idle:
            AppText.tr("Idle")
        case .focusing:
            AppText.tr("Focusing")
        case .focusPaused:
            AppText.tr("Paused")
        case .breakRunning:
            AppText.tr("On Break")
        case .breakPaused:
            AppText.tr("Break Paused")
        case .reflecting:
            AppText.tr("Reflecting")
        case .completed:
            AppText.tr("Completed")
        case .abandoned:
            AppText.tr("Abandoned")
        }
    }

    var remainingMinutesText: String {
        let seconds = remainingSeconds(at: now())
        return AppText.format("%d min", seconds / 60)
    }

    var dialConfigurationProgress: Double {
        if isCountUpMode {
            return 0
        }
        return FocusClockDialMath.normalizedValue(forMinutes: durationMinutes)
    }

    func totalElapsedFocusSeconds(at currentDate: Date) -> Int {
        switch sessionState.phase {
        case .focusing:
            return accumulatedFocusSeconds + elapsedSeconds(since: activeSegmentStartedAt, until: currentDate)
        case .focusPaused, .breakRunning, .breakPaused:
            return accumulatedFocusSeconds
        case .idle, .reflecting, .completed, .abandoned:
            return 0
        }
    }

    func elapsedTimeText(at currentDate: Date) -> String {
        let seconds = totalElapsedFocusSeconds(at: currentDate)
        let minutes = seconds / 60
        let remainingSeconds = seconds % 60
        return String(format: "%02d:%02d", minutes, remainingSeconds)
    }

    func toggleTimerMode() {
        guard canConfigureSession else { return }
        isCountUpMode.toggle()
        updateRemainingTimeDisplay(at: now())
    }

    func remainingTimeText(at currentDate: Date) -> String {
        let seconds = remainingSeconds(at: currentDate)
        let minutes = seconds / 60
        let remainingSeconds = seconds % 60
        return String(format: "%02d:%02d", minutes, remainingSeconds)
    }

    func dialProgress(at currentDate: Date) -> Double {
        if isEffectiveCountUp {
            if canConfigureSession {
                return 0
            }
            let elapsed = totalElapsedFocusSeconds(at: currentDate)
            return Double(elapsed % 3600) / 3600.0
        }

        if canConfigureSession {
            return dialConfigurationProgress
        }

        guard let snapshot = sessionState.snapshot,
              snapshot.plannedDurationSeconds > 0 else {
            return 0
        }

        let remaining = remainingSeconds(at: currentDate)
        let elapsed = snapshot.plannedDurationSeconds - remaining
        return min(max(Double(elapsed) / Double(snapshot.plannedDurationSeconds), 0), 1)
    }

    func updateDurationFromDial(normalizedValue: Double) {
        guard canConfigureSession else {
            return
        }
        isCountUpMode = false
        durationMinutes = FocusClockDialMath.minutes(for: normalizedValue)
        updateRemainingTimeDisplay(at: now())
    }

    func adjustRemainingMinutes(_ deltaMinutes: Int) {
        if canConfigureSession {
            let newMinutes = min(60, max(1, durationMinutes + deltaMinutes))
            durationMinutes = newMinutes
        } else if var snapshot = sessionState.snapshot {
            let deltaSeconds = deltaMinutes * 60
            let newPlanned = max(60, snapshot.plannedDurationSeconds + deltaSeconds)
            snapshot.plannedDurationSeconds = newPlanned
            sessionState.snapshot = snapshot
            try? syncRuntimeSnapshot()
        }
        updateRemainingTimeDisplay(at: now())
    }

    func setDurationMinutes(_ minutes: Int) {
        durationMinutes = min(60, max(1, minutes))
        updateRemainingTimeDisplay(at: now())
    }

    func sessions(for date: Date) -> [FocusSessionRecord] {
        if cachedAllCompletedSessions.isEmpty, let all = try? focusSessionRepository.fetchAll() {
            cachedAllCompletedSessions = all.filter { $0.wasCompleted && $0.durationSeconds > 0 }
        }
        let calendar = AppTimeConfiguration.beijingCalendar
        return cachedAllCompletedSessions.filter { calendar.isDate($0.startedAt, inSameDayAs: date) }
    }

    func totalFocusMinutes(for date: Date) -> Int {
        sessions(for: date).reduce(0) { $0 + max(1, Int(ceil(Double($1.durationSeconds) / 60))) }
    }

    func startSession() {
        guard let selectedTaskSelection else {
            errorMessage = availableTaskSelections.isEmpty
                ? AppText.tr("Create a task in Today first.")
                : AppText.tr("Select a Today task first.")
            return
        }

        if !isCountUpMode {
            guard durationMinutes > 0 else {
                errorMessage = AppText.tr("Turn the dial above 0 first.")
                return
            }
        }

        let plannedMinutes = isCountUpMode ? 60 : clampedDurationMinutes(durationMinutes)
        let trimmedIntention = selectedTaskSelection.activeTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        intention = trimmedIntention
        if !isCountUpMode {
            durationMinutes = plannedMinutes
        }

        if sessionState.phase == .completed || sessionState.phase == .abandoned {
            sessionState = .idle
            resetTracking()
        }

        dispatch(
            .startSession(
                intention: trimmedIntention,
                durationSeconds: isCountUpMode ? 86400 : plannedMinutes * 60
            ),
            fallbackMessage: AppText.tr("Unable to start session.")
        )
    }

    func startTaskSession(title: String, estimatedMinutes: Int) {
        guard canConfigureSession else {
            errorMessage = AppText.tr("Finish the current session before starting another task.")
            return
        }

        errorMessage = availableTaskSelections.isEmpty
            ? AppText.tr("Create a task in Today first.")
            : AppText.tr("Select a Today task first.")
    }

    func selectTask(_ task: FocusTask, subtask: TaskSubtask? = nil) {
        guard canConfigureSession else {
            return
        }

        guard !task.isCompleted && task.isVisibleInToday(at: now()) else {
            return
        }

        if let subtask {
            selectTask(
                CurrentSessionTaskSelection(task: task, subtask: subtask)
            )
            return
        }

        let remainingSubtasks = task.subtasks.filter { !$0.isCompleted }
        if task.hasSubtasks {
            guard remainingSubtasks.count == 1, let remainingSubtask = remainingSubtasks.first else {
                return
            }

            selectTask(
                CurrentSessionTaskSelection(task: task, subtask: remainingSubtask)
            )
            return
        }

        selectTask(CurrentSessionTaskSelection(task: task))
    }

    func selectTask(_ selection: CurrentSessionTaskSelection) {
        guard canConfigureSession else {
            return
        }

        reloadAvailableTasks()
        guard let refreshedSelection = availableTaskSelections.first(where: { $0 == selection }) else {
            return
        }

        selectedTaskSelection = refreshedSelection
        intention = refreshedSelection.activeTitle
        isCountUpMode = refreshedSelection.isCountUp
        if !refreshedSelection.isCountUp {
            durationMinutes = clampedDurationMinutes(refreshedSelection.estimatedMinutes)
        }
        errorMessage = nil
    }

    func createAndSelectQuickTodayTask(title: String, estimatedMinutes: Int = 25, isCountUp: Bool = false) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let task = FocusTask(title: trimmed, estimatedMinutes: estimatedMinutes, isCountUp: isCountUp)
        try? tasksRepository.save(task)
        reloadAvailableTasks()
        if let selection = availableTaskSelections.first(where: { $0.taskID == task.id }) {
            selectTask(selection)
        }
    }

    func pauseSession() {
        dispatch(.pause, fallbackMessage: AppText.tr("Unable to pause session."))
    }

    func resumeSession() {
        dispatch(.resume, fallbackMessage: AppText.tr("Unable to resume session."))
    }

    func finishSession() {
        finishSession(at: now())
    }

    func abandonSession() {
        dispatch(.abandon, fallbackMessage: AppText.tr("Unable to abandon session."))
    }

    func skipBreak() {
        prepareNextSession()
    }

    func extendSession(byMinutes minutes: Int) {
        dispatch(.extend(minutes: minutes), fallbackMessage: AppText.tr("Unable to extend session."))
    }

    func reloadData() {
        reloadAvailableTasks()
        refreshRecentSessions()
    }

    func selectReflectionMood(_ mood: SessionReflectionMood) {
        guard showReflectionComposer else {
            return
        }
        selectedReflectionMood = mood
        errorMessage = nil
    }

    func submitReflection() {
        submitReflection(using: .completeTask)
    }

    func submitReflectionAndContinueEpisode() {
        let selectedTaskSelectionBeforeSubmit = selectedTaskSelection
        submitReflection(using: .continueEpisode)

        guard errorMessage == nil else {
            return
        }
        guard sessionState.phase == .completed else {
            return
        }
        guard
            let selectedTaskSelection,
            selectedTaskSelection == selectedTaskSelectionBeforeSubmit
        else {
            errorMessage = AppText.tr("Unable to continue because the selected Today task is no longer available.")
            return
        }

        startSession()
    }

    func cancelReflection() {
        guard showReflectionComposer else {
            return
        }
        dispatch(.cancelReflection, fallbackMessage: AppText.tr("Unable to cancel reflection."))
    }

    private func submitReflection(using behavior: ReflectionSubmissionBehavior) {
        guard showReflectionComposer else {
            errorMessage = AppText.tr("Finish a session before submitting reflection.")
            return
        }
        guard pendingReflectionSession != nil else {
            errorMessage = AppText.tr("Unable to find the finished session.")
            return
        }

        reflectionSubmissionBehavior = behavior
        dispatch(.submitReflection, fallbackMessage: AppText.tr("Unable to submit reflection."))
        reflectionSubmissionBehavior = .completeTask
    }

    func handleTimelineTick(at currentDate: Date) {
        currentTickDate = currentDate
        updateRemainingTimeDisplay(at: currentDate)
        guard sessionState.phase == .focusing else {
            return
        }
        guard !isEffectiveCountUp else {
            return
        }
        guard remainingSeconds(at: currentDate) == 0 else {
            return
        }

        finishSession(at: currentDate)
    }

    func syncSessionTimer() {
        let currentDate = now()
        updateRemainingTimeDisplay(at: currentDate)
        switch sessionState.phase {
        case .focusing, .breakRunning:
            startSessionTimer()
        case .idle, .focusPaused, .breakPaused, .reflecting, .completed, .abandoned:
            stopSessionTimer()
        }
        syncAIVisionAuditing()
    }

    // MARK: - AI Vision Supervision

    @Published var aiDistractionNotice: String? = nil
    @Published var activeDistractionVerdict: FocusVerdict? = nil
    private(set) var lastDistractionVerdict: FocusVerdict? = nil
    private var lastDistractionAlertDate: Date? = nil
    private let distractionNotificationId = "todayfocus.ai.distraction"

    private func syncAIVisionAuditing() {
        switch sessionState.phase {
        case .focusing:
            if let prefs = preferencesStore?.preferences, prefs.aiVisionEnabled {
                let targetGoal = intention.isEmpty ? (selectedTaskSelection?.activeTitle ?? "保持目标专注") : intention
                AIVisionCoordinator.shared.startAuditing(
                    preferences: prefs,
                    targetGoal: targetGoal,
                    onDistractionDetected: { [weak self] verdict in
                        Task { @MainActor in
                            self?.handleDistractionDetected(verdict: verdict)
                        }
                    },
                    onFocusRestored: { [weak self] in
                        Task { @MainActor in
                            self?.handleFocusRestored()
                        }
                    }
                )
            } else {
                AIVisionCoordinator.shared.stopAuditing()
                handleFocusRestored()
            }
        case .breakRunning, .idle, .focusPaused, .breakPaused, .reflecting, .completed, .abandoned:
            AIVisionCoordinator.shared.stopAuditing()
            handleFocusRestored()
        }
    }

    private func handleDistractionDetected(verdict: FocusVerdict) {
        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "HH:mm:ss"
        let timeStr = timeFormatter.string(from: verdict.timestamp)
        aiDistractionNotice = "[\(timeStr)] 偏离: \(verdict.currentActivity)"
        activeDistractionVerdict = verdict
        lastDistractionVerdict = verdict

        // 第6章 6.6 安全点（Safepoint）与分级抢占原语 + Linger 防打扰冷却/时段门控：
        // 切屏刚发生 12 秒内先进入缓冲观察（避免查资料瞬时切窗误弹窗），并经主动触达门控决定是否拉响系统通知
        let baseThreshold = preferencesStore?.preferences.aiVisionDebounceThreshold ?? 3
        let hardPreemptThreshold = max(baseThreshold + 2, 5)
        let shouldHardPreempt = AIVisionCoordinator.shared.consecutiveDistractionCount >= hardPreemptThreshold
        let inAppSwitchGrace = AIVisionCoordinator.shared.secondsSinceLastAppSwitch < 12.0 && !shouldHardPreempt
        let proactiveGate = ProactiveRuleEngine.shared.evaluateDeliveryGate(
            category: "视觉分心提醒",
            isCriticalPreempt: shouldHardPreempt
        )

        #if os(macOS)
        if shouldHardPreempt && proactiveGate.allowImmediateDelivery {
            NSApp.requestUserAttention(.criticalRequest)
            for window in NSApp.windows where window.canBecomeMain {
                if window.isMiniaturized {
                    window.deminiaturize(nil)
                }
                window.makeKeyAndOrderFront(nil)
            }
            NSApp.activate(ignoringOtherApps: true)
        } else if !inAppSwitchGrace && proactiveGate.allowImmediateDelivery {
            NSApp.requestUserAttention(.informationalRequest)
        }
        #endif

        let now = Date()
        let shouldSoundAndNotify: Bool
        if let last = lastDistractionAlertDate {
            // 防刷屏：若持续处于分心状态，至少间隔 45 秒再次发出提示音与系统横幅
            shouldSoundAndNotify = now.timeIntervalSince(last) >= 45.0
        } else {
            shouldSoundAndNotify = true
        }

        if shouldSoundAndNotify && !inAppSwitchGrace && proactiveGate.allowImmediateDelivery {
            lastDistractionAlertDate = now
            ProactiveRuleEngine.shared.recordDelivery(now: now)
            #if os(macOS)
            if shouldHardPreempt {
                NSSound.beep()
            }
            #endif
            deliverDistractionNotification(verdict: verdict, timeStr: timeStr)
        }
    }

    func dismissDistractionAlert() {
        activeDistractionVerdict = nil
    }

    /// 用户在分心提示中点击“我在查资料 / 误判纠偏”：清除提醒、沉淀视觉边界集并记录隐式 Clue
    func markDistractionAsFalsePositive(reason: String = "正常查阅目标相关资料") {
        let targetId = activeDistractionVerdict?.id ?? lastDistractionVerdict?.id
        let activityLabel = activeDistractionVerdict?.currentActivity ?? lastDistractionVerdict?.currentActivity ?? "视觉分心提醒"
        AIVisionCoordinator.shared.recordFalsePositiveCorrection(for: targetId, userNote: reason)
        ProactiveRuleEngine.shared.recordImplicitFeedback(
            category: "视觉分心提醒",
            desiredAction: .followUpLater,
            note: "\(activityLabel): \(reason)"
        )
        activeDistractionVerdict = nil
        aiDistractionNotice = nil
    }

    func pauseSessionFromDistraction() {
        activeDistractionVerdict = nil
        pauseSession()
    }

    func showLatestDistractionVerdict() {
        if let last = lastDistractionVerdict {
            activeDistractionVerdict = last
        }
    }

    private func handleFocusRestored() {
        aiDistractionNotice = nil
        activeDistractionVerdict = nil
        lastDistractionVerdict = nil
        lastDistractionAlertDate = nil
        clearDistractionNotification()
    }

    private func deliverDistractionNotification(verdict: FocusVerdict, timeStr: String) {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = "今日专注 · 走神提醒"
        let goalName = intention.isEmpty ? (selectedTaskSelection?.activeTitle ?? "专注任务") : intention
        content.body = "[\(timeStr)] 偏离目标「\(goalName)」：\(verdict.currentActivity)"
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: distractionNotificationId,
            content: content,
            trigger: nil
        )
        center.add(request) { error in
            if let error {
                print("[CurrentSessionViewModel] Notification delivery failed: \(error)")
            }
        }
    }

    private func clearDistractionNotification() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [distractionNotificationId])
        center.removeDeliveredNotifications(withIdentifiers: [distractionNotificationId])
    }

    private func startSessionTimer() {
        sessionTimer?.cancel()
        sessionTimer = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self else { return }
                let currentDate = self.now()
                self.handleTimelineTick(at: currentDate)
            }
    }

    private func stopSessionTimer() {
        sessionTimer?.cancel()
        sessionTimer = nil
    }

    func updateRemainingTimeDisplay(at currentDate: Date) {
        remainingTimeDisplay = isEffectiveCountUp ? elapsedTimeText(at: currentDate) : remainingTimeText(at: currentDate)
        currentProgress = dialProgress(at: currentDate)
    }

    func prepareNextSession() {
        guard canPrepareNextSession else {
            return
        }

        sessionState = .idle
        isCountUpMode = false
        selectedTaskSelection = nil
        intention = ""
        sessionNotes = ""
        selectedReflectionMood = nil
        durationMinutes = preferencesStore?.preferences.defaultFocusDurationMinutes ?? 25
        pendingReflectionSession = nil
        resetTracking()
        errorMessage = nil
        syncSessionTimer()
    }

    private var shouldExposeTaskInMenuBar: Bool {
        switch sessionState.phase {
        case .focusing, .focusPaused, .breakRunning, .breakPaused:
            true
        case .idle, .reflecting, .completed, .abandoned:
            false
        }
    }

    private func finishSession(at eventDate: Date) {
        dispatch(
            .finishFocus,
            fallbackMessage: AppText.tr("Unable to finish session."),
            eventDateOverride: eventDate
        )
    }

    private func dispatch(
        _ event: SessionEvent,
        fallbackMessage: String,
        eventDateOverride: Date? = nil
    ) {
        let previousState = sessionState
        let previousActiveSegmentStartedAt = activeSegmentStartedAt
        let previousCurrentPauseStartedAt = currentPauseStartedAt
        let previousCompletedSegments = completedSegmentsInCurrentSession
        let previousSessionOriginalStartedAt = sessionOriginalStartedAt
        let previousAccumulatedFocusSeconds = accumulatedFocusSeconds
        let previousPendingReflectionSession = pendingReflectionSession
        let previousReflectionMood = selectedReflectionMood
        let previousSessionNotes = sessionNotes
        let previousReflectionSubmissionBehavior = reflectionSubmissionBehavior
        do {
            let previousSnapshot = previousState.snapshot
            let eventDate = eventDateOverride ?? now()
            _ = try SessionReducer.reduce(state: &sessionState, event: event)
            try reconcileTiming(
                after: event,
                previousState: previousState,
                previousSnapshot: previousSnapshot,
                eventDate: eventDate
            )
            try syncRuntimeSnapshot()
            errorMessage = nil
            syncSessionTimer()
        } catch {
            sessionState = previousState
            activeSegmentStartedAt = previousActiveSegmentStartedAt
            currentPauseStartedAt = previousCurrentPauseStartedAt
            completedSegmentsInCurrentSession = previousCompletedSegments
            sessionOriginalStartedAt = previousSessionOriginalStartedAt
            accumulatedFocusSeconds = previousAccumulatedFocusSeconds
            pendingReflectionSession = previousPendingReflectionSession
            selectedReflectionMood = previousReflectionMood
            sessionNotes = previousSessionNotes
            reflectionSubmissionBehavior = previousReflectionSubmissionBehavior
            errorMessage = fallbackMessage
            syncSessionTimer()
        }
    }

    private func reconcileTiming(
        after event: SessionEvent,
        previousState: SessionState,
        previousSnapshot: ActiveSessionSnapshot?,
        eventDate: Date
    ) throws {
        switch event {
        case .startSession:
            if previousState.phase == .completed || previousState.phase == .abandoned {
                sessionNotes = ""
            }
            pendingReflectionSession = nil
            selectedReflectionMood = nil
            sessionOriginalStartedAt = eventDate
            activeSegmentStartedAt = eventDate
            currentPauseStartedAt = nil
            completedSegmentsInCurrentSession = []
            accumulatedFocusSeconds = 0
            #if os(macOS)
            SystemAppPerceptionEngine.shared.activeFocusSessionStartedAt = eventDate
            SystemAppPerceptionEngine.shared.activeFocusIntention = intention
            #endif
            if var snapshot = sessionState.snapshot {
                snapshot.startedAt = eventDate
                sessionState.snapshot = snapshot
            }

        case .pause:
            if let start = activeSegmentStartedAt {
                let end = eventDate
                if end.timeIntervalSince(start) >= 1 {
                    completedSegmentsInCurrentSession.append(
                        FocusTimeSegment(startedAt: start, endedAt: end)
                    )
                }
            }
            accumulatedFocusSeconds += elapsedSeconds(
                since: activeSegmentStartedAt,
                until: eventDate
            )
            activeSegmentStartedAt = nil
            currentPauseStartedAt = eventDate
            if var snapshot = sessionState.snapshot {
                snapshot.plannedDurationSeconds = remainingSeconds(
                    for: previousSnapshot,
                    runningFrom: previousState.phase == .focusing ? previousSnapshot?.startedAt ?? activeSegmentStartedAt : nil,
                    at: eventDate
                )
                snapshot.startedAt = eventDate
                sessionState.snapshot = snapshot
            }

        case .resume:
            currentPauseStartedAt = nil
            activeSegmentStartedAt = eventDate
            if var snapshot = sessionState.snapshot {
                snapshot.startedAt = eventDate
                sessionState.snapshot = snapshot
            }

        case .finishFocus:
            if let previousSnapshot {
                pendingReflectionSession = makePendingReflectionSession(
                    from: previousSnapshot,
                    previousPhase: previousState.phase,
                    eventDate: eventDate
                )
            }
            selectedReflectionMood = nil
            playSessionEndSoundIfNeeded()
            resetTracking()

        case .submitReflection:
            guard let pendingReflectionSession else {
                break
            }
            try persistSubmittedReflection(
                pendingReflectionSession,
                mood: selectedReflectionMood,
                shouldCompleteSelectedTask: reflectionSubmissionBehavior == .completeTask
            )
            self.pendingReflectionSession = nil

        case .cancelReflection:
            if let pendingReflectionSession {
                try persistCancelledReflection(pendingReflectionSession)
            }
            self.pendingReflectionSession = nil
            sessionNotes = ""
            selectedReflectionMood = nil
            resetTracking()
            reloadAvailableTasks()
            refreshRecentSessions()
            onHistoryChanged?()

        case .abandon:
            pendingReflectionSession = nil
            selectedReflectionMood = nil
            sessionNotes = ""
            resetTracking()
            sessionState = .idle
            isCountUpMode = selectedTaskSelection?.isCountUp ?? false
            updateRemainingTimeDisplay(at: eventDate)
            refreshRecentSessions()
            onHistoryChanged?()

        case .extend, .startBreak, .skipBreak, .finishBreak:
            break
        }
    }

    private func syncRuntimeSnapshot() throws {
        guard let snapshotStore else {
            return
        }

        if let snapshot = sessionState.snapshot {
            try snapshotStore.write(snapshot)
        } else {
            try snapshotStore.clear()
        }
    }

    private func remainingSeconds(at currentDate: Date) -> Int {
        switch sessionState.phase {
        case .idle:
            return durationMinutes * 60
        case .focusing:
            return remainingSeconds(
                for: sessionState.snapshot,
                runningFrom: activeSegmentStartedAt,
                at: currentDate
            )
        case .focusPaused, .breakRunning, .breakPaused:
            return sessionState.snapshot?.plannedDurationSeconds ?? durationMinutes * 60
        case .reflecting, .completed, .abandoned:
            return 0
        }
    }

    private func remainingSeconds(
        for snapshot: ActiveSessionSnapshot?,
        runningFrom startDate: Date?,
        at currentDate: Date
    ) -> Int {
        guard let snapshot else {
            return 0
        }

        guard let startDate else {
            return max(0, snapshot.plannedDurationSeconds)
        }

        let elapsed = elapsedSeconds(since: startDate, until: currentDate)
        return max(0, snapshot.plannedDurationSeconds - elapsed)
    }

    private func elapsedSeconds(since startDate: Date?, until endDate: Date) -> Int {
        guard let startDate else {
            return 0
        }
        return max(0, Int(endDate.timeIntervalSince(startDate)))
    }



    private func makePendingReflectionSession(
        from snapshot: ActiveSessionSnapshot,
        previousPhase: SessionPhase,
        eventDate: Date
    ) -> PendingReflectionSession {
        var segments = completedSegmentsInCurrentSession

        if let activeStart = activeSegmentStartedAt {
            if eventDate.timeIntervalSince(activeStart) >= 1 {
                segments.append(FocusTimeSegment(startedAt: activeStart, endedAt: eventDate))
            }
        }

        if segments.isEmpty {
            let focusedSeconds = focusedDurationSeconds(
                previousPhase: previousPhase,
                eventDate: eventDate
            )
            let start = sessionOriginalStartedAt ?? eventDate.addingTimeInterval(-TimeInterval(max(0, focusedSeconds)))
            segments.append(FocusTimeSegment(startedAt: start, endedAt: eventDate))
        }

        return PendingReflectionSession(
            intention: snapshot.intention,
            segments: segments
        )
    }

    private func persistSubmittedReflection(
        _ reflection: PendingReflectionSession,
        mood: SessionReflectionMood?,
        shouldCompleteSelectedTask: Bool
    ) throws {
        let normalizedNotes = sessionNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        var firstRecordID: UUID?
        for segment in reflection.segments {
            let record = FocusSessionRecord(
                intention: reflection.intention,
                startedAt: segment.startedAt,
                endedAt: segment.endedAt,
                notes: normalizedNotes.isEmpty ? nil : normalizedNotes,
                mood: mood,
                wasCompleted: true
            )
            try focusSessionRepository.save(record)
            if firstRecordID == nil {
                firstRecordID = record.id
            }
        }
        if shouldCompleteSelectedTask {
            try completeSelectedTaskIfNeeded(at: reflection.endedAt)
        }
        let focusedMinutes = max(0, Int(round(Double(reflection.totalFocusedSeconds) / 60.0)))
        ExamMemoryStore.shared.recordSessionCompleted(
            intention: reflection.intention,
            durationMinutes: focusedMinutes,
            date: reflection.endedAt
        )
        sessionNotes = ""
        selectedReflectionMood = nil
        reloadAvailableTasks()
        refreshRecentSessions()
        onHistoryChanged?()
        if let firstRecordID {
            onFocusSettled?(
                FocusSettlementReceipt(
                    recordID: firstRecordID,
                    focusedMinutes: focusedMinutes,
                    endedAt: reflection.endedAt,
                    intention: reflection.intention
                )
            )
        }
    }

    private func persistCancelledReflection(_ reflection: PendingReflectionSession) throws {
        let normalizedNotes = sessionNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        for segment in reflection.segments {
            try focusSessionRepository.save(
                FocusSessionRecord(
                    intention: reflection.intention,
                    startedAt: segment.startedAt,
                    endedAt: segment.endedAt,
                    notes: normalizedNotes.isEmpty ? nil : normalizedNotes,
                    mood: selectedReflectionMood,
                    wasCompleted: true
                )
            )
        }
        let focusedMinutes = max(0, Int(round(Double(reflection.totalFocusedSeconds) / 60.0)))
        ExamMemoryStore.shared.recordSessionCompleted(
            intention: reflection.intention,
            durationMinutes: focusedMinutes,
            date: reflection.endedAt
        )
    }

    private func completeSelectedTaskIfNeeded(at completedAt: Date) throws {
        guard let selectedTaskSelection else {
            return
        }

        if let subtaskID = selectedTaskSelection.subtaskID {
            try linkedTaskSettlementCoordinator.completeSubtask(
                taskID: selectedTaskSelection.taskID,
                subtaskID: subtaskID,
                completedAt: completedAt
            )
            return
        }

        try linkedTaskSettlementCoordinator.completeTask(
            id: selectedTaskSelection.taskID,
            completedAt: completedAt
        )
    }

    private func focusedDurationSeconds(
        previousPhase: SessionPhase,
        eventDate: Date
    ) -> Int {
        switch previousPhase {
        case .focusing:
            accumulatedFocusSeconds
                + elapsedSeconds(since: activeSegmentStartedAt, until: eventDate)
        case .focusPaused:
            accumulatedFocusSeconds
        case .idle, .breakRunning, .breakPaused, .reflecting, .completed, .abandoned:
            accumulatedFocusSeconds
        }
    }

    private func resetTracking() {
        activeSegmentStartedAt = nil
        currentPauseStartedAt = nil
        completedSegmentsInCurrentSession = []
        sessionOriginalStartedAt = nil
        accumulatedFocusSeconds = 0
        #if os(macOS)
        SystemAppPerceptionEngine.shared.activeFocusSessionStartedAt = nil
        SystemAppPerceptionEngine.shared.activeFocusIntention = nil
        #endif
    }

    private func playSessionEndSoundIfNeeded() {
        guard selectedTaskSelection != nil else {
            return
        }

        let defaultPreferences = AppPreferences()
        soundEffectPlayer?.play(
            SoundPlaybackRequest(
                assetName: preferencesStore?.preferences.sessionEndSoundName ?? defaultPreferences.sessionEndSoundName,
                volume: preferencesStore?.preferences.sessionEndSoundVolume ?? defaultPreferences.sessionEndSoundVolume
            )
        )
    }

    private func clampedDurationMinutes(_ minutes: Int) -> Int {
        min(
            max(minutes, FocusClockDialMath.minMinutes),
            FocusClockDialMath.maxMinutes
        )
    }

    private func reloadAvailableTasks() {
        do {
            availableTasks = try tasksRepository.fetchAll()
                .filter { !$0.isCompleted && $0.isVisibleInToday(at: now()) }
                .sorted { lhs, rhs in
                    if lhs.createdAt != rhs.createdAt {
                        return lhs.createdAt > rhs.createdAt
                    }
                    return lhs.title < rhs.title
                }
            availableTaskSelections = availableTasks.flatMap(Self.taskSelections(for:))

            if let selectedTaskSelection,
               let refreshedSelection = availableTaskSelections.first(where: { $0 == selectedTaskSelection }) {
                self.selectedTaskSelection = refreshedSelection
                self.isCountUpMode = refreshedSelection.isCountUp
                if !refreshedSelection.isCountUp {
                    self.durationMinutes = clampedDurationMinutes(refreshedSelection.estimatedMinutes)
                }
            } else if selectedTaskSelection != nil && canConfigureSession {
                self.selectedTaskSelection = nil
                intention = ""
            }
        } catch {
            availableTasks = []
            availableTaskSelections = []
        }
    }

    private func refreshRecentSessions() {
        do {
            purgeUncompletedSessionsIfNeeded()
            let fetchLimit = preferencesStore?.preferences.recentSessionsLimit ?? 8
            let all = try focusSessionRepository.fetchAll()
            let completed = all.filter { $0.wasCompleted && $0.durationSeconds > 0 }
            cachedAllCompletedSessions = completed
            recentSessions = completed
                .sorted { lhs, rhs in
                    lhs.endedAt > rhs.endedAt
                }
                .prefix(fetchLimit)
                .map { record in
                    RecentSessionSummary(record: record, referenceDate: now())
                }
        } catch {
            cachedAllCompletedSessions = []
            recentSessions = []
        }
    }

    private func purgeUncompletedSessionsIfNeeded() {
        try? focusSessionRepository.purgeUncompleted()
    }

    private static func taskSelections(for task: FocusTask) -> [CurrentSessionTaskSelection] {
        guard task.hasSubtasks else {
            return [CurrentSessionTaskSelection(task: task)]
        }

        return task.subtasks
            .filter { !$0.isCompleted }
            .map { CurrentSessionTaskSelection(task: task, subtask: $0) }
    }
}
