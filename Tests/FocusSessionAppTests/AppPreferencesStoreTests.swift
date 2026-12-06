import XCTest
@testable import FocusSession

@MainActor
final class AppPreferencesStoreTests: XCTestCase {
    func testDefaultsMatchProductBaseline() {
        let suiteName = UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        let store = AppPreferencesStore(userDefaults: defaults)

        XCTAssertEqual(store.preferences.defaultFocusDurationMinutes, 25)
        XCTAssertEqual(store.preferences.launchSection, .tasks)
        XCTAssertEqual(store.preferences.planGoalLaunchExpansion, .collapsed)
        XCTAssertTrue(store.preferences.autoEnableBlockerDuringFocus)
        XCTAssertEqual(store.preferences.recentSessionsLimit, 8)
        XCTAssertTrue(store.preferences.backgroundSoundEnabled)
        XCTAssertEqual(store.preferences.sessionSoundName, "Clock Ticking.wav")
        XCTAssertEqual(store.preferences.sessionSoundVolume, 0.5, accuracy: 0.0001)
        XCTAssertEqual(store.preferences.sessionEndSoundName, "eventually.wav")
        XCTAssertEqual(store.preferences.sessionEndSoundVolume, 0.65, accuracy: 0.0001)
        XCTAssertEqual(store.preferences.breakSoundName, "Ocean Waves.mp3")
        XCTAssertEqual(store.preferences.breakSoundVolume, 0.5, accuracy: 0.0001)
        XCTAssertEqual(store.preferences.breakEndSoundName, "Gong.mp3")
        XCTAssertEqual(store.preferences.breakEndSoundVolume, 0.65, accuracy: 0.0001)
        XCTAssertTrue(store.preferences.kegelReminderEnabled)
        XCTAssertEqual(store.preferences.kegelReminderIntervalMinutes, 60)
        XCTAssertTrue(store.preferences.waterReminderEnabled)
        XCTAssertEqual(store.preferences.waterReminderIntervalMinutes, 30)
    }

    func testUpdatesPersistAcrossStoreInstances() {
        let suiteName = UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        let store = AppPreferencesStore(userDefaults: defaults)
        store.updateDefaultFocusDurationMinutes(40)
        store.updateLaunchSection(.tasks)
        store.updatePlanGoalLaunchExpansion(.expanded)
        store.setAutoEnableBlockerDuringFocus(false)
        store.updateRecentSessionsLimit(12)
        store.setBackgroundSoundEnabled(true)
        store.updateSessionSoundName("Ocean Waves.mp3")
        store.updateSessionSoundVolume(0.22)
        store.updateSessionEndSoundName("achievement.wav")
        store.updateSessionEndSoundVolume(0.91)
        store.updateBreakSoundName("Mountain Atmosphere.mp3")
        store.updateBreakSoundVolume(0.33)
        store.updateBreakEndSoundName("default.wav")
        store.updateBreakEndSoundVolume(0.44)
        store.setKegelReminderEnabled(false)
        store.updateKegelReminderIntervalMinutes(45)
        store.setWaterReminderEnabled(false)
        store.updateWaterReminderIntervalMinutes(20)

        let reloadedStore = AppPreferencesStore(userDefaults: defaults)

        XCTAssertEqual(reloadedStore.preferences.defaultFocusDurationMinutes, 40)
        XCTAssertEqual(reloadedStore.preferences.launchSection, .tasks)
        XCTAssertEqual(reloadedStore.preferences.planGoalLaunchExpansion, .expanded)
        XCTAssertFalse(reloadedStore.preferences.autoEnableBlockerDuringFocus)
        XCTAssertEqual(reloadedStore.preferences.recentSessionsLimit, 12)
        XCTAssertTrue(reloadedStore.preferences.backgroundSoundEnabled)
        XCTAssertEqual(reloadedStore.preferences.sessionSoundName, "Ocean Waves.mp3")
        XCTAssertEqual(reloadedStore.preferences.sessionSoundVolume, 0.22, accuracy: 0.0001)
        XCTAssertEqual(reloadedStore.preferences.sessionEndSoundName, "achievement.wav")
        XCTAssertEqual(reloadedStore.preferences.sessionEndSoundVolume, 0.91, accuracy: 0.0001)
        XCTAssertEqual(reloadedStore.preferences.breakSoundName, "Mountain Atmosphere.mp3")
        XCTAssertEqual(reloadedStore.preferences.breakSoundVolume, 0.33, accuracy: 0.0001)
        XCTAssertEqual(reloadedStore.preferences.breakEndSoundName, "default.wav")
        XCTAssertEqual(reloadedStore.preferences.breakEndSoundVolume, 0.44, accuracy: 0.0001)
        XCTAssertFalse(reloadedStore.preferences.kegelReminderEnabled)
        XCTAssertEqual(reloadedStore.preferences.kegelReminderIntervalMinutes, 45)
        XCTAssertFalse(reloadedStore.preferences.waterReminderEnabled)
        XCTAssertEqual(reloadedStore.preferences.waterReminderIntervalMinutes, 20)
    }
}
