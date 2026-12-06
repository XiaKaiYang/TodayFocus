import Foundation
import Combine

public enum AppTimeConfiguration {
    public static let beijingTimeZone = TimeZone(identifier: "Asia/Shanghai") ?? TimeZone(secondsFromGMT: 8 * 3600)!

    public static func configureBeijingTimeZone() {
        setenv("TZ", "Asia/Shanghai", 1)
        tzset()
        NSTimeZone.resetSystemTimeZone()
        NSTimeZone.default = beijingTimeZone
    }

    public static var beijingCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = beijingTimeZone
        cal.locale = Locale(identifier: "zh_CN")
        return cal
    }
}

enum PlanGoalLaunchExpansion: String, CaseIterable, Equatable, Hashable {
    case collapsed
    case expanded

    var title: String {
        switch self {
        case .collapsed:
            AppText.tr("Default Collapsed")
        case .expanded:
            AppText.tr("Default Expanded")
        }
    }
}

struct AppPreferences: Equatable {
    var defaultFocusDurationMinutes = 25
    var launchSection: AppSection = .tasks
    var planGoalLaunchExpansion: PlanGoalLaunchExpansion = .collapsed
    var autoEnableBlockerDuringFocus = true
    var recentSessionsLimit = 8
    var backgroundSoundEnabled = true
    var sessionSoundName = "Clock Ticking.wav"
    var sessionSoundVolume = 0.5
    var sessionEndSoundName = "eventually.wav"
    var sessionEndSoundVolume = 0.65
    var breakSoundName = "Ocean Waves.mp3"
    var breakSoundVolume = 0.5
    var breakEndSoundName = "Gong.mp3"
    var breakEndSoundVolume = 0.65

    // MARK: - Health Reminders
    var kegelReminderEnabled = true
    var kegelReminderIntervalMinutes = 60
    var waterReminderEnabled = true
    var waterReminderIntervalMinutes = 30
    var healthReminderAdaptiveEnabled = true
    var healthReminderHistoryJSON = "[]"
    var nextKegelFireTimestamp: Double? = nil
    var nextWaterFireTimestamp: Double? = nil

    // MARK: - AI Vision Supervision
    var aiVisionEnabled = false
    var aiVisionEngineType = "local" // "local" or "cloud"
    var aiVisionLocalHost = "http://127.0.0.1:11434"
    var aiVisionLocalModel = "qwen2.5-vl:7b"
    var aiVisionCloudProvider = "custom" // "openai", "aliyun", "siliconflow", "custom"
    var aiVisionCloudBaseURL = "https://api.openai.com/v1"
    var aiVisionCloudAPIKey = ""
    var aiVisionCloudModel = "gpt-4o-mini"
    var aiVisionSamplingIntervalSeconds = 3.0
    var aiVisionDebounceThreshold = 3
    var aiVisionExcludedApps = ""
}

@MainActor
final class AppPreferencesStore: ObservableObject {
    @Published private(set) var preferences: AppPreferences

    private let userDefaults: UserDefaults

    private enum Key {
        static let defaultFocusDurationMinutes = "preferences.defaultFocusDurationMinutes"
        static let launchSection = "preferences.launchSection"
        static let planGoalLaunchExpansion = "preferences.planGoalLaunchExpansion"
        static let autoEnableBlockerDuringFocus = "preferences.autoEnableBlockerDuringFocus"
        static let recentSessionsLimit = "preferences.recentSessionsLimit"
        static let backgroundSoundEnabled = "preferences.backgroundSoundEnabled"
        static let sessionSoundName = "preferences.sessionSoundName"
        static let sessionSoundVolume = "preferences.sessionSoundVolume"
        static let sessionEndSoundName = "preferences.sessionEndSoundName"
        static let sessionEndSoundVolume = "preferences.sessionEndSoundVolume"
        static let breakSoundName = "preferences.breakSoundName"
        static let breakSoundVolume = "preferences.breakSoundVolume"
        static let breakEndSoundName = "preferences.breakEndSoundName"
        static let breakEndSoundVolume = "preferences.breakEndSoundVolume"
        // Health Reminders
        static let kegelReminderEnabled = "preferences.kegelReminderEnabled"
        static let kegelReminderIntervalMinutes = "preferences.kegelReminderIntervalMinutes"
        static let waterReminderEnabled = "preferences.waterReminderEnabled"
        static let waterReminderIntervalMinutes = "preferences.waterReminderIntervalMinutes"
        static let healthReminderAdaptiveEnabled = "preferences.healthReminderAdaptiveEnabled"
        static let healthReminderHistoryJSON = "preferences.healthReminderHistoryJSON"
        static let nextKegelFireTimestamp = "preferences.nextKegelFireTimestamp"
        static let nextWaterFireTimestamp = "preferences.nextWaterFireTimestamp"
        // AI Vision Supervision
        static let aiVisionEnabled = "preferences.aiVisionEnabled"
        static let aiVisionEngineType = "preferences.aiVisionEngineType"
        static let aiVisionLocalHost = "preferences.aiVisionLocalHost"
        static let aiVisionLocalModel = "preferences.aiVisionLocalModel"
        static let aiVisionCloudProvider = "preferences.aiVisionCloudProvider"
        static let aiVisionCloudBaseURL = "preferences.aiVisionCloudBaseURL"
        static let aiVisionCloudAPIKey = "preferences.aiVisionCloudAPIKey"
        static let aiVisionCloudModel = "preferences.aiVisionCloudModel"
        static let aiVisionSamplingIntervalSeconds = "preferences.aiVisionSamplingIntervalSeconds"
        static let aiVisionDebounceThreshold = "preferences.aiVisionDebounceThreshold"
        static let aiVisionExcludedApps = "preferences.aiVisionExcludedApps"
    }

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        preferences = Self.load(from: userDefaults)
    }

    func updateDefaultFocusDurationMinutes(_ minutes: Int) {
        update {
            $0.defaultFocusDurationMinutes = min(max(minutes, 5), 60)
        }
    }

    func updateLaunchSection(_ section: AppSection) {
        update {
            $0.launchSection = section
        }
    }

    func updatePlanGoalLaunchExpansion(_ expansion: PlanGoalLaunchExpansion) {
        update {
            $0.planGoalLaunchExpansion = expansion
        }
    }

    func setAutoEnableBlockerDuringFocus(_ isEnabled: Bool) {
        update {
            $0.autoEnableBlockerDuringFocus = isEnabled
        }
    }

    func updateRecentSessionsLimit(_ limit: Int) {
        update {
            $0.recentSessionsLimit = min(max(limit, 3), 20)
        }
    }

    func setBackgroundSoundEnabled(_ isEnabled: Bool) {
        update {
            $0.backgroundSoundEnabled = isEnabled
        }
    }

    func updateSessionSoundName(_ name: String) {
        update {
            $0.sessionSoundName = name
        }
    }

    func updateSessionSoundVolume(_ volume: Double) {
        update {
            $0.sessionSoundVolume = Self.clampedVolume(volume)
        }
    }

    func updateSessionEndSoundName(_ name: String) {
        update {
            $0.sessionEndSoundName = name
        }
    }

    func updateSessionEndSoundVolume(_ volume: Double) {
        update {
            $0.sessionEndSoundVolume = Self.clampedVolume(volume)
        }
    }

    func updateBreakSoundName(_ name: String) {
        update {
            $0.breakSoundName = name
        }
    }

    func updateBreakSoundVolume(_ volume: Double) {
        update {
            $0.breakSoundVolume = Self.clampedVolume(volume)
        }
    }

    func updateBreakEndSoundName(_ name: String) {
        update {
            $0.breakEndSoundName = name
        }
    }

    func updateBreakEndSoundVolume(_ volume: Double) {
        update {
            $0.breakEndSoundVolume = Self.clampedVolume(volume)
        }
    }

    // MARK: - Health Reminders

    func setKegelReminderEnabled(_ isEnabled: Bool) {
        update { $0.kegelReminderEnabled = isEnabled }
    }

    func updateKegelReminderIntervalMinutes(_ minutes: Int) {
        update { $0.kegelReminderIntervalMinutes = min(max(minutes, 15), 120) }
    }

    func setWaterReminderEnabled(_ isEnabled: Bool) {
        update { $0.waterReminderEnabled = isEnabled }
    }

    func updateWaterReminderIntervalMinutes(_ minutes: Int) {
        update { $0.waterReminderIntervalMinutes = min(max(minutes, 15), 120) }
    }

    func setHealthReminderAdaptiveEnabled(_ isEnabled: Bool) {
        update { $0.healthReminderAdaptiveEnabled = isEnabled }
    }

    func updateHealthReminderHistoryJSON(_ json: String) {
        update { $0.healthReminderHistoryJSON = json }
    }

    func updateNextKegelFireTimestamp(_ timestamp: Double?) {
        update { $0.nextKegelFireTimestamp = timestamp }
    }

    func updateNextWaterFireTimestamp(_ timestamp: Double?) {
        update { $0.nextWaterFireTimestamp = timestamp }
    }

    // MARK: - AI Vision Supervision

    func setAIVisionEnabled(_ isEnabled: Bool) {
        update { $0.aiVisionEnabled = isEnabled }
    }

    func updateAIVisionEngineType(_ type: String) {
        update { $0.aiVisionEngineType = type }
    }

    func updateAIVisionLocalHost(_ host: String) {
        update { $0.aiVisionLocalHost = host }
    }

    func updateAIVisionLocalModel(_ model: String) {
        update { $0.aiVisionLocalModel = model }
    }

    func updateAIVisionCloudProvider(_ provider: String) {
        update { $0.aiVisionCloudProvider = provider }
    }

    func updateAIVisionCloudBaseURL(_ url: String) {
        update { $0.aiVisionCloudBaseURL = url }
    }

    func updateAIVisionCloudAPIKey(_ key: String) {
        update { $0.aiVisionCloudAPIKey = key }
    }

    func updateAIVisionCloudModel(_ model: String) {
        update { $0.aiVisionCloudModel = model }
    }

    func updateAIVisionSamplingIntervalSeconds(_ seconds: Double) {
        update { $0.aiVisionSamplingIntervalSeconds = min(max(seconds, 1.0), 30.0) }
    }

    func updateAIVisionDebounceThreshold(_ threshold: Int) {
        update { $0.aiVisionDebounceThreshold = min(max(threshold, 1), 10) }
    }

    func updateAIVisionExcludedApps(_ apps: String) {
        update { $0.aiVisionExcludedApps = apps }
    }

    func reset() {
        preferences = AppPreferences()
        persist()
    }


    private func update(_ mutation: (inout AppPreferences) -> Void) {
        var updatedPreferences = preferences
        mutation(&updatedPreferences)
        guard updatedPreferences != preferences else { return }
        preferences = updatedPreferences
        persist()
    }

    private func persist() {
        userDefaults.set(preferences.defaultFocusDurationMinutes, forKey: Key.defaultFocusDurationMinutes)
        userDefaults.set(preferences.launchSection.rawValue, forKey: Key.launchSection)
        userDefaults.set(preferences.planGoalLaunchExpansion.rawValue, forKey: Key.planGoalLaunchExpansion)
        userDefaults.set(preferences.autoEnableBlockerDuringFocus, forKey: Key.autoEnableBlockerDuringFocus)
        userDefaults.set(preferences.recentSessionsLimit, forKey: Key.recentSessionsLimit)
        userDefaults.set(preferences.backgroundSoundEnabled, forKey: Key.backgroundSoundEnabled)
        userDefaults.set(preferences.sessionSoundName, forKey: Key.sessionSoundName)
        userDefaults.set(preferences.sessionSoundVolume, forKey: Key.sessionSoundVolume)
        userDefaults.set(preferences.sessionEndSoundName, forKey: Key.sessionEndSoundName)
        userDefaults.set(preferences.sessionEndSoundVolume, forKey: Key.sessionEndSoundVolume)
        userDefaults.set(preferences.breakSoundName, forKey: Key.breakSoundName)
        userDefaults.set(preferences.breakSoundVolume, forKey: Key.breakSoundVolume)
        userDefaults.set(preferences.breakEndSoundName, forKey: Key.breakEndSoundName)
        userDefaults.set(preferences.breakEndSoundVolume, forKey: Key.breakEndSoundVolume)
        userDefaults.set(preferences.kegelReminderEnabled, forKey: Key.kegelReminderEnabled)
        userDefaults.set(preferences.kegelReminderIntervalMinutes, forKey: Key.kegelReminderIntervalMinutes)
        userDefaults.set(preferences.waterReminderEnabled, forKey: Key.waterReminderEnabled)
        userDefaults.set(preferences.waterReminderIntervalMinutes, forKey: Key.waterReminderIntervalMinutes)
        userDefaults.set(preferences.healthReminderAdaptiveEnabled, forKey: Key.healthReminderAdaptiveEnabled)
        userDefaults.set(preferences.healthReminderHistoryJSON, forKey: Key.healthReminderHistoryJSON)
        if let kegelTs = preferences.nextKegelFireTimestamp {
            userDefaults.set(kegelTs, forKey: Key.nextKegelFireTimestamp)
        } else {
            userDefaults.removeObject(forKey: Key.nextKegelFireTimestamp)
        }
        if let waterTs = preferences.nextWaterFireTimestamp {
            userDefaults.set(waterTs, forKey: Key.nextWaterFireTimestamp)
        } else {
            userDefaults.removeObject(forKey: Key.nextWaterFireTimestamp)
        }
        userDefaults.set(preferences.aiVisionEnabled, forKey: Key.aiVisionEnabled)
        userDefaults.set(preferences.aiVisionEngineType, forKey: Key.aiVisionEngineType)
        userDefaults.set(preferences.aiVisionLocalHost, forKey: Key.aiVisionLocalHost)
        userDefaults.set(preferences.aiVisionLocalModel, forKey: Key.aiVisionLocalModel)
        userDefaults.set(preferences.aiVisionCloudProvider, forKey: Key.aiVisionCloudProvider)
        userDefaults.set(preferences.aiVisionCloudBaseURL, forKey: Key.aiVisionCloudBaseURL)
        userDefaults.set(preferences.aiVisionCloudAPIKey, forKey: Key.aiVisionCloudAPIKey)
        userDefaults.set(preferences.aiVisionCloudModel, forKey: Key.aiVisionCloudModel)
        userDefaults.set(preferences.aiVisionSamplingIntervalSeconds, forKey: Key.aiVisionSamplingIntervalSeconds)
        userDefaults.set(preferences.aiVisionDebounceThreshold, forKey: Key.aiVisionDebounceThreshold)
        userDefaults.set(preferences.aiVisionExcludedApps, forKey: Key.aiVisionExcludedApps)
    }

    private static func load(from userDefaults: UserDefaults) -> AppPreferences {
        var preferences = AppPreferences()

        let storedFocusDuration = userDefaults.integer(forKey: Key.defaultFocusDurationMinutes)
        if storedFocusDuration != 0 {
            preferences.defaultFocusDurationMinutes = min(max(storedFocusDuration, 5), 60)
        }

        if let rawLaunchSection = userDefaults.string(forKey: Key.launchSection),
           let launchSection = AppSection(rawValue: rawLaunchSection) {
            preferences.launchSection = launchSection
        }

        if let rawPlanGoalLaunchExpansion = userDefaults.string(forKey: Key.planGoalLaunchExpansion),
           let planGoalLaunchExpansion = PlanGoalLaunchExpansion(rawValue: rawPlanGoalLaunchExpansion) {
            preferences.planGoalLaunchExpansion = planGoalLaunchExpansion
        }

        if userDefaults.object(forKey: Key.autoEnableBlockerDuringFocus) != nil {
            preferences.autoEnableBlockerDuringFocus = userDefaults.bool(forKey: Key.autoEnableBlockerDuringFocus)
        }

        let storedRecentSessionsLimit = userDefaults.integer(forKey: Key.recentSessionsLimit)
        if storedRecentSessionsLimit != 0 {
            preferences.recentSessionsLimit = min(max(storedRecentSessionsLimit, 3), 20)
        }

        if userDefaults.object(forKey: Key.backgroundSoundEnabled) != nil {
            preferences.backgroundSoundEnabled = userDefaults.bool(forKey: Key.backgroundSoundEnabled)
        }

        if let storedSessionSoundName = userDefaults.string(forKey: Key.sessionSoundName),
           !storedSessionSoundName.isEmpty {
            preferences.sessionSoundName = storedSessionSoundName
        }

        if userDefaults.object(forKey: Key.sessionSoundVolume) != nil {
            preferences.sessionSoundVolume = clampedVolume(userDefaults.double(forKey: Key.sessionSoundVolume))
        }

        if let storedSessionEndSoundName = userDefaults.string(forKey: Key.sessionEndSoundName),
           !storedSessionEndSoundName.isEmpty {
            preferences.sessionEndSoundName = storedSessionEndSoundName
        }

        if userDefaults.object(forKey: Key.sessionEndSoundVolume) != nil {
            preferences.sessionEndSoundVolume = clampedVolume(userDefaults.double(forKey: Key.sessionEndSoundVolume))
        }

        if let storedBreakSoundName = userDefaults.string(forKey: Key.breakSoundName),
           !storedBreakSoundName.isEmpty {
            preferences.breakSoundName = storedBreakSoundName
        }

        if userDefaults.object(forKey: Key.breakSoundVolume) != nil {
            preferences.breakSoundVolume = clampedVolume(userDefaults.double(forKey: Key.breakSoundVolume))
        }

        if let storedBreakEndSoundName = userDefaults.string(forKey: Key.breakEndSoundName),
           !storedBreakEndSoundName.isEmpty {
            preferences.breakEndSoundName = storedBreakEndSoundName
        }

        if userDefaults.object(forKey: Key.breakEndSoundVolume) != nil {
            preferences.breakEndSoundVolume = clampedVolume(userDefaults.double(forKey: Key.breakEndSoundVolume))
        }

        if userDefaults.object(forKey: Key.kegelReminderEnabled) != nil {
            preferences.kegelReminderEnabled = userDefaults.bool(forKey: Key.kegelReminderEnabled)
        } else {
            preferences.kegelReminderEnabled = true
        }

        let storedKegelInterval = userDefaults.integer(forKey: Key.kegelReminderIntervalMinutes)
        if storedKegelInterval != 0 {
            preferences.kegelReminderIntervalMinutes = min(max(storedKegelInterval, 15), 120)
        }

        if userDefaults.object(forKey: Key.waterReminderEnabled) != nil {
            preferences.waterReminderEnabled = userDefaults.bool(forKey: Key.waterReminderEnabled)
        } else {
            preferences.waterReminderEnabled = true
        }

        let storedWaterInterval = userDefaults.integer(forKey: Key.waterReminderIntervalMinutes)
        if storedWaterInterval != 0 {
            preferences.waterReminderIntervalMinutes = min(max(storedWaterInterval, 15), 120)
        }

        if userDefaults.object(forKey: Key.healthReminderAdaptiveEnabled) != nil {
            preferences.healthReminderAdaptiveEnabled = userDefaults.bool(forKey: Key.healthReminderAdaptiveEnabled)
        }

        if let storedHistoryJSON = userDefaults.string(forKey: Key.healthReminderHistoryJSON) {
            preferences.healthReminderHistoryJSON = storedHistoryJSON
        }

        if userDefaults.object(forKey: Key.nextKegelFireTimestamp) != nil {
            let ts = userDefaults.double(forKey: Key.nextKegelFireTimestamp)
            if ts > 0 {
                preferences.nextKegelFireTimestamp = ts
            }
        }

        if userDefaults.object(forKey: Key.nextWaterFireTimestamp) != nil {
            let ts = userDefaults.double(forKey: Key.nextWaterFireTimestamp)
            if ts > 0 {
                preferences.nextWaterFireTimestamp = ts
            }
        }

        if userDefaults.object(forKey: Key.aiVisionEnabled) != nil {
            preferences.aiVisionEnabled = userDefaults.bool(forKey: Key.aiVisionEnabled)
        }
        if let engineType = userDefaults.string(forKey: Key.aiVisionEngineType), !engineType.isEmpty {
            preferences.aiVisionEngineType = engineType
        }
        if let localHost = userDefaults.string(forKey: Key.aiVisionLocalHost), !localHost.isEmpty {
            preferences.aiVisionLocalHost = localHost
        }
        if let localModel = userDefaults.string(forKey: Key.aiVisionLocalModel), !localModel.isEmpty {
            preferences.aiVisionLocalModel = localModel
        }
        if let cloudProvider = userDefaults.string(forKey: Key.aiVisionCloudProvider), !cloudProvider.isEmpty {
            preferences.aiVisionCloudProvider = cloudProvider
        }
        if let cloudBaseURL = userDefaults.string(forKey: Key.aiVisionCloudBaseURL), !cloudBaseURL.isEmpty {
            preferences.aiVisionCloudBaseURL = cloudBaseURL
        }
        if let cloudAPIKey = userDefaults.string(forKey: Key.aiVisionCloudAPIKey) {
            preferences.aiVisionCloudAPIKey = cloudAPIKey
        }
        if let cloudModel = userDefaults.string(forKey: Key.aiVisionCloudModel), !cloudModel.isEmpty {
            preferences.aiVisionCloudModel = cloudModel
        }
        let storedInterval = userDefaults.double(forKey: Key.aiVisionSamplingIntervalSeconds)
        if storedInterval >= 1.0 {
            preferences.aiVisionSamplingIntervalSeconds = min(max(storedInterval, 1.0), 30.0)
        }
        let storedDebounce = userDefaults.integer(forKey: Key.aiVisionDebounceThreshold)
        if storedDebounce >= 1 {
            preferences.aiVisionDebounceThreshold = min(max(storedDebounce, 1), 10)
        }
        if let excluded = userDefaults.string(forKey: Key.aiVisionExcludedApps) {
            preferences.aiVisionExcludedApps = excluded
        }

        return preferences
    }

    private static func clampedVolume(_ volume: Double) -> Double {
        min(max(volume, 0), 1)
    }
}
