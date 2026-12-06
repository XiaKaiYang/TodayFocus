import XCTest
import SwiftData
import FocusSessionCore
@testable import FocusSession

@MainActor
final class SettingsViewModelTests: XCTestCase {
    func testResetAllLocalDataClearsRepositoriesAndResetsPreferences() throws {
        let container = try FocusSessionModelContainer.makeInMemory()
        let modelContext = ModelContext(container)
        let focusSessionRepository = FocusSessionRepository(modelContext: modelContext)
        let tasksRepository = TasksRepository(modelContext: modelContext)
        let planGoalsRepository = PlanGoalsRepository(modelContext: modelContext)
        let rulesRepository = BlockingRuleRepository(modelContext: modelContext)
        let eventRepository = DistractionEventRepository(modelContext: modelContext)

        try focusSessionRepository.save(
            FocusSessionRecord(
                intention: "Study RL",
                startedAt: Date(timeIntervalSince1970: 0),
                endedAt: Date(timeIntervalSince1970: 1_500),
                notes: "Bellman update",
                wasCompleted: true
            )
        )
        try tasksRepository.save(
            FocusTask(
                title: "Write derivation",
                estimatedMinutes: 30,
                isCompleted: true,
                createdAt: Date(timeIntervalSince1970: 100),
                completedAt: Date(timeIntervalSince1970: 200)
            )
        )
        try planGoalsRepository.save(
            PlanGoal(
                title: "Study Plan",
                status: .inProgress,
                startAt: Date(timeIntervalSince1970: 0),
                endAt: Date(timeIntervalSince1970: 10_000),
                createdAt: Date(timeIntervalSince1970: 50)
            )
        )
        try rulesRepository.save(
            BlockingRule(
                mode: .deny,
                target: .app(name: "Discord"),
                activeDuringFocus: true,
                activeDuringBreak: false
            )
        )
        try eventRepository.save(
            DistractionEvent(
                kind: .blockedApp(name: "Discord"),
                occurredAt: Date(timeIntervalSince1970: 300)
            )
        )

        let suiteName = UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let preferencesStore = AppPreferencesStore(userDefaults: defaults)
        preferencesStore.updateDefaultFocusDurationMinutes(45)
        preferencesStore.updateLaunchSection(.tasks)
        preferencesStore.updatePlanGoalLaunchExpansion(.expanded)
        preferencesStore.setAutoEnableBlockerDuringFocus(false)
        preferencesStore.updateRecentSessionsLimit(3)

        let viewModel = SettingsViewModel(
            preferencesStore: preferencesStore,
            focusSessionRepository: focusSessionRepository,
            tasksRepository: tasksRepository,
            planGoalsRepository: planGoalsRepository,
            rulesRepository: rulesRepository,
            eventRepository: eventRepository
        )

        XCTAssertEqual(viewModel.dataSummary.focusSessionsCount, 1)
        XCTAssertEqual(viewModel.dataSummary.tasksCount, 1)
        XCTAssertEqual(viewModel.dataSummary.goalsCount, 1)
        XCTAssertEqual(viewModel.dataSummary.blockerRulesCount, 1)
        XCTAssertEqual(viewModel.dataSummary.blockedEventsCount, 1)

        viewModel.resetAllLocalData()

        XCTAssertEqual(viewModel.dataSummary.focusSessionsCount, 0)
        XCTAssertEqual(viewModel.dataSummary.tasksCount, 0)
        XCTAssertEqual(viewModel.dataSummary.goalsCount, 0)
        XCTAssertEqual(viewModel.dataSummary.blockerRulesCount, 0)
        XCTAssertEqual(viewModel.dataSummary.blockedEventsCount, 0)
        XCTAssertEqual(try planGoalsRepository.fetchAll().count, 0)
        XCTAssertEqual(viewModel.preferences.defaultFocusDurationMinutes, 25)
        XCTAssertEqual(viewModel.preferences.launchSection, .tasks)
        XCTAssertEqual(viewModel.preferences.planGoalLaunchExpansion, .collapsed)
        XCTAssertTrue(viewModel.preferences.autoEnableBlockerDuringFocus)
        XCTAssertEqual(viewModel.preferences.recentSessionsLimit, 8)
    }

    func testClearCompletedTasksPreservesPendingTasks() throws {
        let container = try FocusSessionModelContainer.makeInMemory()
        let modelContext = ModelContext(container)
        let tasksRepository = TasksRepository(modelContext: modelContext)
        try tasksRepository.save(
            FocusTask(title: "Pending", estimatedMinutes: 25)
        )
        try tasksRepository.save(
            FocusTask(
                title: "Done",
                estimatedMinutes: 25,
                isCompleted: true,
                createdAt: Date(timeIntervalSince1970: 100),
                completedAt: Date(timeIntervalSince1970: 200)
            )
        )

        let suiteName = UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let preferencesStore = AppPreferencesStore(userDefaults: defaults)
        let viewModel = SettingsViewModel(
            preferencesStore: preferencesStore,
            focusSessionRepository: FocusSessionRepository(modelContext: modelContext),
            tasksRepository: tasksRepository,
            planGoalsRepository: PlanGoalsRepository(modelContext: modelContext),
            rulesRepository: BlockingRuleRepository(modelContext: modelContext),
            eventRepository: DistractionEventRepository(modelContext: modelContext)
        )

        viewModel.clearCompletedTasks()

        XCTAssertEqual(viewModel.dataSummary.tasksCount, 1)
        XCTAssertEqual(try tasksRepository.fetchAll().map(\.title), ["Pending"])
    }

    func testUpdatePlanGoalLaunchExpansionPersistsPreference() throws {
        let suiteName = UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let preferencesStore = AppPreferencesStore(userDefaults: defaults)
        let container = try FocusSessionModelContainer.makeInMemory()
        let modelContext = ModelContext(container)
        let viewModel = SettingsViewModel(
            preferencesStore: preferencesStore,
            focusSessionRepository: FocusSessionRepository(modelContext: modelContext),
            tasksRepository: TasksRepository(modelContext: modelContext),
            planGoalsRepository: PlanGoalsRepository(modelContext: modelContext),
            rulesRepository: BlockingRuleRepository(modelContext: modelContext),
            eventRepository: DistractionEventRepository(modelContext: modelContext)
        )

        viewModel.updatePlanGoalLaunchExpansion(.expanded)

        XCTAssertEqual(
            AppPreferencesStore(userDefaults: defaults).preferences.planGoalLaunchExpansion,
            .expanded
        )
    }

    func testHealthReminderPreferencesUpdateAndPersist() throws {
        let suiteName = UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let preferencesStore = AppPreferencesStore(userDefaults: defaults)
        let container = try FocusSessionModelContainer.makeInMemory()
        let modelContext = ModelContext(container)
        let viewModel = SettingsViewModel(
            preferencesStore: preferencesStore,
            focusSessionRepository: FocusSessionRepository(modelContext: modelContext),
            tasksRepository: TasksRepository(modelContext: modelContext),
            planGoalsRepository: PlanGoalsRepository(modelContext: modelContext),
            rulesRepository: BlockingRuleRepository(modelContext: modelContext),
            eventRepository: DistractionEventRepository(modelContext: modelContext)
        )

        viewModel.setKegelReminderEnabled(true)
        viewModel.updateKegelReminderIntervalMinutes(45)
        viewModel.setWaterReminderEnabled(true)
        viewModel.updateWaterReminderIntervalMinutes(75)

        XCTAssertTrue(viewModel.preferences.kegelReminderEnabled)
        XCTAssertEqual(viewModel.preferences.kegelReminderIntervalMinutes, 45)
        XCTAssertTrue(viewModel.preferences.waterReminderEnabled)
        XCTAssertEqual(viewModel.preferences.waterReminderIntervalMinutes, 75)
    }

    func testHealthReminderHabitMemoryAndPersistence() throws {
        let suiteName = UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let preferencesStore = AppPreferencesStore(userDefaults: defaults)
        let manager = HealthReminderManager(preferencesStore: preferencesStore)

        let container = try FocusSessionModelContainer.makeInMemory()
        let modelContext = ModelContext(container)
        let viewModel = SettingsViewModel(
            preferencesStore: preferencesStore,
            focusSessionRepository: FocusSessionRepository(modelContext: modelContext),
            tasksRepository: TasksRepository(modelContext: modelContext),
            planGoalsRepository: PlanGoalsRepository(modelContext: modelContext),
            rulesRepository: BlockingRuleRepository(modelContext: modelContext),
            eventRepository: DistractionEventRepository(modelContext: modelContext)
        )
        viewModel.bindHealthReminderManager(manager)

        XCTAssertEqual(viewModel.todayKegelCount, 0)
        XCTAssertEqual(viewModel.todayWaterCount, 0)

        // Trigger test reminder
        viewModel.triggerTestKegelReminder()
        XCTAssertNotNil(manager.activePrompt)
        XCTAssertEqual(manager.activePrompt?.type, .kegel)
        XCTAssertEqual(manager.activePrompt?.type.completeActionTitle, "已经提纲")

        // Record completion
        manager.recordCompletion(type: .kegel, snoozeCount: 0)
        XCTAssertNil(manager.activePrompt)
        XCTAssertEqual(viewModel.todayKegelCount, 1)

        // Water test reminder and completion
        viewModel.triggerTestWaterReminder()
        XCTAssertNotNil(manager.activePrompt)
        XCTAssertEqual(manager.activePrompt?.type, .water)
        XCTAssertEqual(manager.activePrompt?.type.completeActionTitle, "已经喝水")

        manager.recordCompletion(type: .water, snoozeCount: 1)
        XCTAssertNil(manager.activePrompt)
        XCTAssertEqual(viewModel.todayWaterCount, 1)

        // Verify persistence across new store instance
        let reloadedStore = AppPreferencesStore(userDefaults: defaults)
        let reloadedManager = HealthReminderManager(preferencesStore: reloadedStore)
        XCTAssertEqual(reloadedManager.todayCount(for: .kegel), 1)
        XCTAssertEqual(reloadedManager.todayCount(for: .water), 1)
    }

    func testHealthReminderAdaptiveIntervalCalculation() throws {
        let suiteName = UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let store = AppPreferencesStore(userDefaults: defaults)
        store.setKegelReminderEnabled(true)
        store.updateKegelReminderIntervalMinutes(30)
        store.setHealthReminderAdaptiveEnabled(true)

        let manager = HealthReminderManager(preferencesStore: store)
        // Baseline with no records
        XCTAssertEqual(manager.adaptiveIntervalMinutes(for: .kegel), 30)

        // User completes with snooze
        manager.recordCompletion(type: .kegel, snoozeCount: 2)
        let adapted = manager.adaptiveIntervalMinutes(for: .kegel)
        XCTAssertGreaterThanOrEqual(adapted, 30)
    }

    func testHealthReminderQueueingAndOverdueScheduling() throws {
        let suiteName = UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let store = AppPreferencesStore(userDefaults: defaults)

        let manager = HealthReminderManager(preferencesStore: store)

        // Both prompts triggered
        manager.triggerTestReminder(type: .water)
        manager.triggerTestReminder(type: .kegel)

        XCTAssertEqual(manager.promptQueue.count, 2)
        XCTAssertEqual(manager.activePrompt?.type, .water)

        // Dismiss water -> kegel automatically becomes active prompt
        manager.recordCompletion(type: .water, snoozeCount: 0)
        XCTAssertEqual(manager.promptQueue.count, 1)
        XCTAssertEqual(manager.activePrompt?.type, .kegel)

        // Dismiss kegel -> queue becomes empty
        manager.recordCompletion(type: .kegel, snoozeCount: 0)
        XCTAssertNil(manager.activePrompt)
        XCTAssertTrue(manager.promptQueue.isEmpty)

        // Next fire dates were persisted to store
        XCTAssertNotNil(store.preferences.nextWaterFireTimestamp)
        XCTAssertNotNil(store.preferences.nextKegelFireTimestamp)
    }
}
