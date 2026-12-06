import XCTest
import SwiftData
import FocusSessionCore
@testable import FocusSession

@MainActor
final class CurrentSessionViewModelTests: XCTestCase {
    func testStartSessionTransitionsIntoFocusingForSelectedTodayTask() throws {
        let harness = try makeHarness()
        let task = try saveTask(
            title: "Ship first vertical slice",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        harness.viewModel.startSession()

        XCTAssertEqual(harness.viewModel.phaseText, "专注中")
        XCTAssertEqual(harness.viewModel.remainingMinutesText, "25 分钟")
        XCTAssertNil(harness.viewModel.errorMessage)
    }

    func testStartSessionWritesRuntimeSnapshotForSelectedTodayTask() throws {
        let snapshotStore = RuntimeSnapshotStore(containerURL: makeTemporaryContainerURL())
        let harness = try makeHarness(snapshotStore: snapshotStore)
        let task = try saveTask(
            title: "Persist current session",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        harness.viewModel.startSession()

        let snapshot = try snapshotStore.read()
        XCTAssertEqual(snapshot.intention, "Persist current session")
        XCTAssertEqual(snapshot.plannedDurationSeconds, 1500)
    }

    func testPauseAndResumeSessionFollowReducerPhases() throws {
        let harness = try makeHarness()
        let task = try saveTask(
            title: "Protect the flow",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        harness.viewModel.startSession()
        harness.viewModel.pauseSession()
        XCTAssertEqual(harness.viewModel.phaseText, "已暂停")

        harness.viewModel.resumeSession()
        XCTAssertEqual(harness.viewModel.phaseText, "专注中")
    }

    func testExtendSessionIncreasesRemainingMinutes() throws {
        let harness = try makeHarness()
        let task = try saveTask(
            title: "Finish the main session UI",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        harness.viewModel.startSession()
        harness.viewModel.extendSession(byMinutes: 5)

        XCTAssertEqual(harness.viewModel.remainingMinutesText, "30 分钟")
    }

    func testFinishSessionTransitionsIntoReflecting() throws {
        let soundPlayer = RecordingCurrentSessionSoundEffectPlayer()
        let harness = try makeHarness(soundEffectPlayer: soundPlayer)
        let task = try saveTask(
            title: "Wrap up the focus block",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        harness.viewModel.startSession()
        harness.viewModel.finishSession()

        XCTAssertEqual(harness.viewModel.phaseText, "复盘中")
        XCTAssertTrue(harness.viewModel.showReflectionComposer)
        XCTAssertNil(harness.viewModel.errorMessage)
        XCTAssertEqual(
            soundPlayer.requests,
            [SoundPlaybackRequest(assetName: "eventually.wav", volume: 0.65)]
        )
    }

    func testFinishSessionWhilePausedTransitionsIntoReflecting() throws {
        let harness = try makeHarness()
        let task = try saveTask(
            title: "Finish from pause",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        harness.viewModel.startSession()
        harness.viewModel.pauseSession()
        harness.viewModel.finishSession()

        XCTAssertEqual(harness.viewModel.phaseText, "复盘中")
        XCTAssertTrue(harness.viewModel.showReflectionComposer)
        XCTAssertNil(harness.viewModel.errorMessage)
    }

    func testFinishSessionClearsRuntimeSnapshot() throws {
        let snapshotStore = RuntimeSnapshotStore(containerURL: makeTemporaryContainerURL())
        let harness = try makeHarness(snapshotStore: snapshotStore)
        let task = try saveTask(
            title: "Persist and clear",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        harness.viewModel.startSession()
        harness.viewModel.finishSession()

        XCTAssertThrowsError(try snapshotStore.read())
    }

    func testSubmittedReflectionCanStartAgainAfterSelectingAnotherTodayTask() throws {
        let harness = try makeHarness()
        let firstTask = try saveTask(
            title: "First block",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        let secondTask = try saveTask(
            title: "Second block",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(firstTask)

        harness.viewModel.startSession()
        harness.viewModel.finishSession()
        harness.viewModel.selectReflectionMood(.focused)
        harness.viewModel.submitReflection()

        harness.viewModel.selectTask(secondTask)
        harness.viewModel.startSession()

        XCTAssertEqual(harness.viewModel.phaseText, "专注中")
        XCTAssertEqual(harness.viewModel.remainingMinutesText, "25 分钟")
        XCTAssertNil(harness.viewModel.errorMessage)
    }

    func testMenuBarTitleUsesTaskTextDuringAnActiveSession() throws {
        let harness = try makeHarness()
        let task = try saveTask(
            title: "Practice listening",
            estimatedMinutes: 30,
            in: harness.tasksRepository
        )

        XCTAssertEqual(harness.viewModel.menuBarTitle, "T")

        harness.viewModel.selectTask(task)
        harness.viewModel.startSession()
        XCTAssertEqual(harness.viewModel.menuBarTitle, "Practice listening")

        harness.viewModel.finishSession()
        XCTAssertEqual(harness.viewModel.menuBarTitle, "T")
    }

    func testStatusItemTitleShowsTaskAndLiveCountdownDuringActiveSession() throws {
        var currentDate = Date(timeIntervalSince1970: 1_000)
        let harness = try makeHarness(now: { currentDate })
        let task = try saveTask(
            title: "Practice listening",
            estimatedMinutes: 30,
            in: harness.tasksRepository
        )

        XCTAssertEqual(harness.viewModel.statusItemTitle(at: currentDate), "T")

        harness.viewModel.selectTask(task)
        harness.viewModel.startSession()
        XCTAssertEqual(
            harness.viewModel.statusItemTitle(at: currentDate),
            "Practice listening · 30:00"
        )

        currentDate.addTimeInterval(61)
        XCTAssertEqual(
            harness.viewModel.statusItemTitle(at: currentDate),
            "Practice listening · 28:59"
        )

        harness.viewModel.finishSession()
        XCTAssertEqual(harness.viewModel.statusItemTitle(at: currentDate), "T")
    }

    func testStatusItemTitleShowsElapsedTimeInCountUpMode() throws {
        var currentDate = Date(timeIntervalSince1970: 1_000)
        let harness = try makeHarness(now: { currentDate })
        let task = try saveTask(
            title: "复现与整理 Anki 卡片",
            estimatedMinutes: 25,
            isCountUp: true,
            in: harness.tasksRepository
        )

        harness.viewModel.selectTask(task)
        harness.viewModel.startSession()

        XCTAssertEqual(
            harness.viewModel.statusItemTitle(at: currentDate),
            "复现与整理 Anki 卡片 · 00:00"
        )

        currentDate.addTimeInterval(6)
        XCTAssertEqual(
            harness.viewModel.statusItemTitle(at: currentDate),
            "复现与整理 Anki 卡片 · 00:06"
        )

        currentDate.addTimeInterval(54)
        XCTAssertEqual(
            harness.viewModel.statusItemTitle(at: currentDate),
            "复现与整理 Anki 卡片 · 01:00"
        )
    }

    func testStartSessionRequiresSelectedTodayTaskWhenNoTodayTasksExist() throws {
        let harness = try makeHarness()
        harness.viewModel.intention = "Manual deep work block"

        harness.viewModel.startSession()

        XCTAssertEqual(harness.viewModel.phaseText, "空闲")
        XCTAssertEqual(harness.viewModel.errorMessage, "请先在“今日”里创建任务。")
    }

    func testStartSessionRequiresSelectedTodayTaskWhenTodayTasksExist() throws {
        let harness = try makeHarness()
        _ = try saveTask(
            title: "Available today",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.reloadData()
        harness.viewModel.intention = "Still should not start manually"

        harness.viewModel.startSession()

        XCTAssertEqual(harness.viewModel.phaseText, "空闲")
        XCTAssertEqual(harness.viewModel.errorMessage, "请先选择一个“今日”任务。")
    }

    func testStartSessionRequiresDurationAboveZero() throws {
        let harness = try makeHarness()
        let task = try saveTask(
            title: "Zero-duration block",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)
        harness.viewModel.durationMinutes = 0

        harness.viewModel.startSession()

        XCTAssertEqual(harness.viewModel.phaseText, "空闲")
        XCTAssertEqual(harness.viewModel.errorMessage, "请先把表盘调到 0 以上。")
    }

    func testSelectTaskLoadsTodayPendingTasksAndConfiguresSession() throws {
        let harness = try makeHarness()
        let pendingTask = try saveTask(
            title: "Write MPC notes",
            estimatedMinutes: 35,
            in: harness.tasksRepository
        )
        _ = try saveTask(
            title: "Old completed task",
            estimatedMinutes: 20,
            isCompleted: true,
            completedAt: Date(),
            in: harness.tasksRepository
        )
        harness.viewModel.reloadData()

        XCTAssertEqual(harness.viewModel.availableTasks.map(\.title), ["Write MPC notes"])

        harness.viewModel.selectTask(pendingTask)

        XCTAssertEqual(harness.viewModel.selectedTaskID, pendingTask.id)
        XCTAssertEqual(harness.viewModel.durationMinutes, 35)
    }

    func testAvailableTaskSelectionsFlattenParentTaskIntoRemainingSubtasks() throws {
        let harness = try makeHarness()
        let parentTask = FocusTask(
            title: "Practice Listening",
            estimatedMinutes: 45,
            subtasks: [
                TaskSubtask(title: "Stairs"),
                TaskSubtask(title: "Sentence shadowing")
            ],
            createdAt: Date(timeIntervalSince1970: 2_000)
        )
        let standaloneTask = FocusTask(
            title: "Write notes",
            estimatedMinutes: 20,
            createdAt: Date(timeIntervalSince1970: 1_000)
        )
        try harness.tasksRepository.save(parentTask)
        try harness.tasksRepository.save(standaloneTask)

        harness.viewModel.reloadData()

        XCTAssertEqual(
            harness.viewModel.availableTaskSelections.map(\.selectorTitle),
            [
                "Practice Listening / Stairs",
                "Practice Listening / Sentence shadowing",
                "Write notes"
            ]
        )
        XCTAssertEqual(
            harness.viewModel.availableTaskSelections.map(\.activeTitle),
            ["Stairs", "Sentence shadowing", "Write notes"]
        )
    }

    func testAvailableTasksOnlyIncludeTodayVisibleTasks() throws {
        let now = Date(timeIntervalSince1970: 3_000)
        let harness = try makeHarness(now: { now })
        _ = try saveTask(
            title: "Visible today",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        _ = try saveTask(
            title: "Visible tomorrow",
            estimatedMinutes: 25,
            visibleFrom: now.addingTimeInterval(60 * 60),
            in: harness.tasksRepository
        )
        harness.viewModel.reloadData()

        XCTAssertEqual(harness.viewModel.availableTasks.map(\.title), ["Visible today"])
    }

    func testSelectTaskIgnoresTasksOutsideTodayList() throws {
        let now = Date(timeIntervalSince1970: 4_000)
        let harness = try makeHarness(now: { now })
        let futureTask = try saveTask(
            title: "Later task",
            estimatedMinutes: 25,
            visibleFrom: now.addingTimeInterval(60 * 60),
            in: harness.tasksRepository
        )

        harness.viewModel.selectTask(futureTask)

        XCTAssertNil(harness.viewModel.selectedTaskID)
        XCTAssertTrue(harness.viewModel.availableTasks.isEmpty)
    }

    func testSelectTaskSubtaskUsesCombinedSelectorTitleAndSubtaskSessionTitle() throws {
        let harness = try makeHarness()
        let task = FocusTask(
            title: "Practice Listening",
            estimatedMinutes: 45,
            subtasks: [
                TaskSubtask(title: "Stairs"),
                TaskSubtask(title: "Sentence shadowing")
            ]
        )
        try harness.tasksRepository.save(task)
        let selectedSubtask = try XCTUnwrap(task.subtasks.last)

        harness.viewModel.selectTask(task, subtask: selectedSubtask)

        XCTAssertEqual(harness.viewModel.selectedTaskTitle, "Practice Listening / Sentence shadowing")
        XCTAssertEqual(harness.viewModel.durationMinutes, 45)

        harness.viewModel.startSession()

        XCTAssertEqual(harness.viewModel.currentIntention, "Sentence shadowing")
        XCTAssertEqual(harness.viewModel.menuBarTitle, "Sentence shadowing")
    }

    func testRemainingTimeCountsDownAndPausesCleanly() throws {
        var currentDate = Date(timeIntervalSince1970: 1_000)
        let harness = try makeHarness(now: { currentDate })
        let task = try saveTask(
            title: "Run a real pomodoro",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        harness.viewModel.startSession()
        XCTAssertEqual(harness.viewModel.remainingTimeText(at: currentDate), "25:00")

        currentDate.addTimeInterval(5 * 60)
        XCTAssertEqual(harness.viewModel.remainingTimeText(at: currentDate), "20:00")

        harness.viewModel.pauseSession()
        currentDate.addTimeInterval(4 * 60)
        XCTAssertEqual(harness.viewModel.remainingTimeText(at: currentDate), "20:00")

        harness.viewModel.resumeSession()
        currentDate.addTimeInterval(60)
        XCTAssertEqual(harness.viewModel.remainingTimeText(at: currentDate), "19:00")
    }

    func testFinishSessionEntersReflectingWithoutPersistingCompletedRecord() throws {
        var currentDate = Date(timeIntervalSince1970: 5_000)
        let harness = try makeHarness(now: { currentDate })
        let task = try saveTask(
            title: "Write RL notes",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        harness.viewModel.startSession()
        currentDate.addTimeInterval(10 * 60)
        harness.viewModel.finishSession()

        XCTAssertEqual(harness.viewModel.phaseText, "复盘中")
        XCTAssertTrue(harness.viewModel.showReflectionComposer)
        let records = try harness.focusRepository.fetchAll()
        XCTAssertEqual(records.count, 0)
    }

    func testInitLoadsRecentSessionsFromHistory() throws {
        let harness = try makeHarness()
        try harness.focusRepository.save(
            FocusSessionRecord(
                intention: "Review dynamic programming",
                startedAt: Date(timeIntervalSince1970: 2_000),
                endedAt: Date(timeIntervalSince1970: 3_500),
                notes: "Value iteration and policy iteration comparison.",
                wasCompleted: true
            )
        )

        let refreshedViewModel = CurrentSessionViewModel(
            snapshotStore: nil,
            focusSessionRepository: harness.focusRepository,
            tasksRepository: harness.tasksRepository
        )

        XCTAssertEqual(refreshedViewModel.recentSessions.count, 1)
        XCTAssertEqual(refreshedViewModel.recentSessions.first?.title, "Review dynamic programming")
        XCTAssertEqual(
            refreshedViewModel.recentSessions.first?.notePreview,
            "Value iteration and policy iteration comparison."
        )
    }

    func testSubmitReflectionPersistsMoodNotesAndRefreshesRecentSessions() throws {
        var currentDate = Date(timeIntervalSince1970: 8_000)
        let harness = try makeHarness(now: { currentDate })
        let task = try saveTask(
            title: "Study policy iteration",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)
        harness.viewModel.sessionNotes = "Need to clarify why policy evaluation converges."

        harness.viewModel.startSession()
        currentDate.addTimeInterval(15 * 60)
        harness.viewModel.finishSession()
        harness.viewModel.selectReflectionMood(.focused)
        harness.viewModel.submitReflection()

        let records = try harness.focusRepository.fetchAll()
        XCTAssertEqual(records.first?.notes, "Need to clarify why policy evaluation converges.")
        XCTAssertEqual(records.first?.mood, .focused)
        XCTAssertEqual(harness.viewModel.recentSessions.count, 1)
        XCTAssertEqual(harness.viewModel.recentSessions.first?.title, "Study policy iteration")
        XCTAssertEqual(harness.viewModel.sessionNotes, "")
        let storedTask = try XCTUnwrap(
            try harness.tasksRepository.fetchAll().first(where: { $0.id == task.id })
        )
        XCTAssertTrue(storedTask.isCompleted)
        XCTAssertEqual(storedTask.completedAt, currentDate)
        XCTAssertNil(harness.viewModel.selectedTaskID)
        XCTAssertEqual(harness.viewModel.availableTasks, [])
    }

    func testSubmitReflectionWithoutMoodCompletesTaskAndPersistsNilMood() throws {
        var currentDate = Date(timeIntervalSince1970: 8_000)
        let harness = try makeHarness(now: { currentDate })
        let task = try saveTask(
            title: "Quick reading",
            estimatedMinutes: 20,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        harness.viewModel.startSession()
        currentDate.addTimeInterval(20 * 60)
        harness.viewModel.finishSession()
        // Submit directly without selecting mood
        harness.viewModel.submitReflection()

        let records = try harness.focusRepository.fetchAll()
        XCTAssertNil(records.first?.mood)
        XCTAssertEqual(harness.viewModel.recentSessions.count, 1)
        XCTAssertEqual(harness.viewModel.recentSessions.first?.title, "Quick reading")
        let storedTask = try XCTUnwrap(
            try harness.tasksRepository.fetchAll().first(where: { $0.id == task.id })
        )
        XCTAssertTrue(storedTask.isCompleted)
        XCTAssertEqual(storedTask.completedAt, currentDate)
        XCTAssertNil(harness.viewModel.selectedTaskID)
    }

    func testSubmitReflectionCompletesOnlySelectedSubtaskAndClearsSelection() throws {
        var currentDate = Date(timeIntervalSince1970: 8_000)
        let harness = try makeHarness(now: { currentDate })
        let task = FocusTask(
            title: "Practice Listening",
            estimatedMinutes: 45,
            subtasks: [
                TaskSubtask(title: "Stairs"),
                TaskSubtask(title: "Sentence shadowing")
            ]
        )
        try harness.tasksRepository.save(task)
        let selectedSubtask = try XCTUnwrap(task.subtasks.first)

        harness.viewModel.selectTask(task, subtask: selectedSubtask)
        harness.viewModel.startSession()
        currentDate.addTimeInterval(45 * 60)
        harness.viewModel.finishSession()
        harness.viewModel.selectReflectionMood(.focused)
        harness.viewModel.submitReflection()

        let storedTask = try XCTUnwrap(
            try harness.tasksRepository.fetchAll().first(where: { $0.id == task.id })
        )
        XCTAssertFalse(storedTask.isCompleted)
        XCTAssertEqual(storedTask.subtasks.map(\.isCompleted), [true, false])
        XCTAssertNil(harness.viewModel.selectedTaskSelection)
        XCTAssertEqual(
            harness.viewModel.availableTaskSelections.map(\.selectorTitle),
            ["Practice Listening / Sentence shadowing"]
        )
    }

    func testSubmittingReflectionForLastRemainingSubtaskCompletesParentTaskAndSettlesLinkedContribution() throws {
        var currentDate = Date(timeIntervalSince1970: 8_000)
        let container = try FocusSessionModelContainer.makeInMemory()
        let modelContext = ModelContext(container)
        let focusRepository = FocusSessionRepository(modelContext: modelContext)
        let tasksRepository = TasksRepository(modelContext: modelContext)
        let planRepository = PlanGoalsRepository(modelContext: modelContext)
        let linkedPlanSubtask = PlanGoalSubtask(
            id: UUID(),
            title: "Listening total",
            baselineValue: 0,
            targetValue: 4,
            unitLabel: "次",
            trackingMode: .quantified,
            goalSharePercent: 100
        )
        try planRepository.save(
            PlanGoal(
                title: "English",
                status: .inProgress,
                startAt: Date(timeIntervalSince1970: 1_000),
                endAt: Date(timeIntervalSince1970: 2_000),
                subtasks: [linkedPlanSubtask]
            )
        )
        let task = FocusTask(
            title: "Practice Listening",
            estimatedMinutes: 45,
            subtasks: [
                TaskSubtask(title: "Stairs", isCompleted: true),
                TaskSubtask(title: "Sentence shadowing")
            ],
            linkedSubtaskID: linkedPlanSubtask.id,
            contributionValue: 1
        )
        try tasksRepository.save(task)
        let coordinator = LinkedTaskSettlementCoordinator(
            tasksRepository: tasksRepository,
            planGoalsRepository: planRepository
        )
        let viewModel = CurrentSessionViewModel(
            snapshotStore: nil,
            focusSessionRepository: focusRepository,
            tasksRepository: tasksRepository,
            linkedTaskSettlementCoordinator: coordinator,
            now: { currentDate }
        )
        let selectedSubtask = try XCTUnwrap(task.subtasks.last)

        viewModel.selectTask(task, subtask: selectedSubtask)
        viewModel.startSession()
        currentDate.addTimeInterval(45 * 60)
        viewModel.finishSession()
        viewModel.selectReflectionMood(.focused)
        viewModel.submitReflection()

        let storedTask = try XCTUnwrap(
            try tasksRepository.fetchAll().first(where: { $0.id == task.id })
        )
        XCTAssertTrue(storedTask.isCompleted)
        XCTAssertEqual(storedTask.subtasks.map(\.isCompleted), [true, true])
        XCTAssertNil(storedTask.linkedSubtaskID)
        XCTAssertEqual(storedTask.settledLinkedSubtaskID, linkedPlanSubtask.id)
        XCTAssertNil(viewModel.selectedTaskSelection)
        XCTAssertEqual(viewModel.availableTaskSelections, [])

        let refreshedGoal = try XCTUnwrap(try planRepository.fetchAll().first)
        XCTAssertEqual(refreshedGoal.subtasks.first?.baselineValue, 1)
    }

    func testSubmitReflectionSettlesLinkedTaskContributionIntoSubtaskAndUnlinksTask() throws {
        var currentDate = Date(timeIntervalSince1970: 8_000)
        let container = try FocusSessionModelContainer.makeInMemory()
        let modelContext = ModelContext(container)
        let focusRepository = FocusSessionRepository(modelContext: modelContext)
        let tasksRepository = TasksRepository(modelContext: modelContext)
        let planRepository = PlanGoalsRepository(modelContext: modelContext)
        let subtask = PlanGoalSubtask(
            id: UUID(),
            title: "A",
            baselineValue: 0,
            targetValue: 4,
            unitLabel: "次",
            trackingMode: .quantified,
            goalSharePercent: 100
        )
        try planRepository.save(
            PlanGoal(
                title: "RL",
                status: .inProgress,
                startAt: Date(timeIntervalSince1970: 1_000),
                endAt: Date(timeIntervalSince1970: 2_000),
                subtasks: [subtask]
            )
        )
        let task = FocusTask(
            title: "Linked focus block",
            estimatedMinutes: 25,
            linkedSubtaskID: subtask.id,
            contributionValue: 1
        )
        try tasksRepository.save(task)
        let coordinator = LinkedTaskSettlementCoordinator(
            tasksRepository: tasksRepository,
            planGoalsRepository: planRepository
        )
        let viewModel = CurrentSessionViewModel(
            snapshotStore: nil,
            focusSessionRepository: focusRepository,
            tasksRepository: tasksRepository,
            linkedTaskSettlementCoordinator: coordinator,
            now: { currentDate }
        )
        viewModel.selectTask(task)

        viewModel.startSession()
        currentDate.addTimeInterval(25 * 60)
        viewModel.finishSession()
        viewModel.selectReflectionMood(.focused)
        viewModel.submitReflection()

        let storedTask = try XCTUnwrap(
            try tasksRepository.fetchAll().first(where: { $0.id == task.id })
        )
        XCTAssertTrue(storedTask.isCompleted)
        XCTAssertNil(storedTask.linkedSubtaskID)
        XCTAssertEqual(storedTask.settledLinkedSubtaskID, subtask.id)

        let refreshedGoal = try XCTUnwrap(try planRepository.fetchAll().first)
        XCTAssertEqual(refreshedGoal.subtasks.first?.baselineValue, 1)
    }

    func testSubmitReflectionAndContinueEpisodeRestartsSameTaskWithoutCompletingIt() throws {
        var currentDate = Date(timeIntervalSince1970: 8_000)
        let harness = try makeHarness(now: { currentDate })
        let task = try saveTask(
            title: "Study policy iteration",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)
        harness.viewModel.sessionNotes = "Need one more block."

        harness.viewModel.startSession()
        currentDate.addTimeInterval(15 * 60)
        harness.viewModel.finishSession()
        harness.viewModel.selectReflectionMood(.focused)
        harness.viewModel.submitReflectionAndContinueEpisode()

        let records = try harness.focusRepository.fetchAll()
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.notes, "Need one more block.")
        XCTAssertEqual(records.first?.mood, .focused)
        XCTAssertEqual(harness.viewModel.phaseText, "专注中")
        XCTAssertEqual(harness.viewModel.remainingMinutesText, "25 分钟")
        XCTAssertEqual(harness.viewModel.selectedTaskID, task.id)
        XCTAssertTrue(try XCTUnwrap(harness.tasksRepository.task(id: task.id)).isCompleted == false)
        XCTAssertEqual(harness.viewModel.sessionNotes, "")
        XCTAssertNil(harness.viewModel.selectedReflectionMood)
    }

    func testSubmitReflectionAndContinueEpisodeWithoutMoodRestartsSameTask() throws {
        var currentDate = Date(timeIntervalSince1970: 8_000)
        let harness = try makeHarness(now: { currentDate })
        let task = try saveTask(
            title: "Study policy iteration",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        harness.viewModel.startSession()
        currentDate.addTimeInterval(15 * 60)
        harness.viewModel.finishSession()
        // Submit and continue directly without selecting mood (再来一局)
        harness.viewModel.submitReflectionAndContinueEpisode()

        let records = try harness.focusRepository.fetchAll()
        XCTAssertEqual(records.count, 1)
        XCTAssertNil(records.first?.mood)
        XCTAssertEqual(harness.viewModel.phaseText, "专注中")
        XCTAssertEqual(harness.viewModel.remainingMinutesText, "25 分钟")
        XCTAssertEqual(harness.viewModel.selectedTaskID, task.id)
        XCTAssertEqual(harness.viewModel.currentIntention, "Study policy iteration")
        XCTAssertTrue(try XCTUnwrap(harness.tasksRepository.task(id: task.id)).isCompleted == false)
        XCTAssertEqual(harness.viewModel.sessionNotes, "")
        XCTAssertNil(harness.viewModel.selectedReflectionMood)
    }

    func testSubmitReflectionAndContinueEpisodeKeepsLinkedContributionUnsettled() throws {
        var currentDate = Date(timeIntervalSince1970: 8_000)
        let container = try FocusSessionModelContainer.makeInMemory()
        let modelContext = ModelContext(container)
        let focusRepository = FocusSessionRepository(modelContext: modelContext)
        let tasksRepository = TasksRepository(modelContext: modelContext)
        let planRepository = PlanGoalsRepository(modelContext: modelContext)
        let subtask = PlanGoalSubtask(
            id: UUID(),
            title: "A",
            baselineValue: 0,
            targetValue: 4,
            unitLabel: "次",
            trackingMode: .quantified,
            goalSharePercent: 100
        )
        try planRepository.save(
            PlanGoal(
                title: "RL",
                status: .inProgress,
                startAt: Date(timeIntervalSince1970: 1_000),
                endAt: Date(timeIntervalSince1970: 2_000),
                subtasks: [subtask]
            )
        )
        let task = FocusTask(
            title: "Linked focus block",
            estimatedMinutes: 25,
            linkedSubtaskID: subtask.id,
            contributionValue: 1
        )
        try tasksRepository.save(task)
        let coordinator = LinkedTaskSettlementCoordinator(
            tasksRepository: tasksRepository,
            planGoalsRepository: planRepository
        )
        let viewModel = CurrentSessionViewModel(
            snapshotStore: nil,
            focusSessionRepository: focusRepository,
            tasksRepository: tasksRepository,
            linkedTaskSettlementCoordinator: coordinator,
            now: { currentDate }
        )
        viewModel.selectTask(task)

        viewModel.startSession()
        currentDate.addTimeInterval(25 * 60)
        viewModel.finishSession()
        viewModel.selectReflectionMood(.focused)
        viewModel.submitReflectionAndContinueEpisode()

        let storedTask = try XCTUnwrap(try tasksRepository.task(id: task.id))
        XCTAssertFalse(storedTask.isCompleted)
        XCTAssertEqual(storedTask.linkedSubtaskID, subtask.id)
        XCTAssertNil(storedTask.settledLinkedSubtaskID)
        XCTAssertEqual(viewModel.phaseText, "专注中")

        let refreshedGoal = try XCTUnwrap(try planRepository.fetchAll().first)
        XCTAssertEqual(refreshedGoal.subtasks.first?.baselineValue, 0)
    }

    func testSubmitReflectionAndContinueEpisodeStaysCompletedWhenSelectionDisappears() throws {
        var currentDate = Date(timeIntervalSince1970: 8_000)
        let harness = try makeHarness(now: { currentDate })
        let task = try saveTask(
            title: "Temporary block",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        harness.viewModel.startSession()
        currentDate.addTimeInterval(15 * 60)
        harness.viewModel.finishSession()
        harness.viewModel.selectReflectionMood(.focused)
        try harness.tasksRepository.completeTask(id: task.id, completedAt: currentDate)

        harness.viewModel.submitReflectionAndContinueEpisode()

        XCTAssertEqual(harness.viewModel.phaseText, "已完成")
        XCTAssertFalse(harness.viewModel.showReflectionComposer)
        XCTAssertEqual(harness.viewModel.errorMessage, "无法继续，因为所选“今日”任务已经不可用。")
        XCTAssertNil(harness.viewModel.selectedTaskSelection)
        XCTAssertEqual(try harness.focusRepository.fetchAll().count, 1)
    }

    func testPrepareNextSessionReturnsToIdleAndClearsCompletedDraft() throws {
        let harness = try makeHarness()
        let task = try saveTask(
            title: "Close the focus loop",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)
        harness.viewModel.sessionNotes = "Keep this visible after finish."

        harness.viewModel.startSession()
        harness.viewModel.finishSession()
        harness.viewModel.selectReflectionMood(.neutral)
        harness.viewModel.submitReflection()
        harness.viewModel.prepareNextSession()

        XCTAssertEqual(harness.viewModel.phaseText, "空闲")
        XCTAssertEqual(harness.viewModel.sessionNotes, "")
        XCTAssertNil(harness.viewModel.selectedTaskID)
    }

    func testCountdownCompletionTriggersReflectionOnlyOnce() throws {
        var currentDate = Date(timeIntervalSince1970: 12_000)
        let harness = try makeHarness(now: { currentDate })
        let task = try saveTask(
            title: "Auto-finish block",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        harness.viewModel.startSession()
        currentDate.addTimeInterval(25 * 60)
        harness.viewModel.handleTimelineTick(at: currentDate)
        harness.viewModel.handleTimelineTick(at: currentDate.addingTimeInterval(1))

        XCTAssertEqual(harness.viewModel.phaseText, "复盘中")
        XCTAssertTrue(harness.viewModel.showReflectionComposer)
        XCTAssertEqual(try harness.focusRepository.fetchAll().count, 0)
    }

    func testCancelReflectionLeavesTaskIncompleteAndPreservesSelectionInTodayList() throws {
        var currentDate = Date(timeIntervalSince1970: 8_000)
        let harness = try makeHarness(now: { currentDate })
        let task = try saveTask(
            title: "Study policy iteration",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)
        harness.viewModel.sessionNotes = "Notes during session"

        harness.viewModel.startSession()
        currentDate.addTimeInterval(25 * 60)
        harness.viewModel.finishSession()

        XCTAssertEqual(harness.viewModel.phaseText, "复盘中")
        XCTAssertTrue(harness.viewModel.showReflectionComposer)

        harness.viewModel.cancelReflection()

        XCTAssertEqual(harness.viewModel.phaseText, "空闲")
        XCTAssertFalse(harness.viewModel.showReflectionComposer)
        XCTAssertEqual(harness.viewModel.sessionNotes, "")
        XCTAssertNil(harness.viewModel.selectedReflectionMood)

        // Verify the task is NOT completed
        let storedTask = try XCTUnwrap(
            try harness.tasksRepository.fetchAll().first(where: { $0.id == task.id })
        )
        XCTAssertFalse(storedTask.isCompleted)
        XCTAssertNil(storedTask.completedAt)

        // Verify the task is still visible in available tasks and selected
        XCTAssertEqual(harness.viewModel.availableTasks.map(\.id), [task.id])
        XCTAssertEqual(harness.viewModel.selectedTaskID, task.id)

        // Verify focus history record was persisted
        let records = try harness.focusRepository.fetchAll()
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.intention, "Study policy iteration")
        XCTAssertEqual(records.first?.notes, "Notes during session")
        XCTAssertEqual(records.first?.wasCompleted, true)
    }

    func testCancelReflectionWithSubtasksLeavesSubtasksIncomplete() throws {
        var currentDate = Date(timeIntervalSince1970: 8_000)
        let harness = try makeHarness(now: { currentDate })
        let task = FocusTask(
            title: "Practice Listening",
            estimatedMinutes: 45,
            subtasks: [
                TaskSubtask(title: "Stairs"),
                TaskSubtask(title: "Sentence shadowing")
            ]
        )
        try harness.tasksRepository.save(task)
        let selectedSubtask = try XCTUnwrap(task.subtasks.first)

        harness.viewModel.selectTask(task, subtask: selectedSubtask)
        harness.viewModel.startSession()
        currentDate.addTimeInterval(45 * 60)
        harness.viewModel.finishSession()

        harness.viewModel.cancelReflection()

        let storedTask = try XCTUnwrap(
            try harness.tasksRepository.fetchAll().first(where: { $0.id == task.id })
        )
        XCTAssertFalse(storedTask.isCompleted)
        XCTAssertEqual(storedTask.subtasks.map(\.isCompleted), [false, false])
        XCTAssertEqual(
            harness.viewModel.availableTaskSelections.map(\.selectorTitle),
            [
                "Practice Listening / Stairs",
                "Practice Listening / Sentence shadowing"
            ]
        )
    }

    func testCancelReflectionWithLinkedGoalLeavesLinkedGoalUnsettled() throws {
        var currentDate = Date(timeIntervalSince1970: 8_000)
        let container = try FocusSessionModelContainer.makeInMemory()
        let modelContext = ModelContext(container)
        let focusRepository = FocusSessionRepository(modelContext: modelContext)
        let tasksRepository = TasksRepository(modelContext: modelContext)
        let planRepository = PlanGoalsRepository(modelContext: modelContext)
        let subtask = PlanGoalSubtask(
            id: UUID(),
            title: "A",
            baselineValue: 0,
            targetValue: 4,
            unitLabel: "次",
            trackingMode: .quantified,
            goalSharePercent: 100
        )
        try planRepository.save(
            PlanGoal(
                title: "RL",
                status: .inProgress,
                startAt: Date(timeIntervalSince1970: 1_000),
                endAt: Date(timeIntervalSince1970: 2_000),
                subtasks: [subtask]
            )
        )
        let task = FocusTask(
            title: "Linked focus block",
            estimatedMinutes: 25,
            linkedSubtaskID: subtask.id,
            contributionValue: 1
        )
        try tasksRepository.save(task)
        let coordinator = LinkedTaskSettlementCoordinator(
            tasksRepository: tasksRepository,
            planGoalsRepository: planRepository
        )
        let viewModel = CurrentSessionViewModel(
            snapshotStore: nil,
            focusSessionRepository: focusRepository,
            tasksRepository: tasksRepository,
            linkedTaskSettlementCoordinator: coordinator,
            now: { currentDate }
        )
        viewModel.selectTask(task)

        viewModel.startSession()
        currentDate.addTimeInterval(25 * 60)
        viewModel.finishSession()
        viewModel.cancelReflection()

        let storedTask = try XCTUnwrap(
            try tasksRepository.fetchAll().first(where: { $0.id == task.id })
        )
        XCTAssertFalse(storedTask.isCompleted)
        XCTAssertEqual(storedTask.linkedSubtaskID, subtask.id)
        XCTAssertNil(storedTask.settledLinkedSubtaskID)

        let refreshedGoal = try XCTUnwrap(try planRepository.fetchAll().first)
        XCTAssertEqual(refreshedGoal.subtasks.first?.baselineValue, 0)
    }

    func testToggleTimerModeAllowedWhenIdleAndIgnoredDuringActiveFocus() throws {
        let harness = try makeHarness()
        let task = try saveTask(
            title: "Focus Task",
            estimatedMinutes: 25,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        // 1. Idle state: toggle should work
        XCTAssertFalse(harness.viewModel.isCountUpMode)
        harness.viewModel.toggleTimerMode()
        XCTAssertTrue(harness.viewModel.isCountUpMode)
        harness.viewModel.toggleTimerMode()
        XCTAssertFalse(harness.viewModel.isCountUpMode)

        // 2. Active session state: toggle must be ignored
        harness.viewModel.startSession()
        XCTAssertEqual(harness.viewModel.phaseText, "专注中")
        XCTAssertFalse(harness.viewModel.canConfigureSession)

        harness.viewModel.toggleTimerMode()
        XCTAssertFalse(harness.viewModel.isCountUpMode, "Timer mode must not toggle while session is active")
    }

    func testSelectingCountUpTaskSwitchesToCountUpModeAndRegularTaskSwitchesToCountdown() throws {
        let harness = try makeHarness()
        let countUpTask = FocusTask(title: "Count Up Task", estimatedMinutes: 30, isCountUp: true)
        try harness.tasksRepository.save(countUpTask)
        let countdownTask = FocusTask(title: "Countdown Task", estimatedMinutes: 45, isCountUp: false)
        try harness.tasksRepository.save(countdownTask)

        harness.viewModel.selectTask(countUpTask)
        XCTAssertTrue(harness.viewModel.isCountUpMode)

        harness.viewModel.selectTask(countdownTask)
        XCTAssertFalse(harness.viewModel.isCountUpMode)
        XCTAssertEqual(harness.viewModel.durationMinutes, 45)
    }

    func testReloadAvailableTasksSyncsCountUpModeAndDurationMinutes() throws {
        let harness = try makeHarness()
        var task = FocusTask(title: "Dynamic Task", estimatedMinutes: 30, isCountUp: false)
        try harness.tasksRepository.save(task)
        harness.viewModel.selectTask(task)
        XCTAssertFalse(harness.viewModel.isCountUpMode)
        XCTAssertEqual(harness.viewModel.durationMinutes, 30)

        // Modify task to count-up in repository and reload
        task.isCountUp = true
        try harness.tasksRepository.save(task)
        harness.viewModel.reloadData()
        XCTAssertTrue(harness.viewModel.isCountUpMode)

        // Modify back to countdown 50 min and reload
        task.isCountUp = false
        task.estimatedMinutes = 50
        try harness.tasksRepository.save(task)
        harness.viewModel.reloadData()
        XCTAssertFalse(harness.viewModel.isCountUpMode)
        XCTAssertEqual(harness.viewModel.durationMinutes, 50)
    }

    private func makeHarness(
        snapshotStore: RuntimeSnapshotStore? = nil,
        soundEffectPlayer: SoundEffectPlaying? = nil,
        now: @escaping () -> Date = Date.init
    ) throws -> (
        viewModel: CurrentSessionViewModel,
        focusRepository: FocusSessionRepository,
        tasksRepository: TasksRepository
    ) {
        let container = try FocusSessionModelContainer.makeInMemory()
        let modelContext = ModelContext(container)
        let focusRepository = FocusSessionRepository(modelContext: modelContext)
        let tasksRepository = TasksRepository(modelContext: modelContext)
        let viewModel = CurrentSessionViewModel(
            snapshotStore: snapshotStore,
            focusSessionRepository: focusRepository,
            tasksRepository: tasksRepository,
            soundEffectPlayer: soundEffectPlayer,
            now: now
        )
        return (viewModel, focusRepository, tasksRepository)
    }

    func testDeletingTodayTaskRemovesItFromAvailableTaskSelectionsAndClearsSelection() throws {
        let harness = try makeHarness()
        let task1 = try saveTask(title: "Task 1", estimatedMinutes: 25, in: harness.tasksRepository)
        let task2 = try saveTask(title: "Task 2", estimatedMinutes: 50, in: harness.tasksRepository)

        harness.viewModel.reloadData()
        XCTAssertEqual(harness.viewModel.availableTaskSelections.count, 2)

        harness.viewModel.selectTask(task1)
        XCTAssertEqual(harness.viewModel.selectedTaskSelection?.taskID, task1.id)

        // Delete task1 from repository (which posts .focusTasksDidChange)
        try harness.tasksRepository.delete(id: task1.id)

        // ViewModel should have refreshed automatically via notification
        XCTAssertEqual(harness.viewModel.availableTaskSelections.count, 1)
        XCTAssertEqual(harness.viewModel.availableTaskSelections.first?.taskID, task2.id)
        XCTAssertNil(harness.viewModel.selectedTaskSelection)
        XCTAssertEqual(harness.viewModel.intention, "")
    }

    private func saveTask(
        title: String,
        estimatedMinutes: Int,
        isCountUp: Bool = false,
        visibleFrom: Date? = nil,
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        in tasksRepository: TasksRepository
    ) throws -> FocusTask {
        let task = FocusTask(
            title: title,
            estimatedMinutes: estimatedMinutes,
            isCountUp: isCountUp,
            isCompleted: isCompleted,
            completedAt: completedAt,
            visibleFrom: visibleFrom
        )
        try tasksRepository.save(task)
        return task
    }

    func testAbandonSessionDoesNotSaveRecordLeavesTaskUnmodifiedAndResetsToIdle() throws {
        var currentDate = Date(timeIntervalSince1970: 8_000)
        let container = try FocusSessionModelContainer.makeInMemory()
        let modelContext = ModelContext(container)
        let focusRepository = FocusSessionRepository(modelContext: modelContext)
        let tasksRepository = TasksRepository(modelContext: modelContext)
        let planRepository = PlanGoalsRepository(modelContext: modelContext)
        let linkedPlanSubtask = PlanGoalSubtask(
            id: UUID(),
            title: "Math Problems",
            baselineValue: 5,
            targetValue: 20,
            unitLabel: "题",
            trackingMode: .quantified,
            goalSharePercent: 100
        )
        try planRepository.save(
            PlanGoal(
                title: "Math Sprint",
                status: .inProgress,
                startAt: Date(timeIntervalSince1970: 1_000),
                endAt: Date(timeIntervalSince1970: 20_000),
                subtasks: [linkedPlanSubtask]
            )
        )
        let task = FocusTask(
            title: "Solve Advanced Math Set",
            estimatedMinutes: 25,
            subtasks: [
                TaskSubtask(title: "Part 1"),
                TaskSubtask(title: "Part 2")
            ],
            linkedSubtaskID: linkedPlanSubtask.id,
            contributionValue: 10
        )
        try tasksRepository.save(task)
        let coordinator = LinkedTaskSettlementCoordinator(
            tasksRepository: tasksRepository,
            planGoalsRepository: planRepository
        )
        let viewModel = CurrentSessionViewModel(
            snapshotStore: nil,
            focusSessionRepository: focusRepository,
            tasksRepository: tasksRepository,
            linkedTaskSettlementCoordinator: coordinator,
            now: { currentDate }
        )

        // 1. Select the task's first subtask and start focus session
        let selectedSubtask = try XCTUnwrap(task.subtasks.first)
        viewModel.selectTask(task, subtask: selectedSubtask)
        XCTAssertNotNil(viewModel.selectedTaskSelection)
        viewModel.startSession()
        XCTAssertEqual(viewModel.sessionState.phase, .focusing)

        // 2. Advance time by 10 minutes (focusing in progress)
        currentDate.addTimeInterval(10 * 60)

        // 3. Abandon session
        viewModel.abandonSession()

        // 4. Verification:
        // A. sessionState must be reset to .idle
        XCTAssertEqual(viewModel.sessionState.phase, .idle)
        XCTAssertTrue(viewModel.canConfigureSession)

        // B. No record persisted in focusSessionRepository
        let allRecords = try focusRepository.fetchAll()
        XCTAssertEqual(allRecords.count, 0)

        // C. viewModel.sessions(for:) returns empty (will not appear in clock outer ring or timeline)
        let dayRecords = viewModel.sessions(for: currentDate)
        XCTAssertEqual(dayRecords.count, 0)
        XCTAssertEqual(viewModel.totalFocusMinutes(for: currentDate), 0)

        // D. Task is unmodified in repository: not completed, contribution untouched
        let storedTask = try XCTUnwrap(
            try tasksRepository.fetchAll().first(where: { $0.id == task.id })
        )
        XCTAssertFalse(storedTask.isCompleted)
        XCTAssertEqual(storedTask.subtasks.map(\.isCompleted), [false, false])
        XCTAssertEqual(storedTask.linkedSubtaskID, linkedPlanSubtask.id)
        XCTAssertEqual(storedTask.contributionValue, 10)
        XCTAssertNil(storedTask.settledContributionValue)

        // E. Linked goal subtask baselineValue did NOT increase
        let refreshedGoal = try XCTUnwrap(try planRepository.fetchAll().first)
        XCTAssertEqual(refreshedGoal.subtasks.first?.baselineValue, 5)
    }

    func testAbandonSessionForDirectTaskLeavesTaskIncompleteAndContributionUnchanged() throws {
        var currentDate = Date(timeIntervalSince1970: 10_000)
        let container = try FocusSessionModelContainer.makeInMemory()
        let modelContext = ModelContext(container)
        let focusRepository = FocusSessionRepository(modelContext: modelContext)
        let tasksRepository = TasksRepository(modelContext: modelContext)
        let planRepository = PlanGoalsRepository(modelContext: modelContext)
        let linkedPlanSubtask = PlanGoalSubtask(
            id: UUID(),
            title: "Reading Pages",
            baselineValue: 10,
            targetValue: 50,
            unitLabel: "页",
            trackingMode: .quantified,
            goalSharePercent: 100
        )
        try planRepository.save(
            PlanGoal(
                title: "Reading Sprint",
                status: .inProgress,
                startAt: Date(timeIntervalSince1970: 1_000),
                endAt: Date(timeIntervalSince1970: 20_000),
                subtasks: [linkedPlanSubtask]
            )
        )
        let task = FocusTask(
            title: "Read Chapter 4",
            estimatedMinutes: 30,
            linkedSubtaskID: linkedPlanSubtask.id,
            contributionValue: 20
        )
        try tasksRepository.save(task)
        let coordinator = LinkedTaskSettlementCoordinator(
            tasksRepository: tasksRepository,
            planGoalsRepository: planRepository
        )
        let viewModel = CurrentSessionViewModel(
            snapshotStore: nil,
            focusSessionRepository: focusRepository,
            tasksRepository: tasksRepository,
            linkedTaskSettlementCoordinator: coordinator,
            now: { currentDate }
        )

        viewModel.selectTask(task)
        XCTAssertNotNil(viewModel.selectedTaskSelection)
        viewModel.startSession()
        XCTAssertEqual(viewModel.sessionState.phase, .focusing)

        currentDate.addTimeInterval(15 * 60)
        viewModel.abandonSession()

        XCTAssertEqual(viewModel.sessionState.phase, .idle)
        XCTAssertEqual(try focusRepository.fetchAll().count, 0)
        XCTAssertEqual(viewModel.sessions(for: currentDate).count, 0)
        XCTAssertEqual(viewModel.totalFocusMinutes(for: currentDate), 0)

        let storedTask = try XCTUnwrap(
            try tasksRepository.fetchAll().first(where: { $0.id == task.id })
        )
        XCTAssertFalse(storedTask.isCompleted)
        XCTAssertEqual(storedTask.linkedSubtaskID, linkedPlanSubtask.id)
        XCTAssertEqual(storedTask.contributionValue, 20)
        XCTAssertNil(storedTask.settledContributionValue)

        let refreshedGoal = try XCTUnwrap(try planRepository.fetchAll().first)
        XCTAssertEqual(refreshedGoal.subtasks.first?.baselineValue, 10)
    }

    func testFullscreenStateToggleAndSync() throws {
        let harness = try makeHarness()
        XCTAssertFalse(harness.viewModel.isFullscreen)

        harness.viewModel.toggleFullscreen()
        XCTAssertTrue(harness.viewModel.isFullscreen)

        harness.viewModel.toggleFullscreen()
        XCTAssertFalse(harness.viewModel.isFullscreen)

        harness.viewModel.syncFullscreenState(isWindowFullScreen: true)
        XCTAssertTrue(harness.viewModel.isFullscreen)

        harness.viewModel.exitFullscreen()
        XCTAssertFalse(harness.viewModel.isFullscreen)
    }

    func testSessionSegmentsTrackDiscreteFocusBlocksAcrossPauses() throws {
        var currentDate = Date(timeIntervalSince1970: 10_000)
        let harness = try makeHarness(now: { currentDate })
        let task = try saveTask(
            title: "Morning deep work",
            estimatedMinutes: 60,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        // 1. Start at T0 (10_000)
        harness.viewModel.startSession()
        XCTAssertEqual(harness.viewModel.completedSegmentsInCurrentSession.count, 0)
        XCTAssertEqual(harness.viewModel.activeSegmentStartedAt, currentDate)

        // 2. Focus for 15 minutes, then pause at T0 + 15m (10_900)
        currentDate.addTimeInterval(15 * 60)
        harness.viewModel.pauseSession()
        XCTAssertEqual(harness.viewModel.completedSegmentsInCurrentSession.count, 1)
        XCTAssertEqual(harness.viewModel.completedSegmentsInCurrentSession.first?.startedAt, Date(timeIntervalSince1970: 10_000))
        XCTAssertEqual(harness.viewModel.completedSegmentsInCurrentSession.first?.endedAt, Date(timeIntervalSince1970: 10_900))
        XCTAssertEqual(harness.viewModel.currentPauseStartedAt, currentDate)
        XCTAssertNil(harness.viewModel.activeSegmentStartedAt)

        // 3. Paused for 30 minutes (lunch/break), then resume at T0 + 45m (12_700)
        currentDate.addTimeInterval(30 * 60)
        harness.viewModel.resumeSession()
        XCTAssertEqual(harness.viewModel.activeSegmentStartedAt, currentDate)
        XCTAssertNil(harness.viewModel.currentPauseStartedAt)
        XCTAssertEqual(harness.viewModel.completedSegmentsInCurrentSession.count, 1)

        // 4. Focus for another 20 minutes, then finish at T0 + 65m (13_900)
        currentDate.addTimeInterval(20 * 60)
        harness.viewModel.finishSession()

        // 5. Submit reflection and verify distinct records are persisted without backward shifting
        harness.viewModel.selectReflectionMood(.focused)
        harness.viewModel.submitReflection()

        let records = try harness.focusRepository.fetchAll().sorted { $0.startedAt < $1.startedAt }
        XCTAssertEqual(records.count, 2)

        // First segment: 10_000 to 10_900 (15 min)
        XCTAssertEqual(records[0].startedAt, Date(timeIntervalSince1970: 10_000))
        XCTAssertEqual(records[0].endedAt, Date(timeIntervalSince1970: 10_900))
        XCTAssertEqual(records[0].durationSeconds, 15 * 60)

        // Second segment: 12_700 to 13_900 (20 min)
        XCTAssertEqual(records[1].startedAt, Date(timeIntervalSince1970: 12_700))
        XCTAssertEqual(records[1].endedAt, Date(timeIntervalSince1970: 13_900))
        XCTAssertEqual(records[1].durationSeconds, 20 * 60)
    }

    func testTotalElapsedFocusSecondsExcludesPauseDuration() throws {
        var currentDate = Date(timeIntervalSince1970: 20_000)
        let harness = try makeHarness(now: { currentDate })
        let task = try saveTask(
            title: "Task with pause timing",
            estimatedMinutes: 50,
            in: harness.tasksRepository
        )
        harness.viewModel.selectTask(task)

        harness.viewModel.startSession()
        currentDate.addTimeInterval(10 * 60) // 10 min focus
        XCTAssertEqual(harness.viewModel.totalElapsedFocusSeconds(at: currentDate), 600)

        harness.viewModel.pauseSession()
        currentDate.addTimeInterval(40 * 60) // 40 min pause
        // Still exactly 600 seconds, pause time is NOT added
        XCTAssertEqual(harness.viewModel.totalElapsedFocusSeconds(at: currentDate), 600)

        harness.viewModel.resumeSession()
        currentDate.addTimeInterval(5 * 60) // 5 min focus
        XCTAssertEqual(harness.viewModel.totalElapsedFocusSeconds(at: currentDate), 900)
    }

    func testDistractionVerdictPresentsAlertAndAllowsDismissalAndPausing() throws {
        var currentDate = Date(timeIntervalSince1970: 8_000)
        let harness = try makeHarness(now: { currentDate })
        let task = FocusTask(title: "Dev Task", estimatedMinutes: 25)
        try harness.tasksRepository.save(task)
        harness.viewModel.reloadData()
        harness.viewModel.selectTask(task, subtask: nil as TaskSubtask?)
        harness.viewModel.durationMinutes = 25
        harness.viewModel.startSession()
        XCTAssertEqual(harness.viewModel.sessionState.phase, SessionPhase.focusing)
        XCTAssertNil(harness.viewModel.activeDistractionVerdict)

        let verdict = FocusVerdict(
            isFocused: false,
            confidence: 0.95,
            currentActivity: "Steam 游戏",
            reasoning: "检测到当前全屏运行 Steam 游戏",
            timestamp: currentDate
        )

        harness.viewModel.activeDistractionVerdict = verdict
        XCTAssertNotNil(harness.viewModel.activeDistractionVerdict)
        XCTAssertEqual(harness.viewModel.activeDistractionVerdict?.currentActivity, "Steam 游戏")

        harness.viewModel.dismissDistractionAlert()
        XCTAssertNil(harness.viewModel.activeDistractionVerdict)
        XCTAssertEqual(harness.viewModel.sessionState.phase, SessionPhase.focusing)

        harness.viewModel.activeDistractionVerdict = verdict
        harness.viewModel.pauseSessionFromDistraction()
        XCTAssertNil(harness.viewModel.activeDistractionVerdict)
        XCTAssertEqual(harness.viewModel.sessionState.phase, SessionPhase.focusPaused)
    }

    private func makeTemporaryContainerURL() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

private final class RecordingCurrentSessionSoundEffectPlayer: SoundEffectPlaying {
    private(set) var requests: [SoundPlaybackRequest] = []

    func play(_ request: SoundPlaybackRequest) {
        requests.append(request)
    }
}
