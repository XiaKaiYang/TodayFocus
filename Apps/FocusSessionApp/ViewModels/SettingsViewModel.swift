import Combine
import Foundation
import SwiftData

struct SettingsDataSummary: Equatable {
    var focusSessionsCount = 0
    var tasksCount = 0
    var goalsCount = 0
    var blockerRulesCount = 0
    var blockedEventsCount = 0
}

@MainActor
final class SettingsViewModel: ObservableObject {
    @Published private(set) var preferences: AppPreferences
    @Published private(set) var dataSummary = SettingsDataSummary()
    @Published private(set) var errorMessage: String?

    private let preferencesStore: AppPreferencesStore
    private let focusSessionRepository: FocusSessionRepository
    private let tasksRepository: TasksRepository
    private let planGoalsRepository: PlanGoalsRepository
    private let rulesRepository: BlockingRuleRepository
    private let eventRepository: DistractionEventRepository
    private let onDataChanged: (() -> Void)?
    private var cancellables = Set<AnyCancellable>()

    init(
        preferencesStore: AppPreferencesStore = AppPreferencesStore(),
        focusSessionRepository: FocusSessionRepository? = nil,
        tasksRepository: TasksRepository? = nil,
        planGoalsRepository: PlanGoalsRepository? = nil,
        rulesRepository: BlockingRuleRepository? = nil,
        eventRepository: DistractionEventRepository? = nil,
        onDataChanged: (() -> Void)? = nil
    ) {
        let modelContext = ModelContext(FocusSessionModelContainer.shared)
        self.preferencesStore = preferencesStore
        self.focusSessionRepository = focusSessionRepository ?? FocusSessionRepository(modelContext: modelContext)
        self.tasksRepository = tasksRepository ?? TasksRepository(modelContext: modelContext)
        self.planGoalsRepository = planGoalsRepository ?? PlanGoalsRepository(modelContext: modelContext)
        self.rulesRepository = rulesRepository ?? BlockingRuleRepository(modelContext: modelContext)
        self.eventRepository = eventRepository ?? DistractionEventRepository(modelContext: modelContext)
        self.onDataChanged = onDataChanged
        preferences = preferencesStore.preferences

        preferencesStore.$preferences
            .sink { [weak self] in
                self?.preferences = $0
            }
            .store(in: &cancellables)

        reload()
    }

    func updateDefaultFocusDurationMinutes(_ minutes: Int) {
        preferencesStore.updateDefaultFocusDurationMinutes(minutes)
    }

    func updateLaunchSection(_ section: AppSection) {
        preferencesStore.updateLaunchSection(
            AppSection.resolvedLaunchSection(
                preferredSection: section,
                on: AppPlatform.current
            )
        )
    }

    func updatePlanGoalLaunchExpansion(_ expansion: PlanGoalLaunchExpansion) {
        preferencesStore.updatePlanGoalLaunchExpansion(expansion)
    }

    func setAutoEnableBlockerDuringFocus(_ isEnabled: Bool) {
        preferencesStore.setAutoEnableBlockerDuringFocus(isEnabled)
    }

    func updateRecentSessionsLimit(_ limit: Int) {
        preferencesStore.updateRecentSessionsLimit(limit)
    }

    // MARK: - Health Reminders

    private(set) var healthReminderManager: HealthReminderManager?
    private var healthReminderCancellable: AnyCancellable?

    func bindHealthReminderManager(_ manager: HealthReminderManager) {
        self.healthReminderManager = manager
        healthReminderCancellable = manager.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
        objectWillChange.send()
    }

    func setKegelReminderEnabled(_ isEnabled: Bool) {
        preferencesStore.setKegelReminderEnabled(isEnabled)
    }

    func updateKegelReminderIntervalMinutes(_ minutes: Int) {
        preferencesStore.updateKegelReminderIntervalMinutes(minutes)
    }

    func setWaterReminderEnabled(_ isEnabled: Bool) {
        preferencesStore.setWaterReminderEnabled(isEnabled)
    }

    func updateWaterReminderIntervalMinutes(_ minutes: Int) {
        preferencesStore.updateWaterReminderIntervalMinutes(minutes)
    }

    var isHealthReminderAdaptiveEnabled: Bool {
        preferencesStore.preferences.healthReminderAdaptiveEnabled
    }

    func setHealthReminderAdaptiveEnabled(_ isEnabled: Bool) {
        preferencesStore.setHealthReminderAdaptiveEnabled(isEnabled)
    }

    var todayKegelCount: Int {
        healthReminderManager?.todayCount(for: .kegel) ?? 0
    }

    var todayWaterCount: Int {
        healthReminderManager?.todayCount(for: .water) ?? 0
    }

    var nextKegelTimeFormatted: String? {
        healthReminderManager?.nextFireDateFormatted(for: .kegel)
    }

    var nextWaterTimeFormatted: String? {
        healthReminderManager?.nextFireDateFormatted(for: .water)
    }

    var adaptiveKegelIntervalMinutes: Int {
        healthReminderManager?.adaptiveIntervalMinutes(for: .kegel) ?? preferencesStore.preferences.kegelReminderIntervalMinutes
    }

    var adaptiveWaterIntervalMinutes: Int {
        healthReminderManager?.adaptiveIntervalMinutes(for: .water) ?? preferencesStore.preferences.waterReminderIntervalMinutes
    }

    func triggerTestKegelReminder() {
        healthReminderManager?.triggerTestReminder(type: .kegel)
    }

    func triggerTestWaterReminder() {
        healthReminderManager?.triggerTestReminder(type: .water)
    }

    // MARK: - AI Vision Supervision

    func setAIVisionEnabled(_ isEnabled: Bool) {
        preferencesStore.setAIVisionEnabled(isEnabled)
    }

    func updateAIVisionEngineType(_ type: String) {
        preferencesStore.updateAIVisionEngineType(type)
    }

    func updateAIVisionLocalHost(_ host: String) {
        preferencesStore.updateAIVisionLocalHost(host)
    }

    func updateAIVisionLocalModel(_ model: String) {
        preferencesStore.updateAIVisionLocalModel(model)
    }

    func updateAIVisionCloudProvider(_ provider: String) {
        preferencesStore.updateAIVisionCloudProvider(provider)
    }

    func updateAIVisionCloudBaseURL(_ url: String) {
        preferencesStore.updateAIVisionCloudBaseURL(url)
    }

    func updateAIVisionCloudAPIKey(_ key: String) {
        preferencesStore.updateAIVisionCloudAPIKey(key)
    }

    func updateAIVisionCloudModel(_ model: String) {
        preferencesStore.updateAIVisionCloudModel(model)
    }

    func updateAIVisionSamplingIntervalSeconds(_ seconds: Double) {
        preferencesStore.updateAIVisionSamplingIntervalSeconds(seconds)
    }

    func updateAIVisionDebounceThreshold(_ threshold: Int) {
        preferencesStore.updateAIVisionDebounceThreshold(threshold)
    }

    func updateAIVisionExcludedApps(_ apps: String) {
        preferencesStore.updateAIVisionExcludedApps(apps)
    }

    func clearFocusHistory() {
        performDataChange {
            try focusSessionRepository.deleteAll()
        }
    }

    func clearCompletedTasks() {
        performDataChange {
            try tasksRepository.deleteCompleted()
        }
    }

    func clearBlockerActivity() {
        performDataChange {
            try eventRepository.deleteAll()
        }
    }

    func resetAllLocalData() {
        performDataChange {
            try focusSessionRepository.deleteAll()
            try tasksRepository.deleteAll()
            try planGoalsRepository.deleteAll()
            try rulesRepository.deleteAll()
            try eventRepository.deleteAll()
            preferencesStore.reset()
        }
    }

    func reload() {
        do {
            dataSummary = SettingsDataSummary(
                focusSessionsCount: try focusSessionRepository.fetchAll().count,
                tasksCount: try tasksRepository.fetchAll().count,
                goalsCount: try planGoalsRepository.fetchAll().count,
                blockerRulesCount: try rulesRepository.fetchAll().count,
                blockedEventsCount: try eventRepository.fetchAll(limit: 500).count
            )
            errorMessage = nil
        } catch {
            dataSummary = SettingsDataSummary()
            errorMessage = AppText.tr("Unable to load settings data.")
        }
    }

    // Supervision section
    @Published private(set) var supervisionEligibility: SupervisionEligibility = .ineligible(reasons: [.notSignedIn])
    private var supervisionCoordinator: (any SupervisionCoordinatorProtocol)?

    func bindSupervisionCoordinator(_ coordinator: any SupervisionCoordinatorProtocol) {
        supervisionCoordinator = coordinator
        supervisionEligibility = coordinator.eligibility
    }

    func refreshSupervisionEligibility() async {
        guard let supervisionCoordinator else { return }
        await supervisionCoordinator.checkPermissions()
        supervisionEligibility = supervisionCoordinator.eligibility
    }

    func withdrawSupervision() {
        supervisionCoordinator?.stopSupervision()
        supervisionEligibility = .ineligible(reasons: [.notSignedIn])
    }

    private func performDataChange(_ change: () throws -> Void) {
        do {
            try change()
            reload()
            onDataChanged?()
            errorMessage = nil
        } catch {
            errorMessage = AppText.tr("Unable to apply settings change.")
        }
    }
}
