import SwiftData
import XCTest
@testable import FocusSession

@MainActor
final class TasksViewModelSoundTests: XCTestCase {
    func testMarkTaskCompletedPlaysEndingSoonSoundAfterSuccessfulCompletion() throws {
        let container = try FocusSessionModelContainer.makeInMemory()
        let repository = TasksRepository(modelContext: ModelContext(container))
        let soundPlayer = RecordingSoundEffectPlayer()
        let task = FocusTask(title: "Complete checkbox path", estimatedMinutes: 25)
        try repository.save(task)
        let viewModel = TasksViewModel(
            repository: repository,
            soundEffectPlayer: soundPlayer
        )

        viewModel.markTaskCompleted(task)

        let storedTask = try XCTUnwrap(
            try repository.fetchAll().first(where: { $0.id == task.id })
        )
        XCTAssertTrue(storedTask.isCompleted)
        XCTAssertEqual(
            soundPlayer.requests,
            [SoundPlaybackRequest(assetName: "ending-soon.wav", volume: 1)]
        )
    }

    func testWhiteNoiseAuditionTogglesAndUpdates() {
        let store = AppPreferencesStore(userDefaults: UserDefaults(suiteName: UUID().uuidString)!)
        let soundCenter = SoundCenter()
        let vm = WhiteNoiseViewModel(preferencesStore: store, soundCenter: soundCenter)

        XCTAssertNil(vm.previewingCardKey)
        XCTAssertFalse(vm.isCardPreviewing("sessionSound"))

        // Toggle on
        vm.togglePreview(
            cardKey: "sessionSound",
            assetName: vm.preferences.sessionSoundName,
            volume: vm.preferences.sessionSoundVolume,
            isLoop: true
        )
        XCTAssertEqual(vm.previewingCardKey, "sessionSound")
        XCTAssertTrue(vm.isCardPreviewing("sessionSound"))

        // Update sound volume while previewing
        vm.updateSessionSoundVolume(0.8)
        XCTAssertEqual(vm.preferences.sessionSoundVolume, 0.8, accuracy: 0.0001)

        // Switch to different card
        vm.togglePreview(
            cardKey: "breakSound",
            assetName: vm.preferences.breakSoundName,
            volume: vm.preferences.breakSoundVolume,
            isLoop: true
        )
        XCTAssertEqual(vm.previewingCardKey, "breakSound")
        XCTAssertFalse(vm.isCardPreviewing("sessionSound"))
        XCTAssertTrue(vm.isCardPreviewing("breakSound"))

        // Stop preview
        vm.stopPreview()
        XCTAssertNil(vm.previewingCardKey)
        XCTAssertFalse(vm.isCardPreviewing("breakSound"))
    }

    func testSoundCenterPreviewLifecycle() {
        let soundCenter = SoundCenter()
        XCTAssertNil(soundCenter.previewingAssetName)

        soundCenter.startPreview(named: "nonexistent.wav", volume: 0.5, isLoop: false)
        XCTAssertNil(soundCenter.previewingAssetName)

        soundCenter.stopPreview()
        XCTAssertNil(soundCenter.previewingAssetName)
    }
}

private final class RecordingSoundEffectPlayer: SoundEffectPlaying {
    private(set) var requests: [SoundPlaybackRequest] = []

    func play(_ request: SoundPlaybackRequest) {
        requests.append(request)
    }
}
