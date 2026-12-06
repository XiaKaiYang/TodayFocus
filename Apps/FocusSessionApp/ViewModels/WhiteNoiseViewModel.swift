import Combine
import Foundation

@MainActor
final class WhiteNoiseViewModel: ObservableObject {
    @Published private(set) var preferences: AppPreferences
    @Published private(set) var previewingCardKey: String?

    private let preferencesStore: AppPreferencesStore
    private let soundCenter: SoundCenter
    private var cancellables = Set<AnyCancellable>()

    init(
        preferencesStore: AppPreferencesStore = AppPreferencesStore(),
        soundCenter: SoundCenter = SoundCenter()
    ) {
        self.preferencesStore = preferencesStore
        self.soundCenter = soundCenter
        preferences = preferencesStore.preferences

        preferencesStore.$preferences
            .sink { [weak self] in
                self?.preferences = $0
            }
            .store(in: &cancellables)

        soundCenter.$previewingAssetName
            .dropFirst()
            .sink { [weak self] asset in
                if asset == nil {
                    self?.previewingCardKey = nil
                }
            }
            .store(in: &cancellables)
    }

    var sessionSoundOptions: [AppDropdownOption<String>] {
        Self.ambientSoundAssetNames.map(Self.soundOption(for:))
    }

    var sessionEndSoundOptions: [AppDropdownOption<String>] {
        Self.eventSoundAssetNames.map(Self.soundOption(for:))
    }

    var breakSoundOptions: [AppDropdownOption<String>] {
        Self.ambientSoundAssetNames.map(Self.soundOption(for:))
    }

    var breakEndSoundOptions: [AppDropdownOption<String>] {
        Self.eventSoundAssetNames.map(Self.soundOption(for:))
    }

    func isCardPreviewing(_ cardKey: String) -> Bool {
        previewingCardKey == cardKey
    }

    func togglePreview(cardKey: String, assetName: String, volume: Double, isLoop: Bool) {
        if previewingCardKey == cardKey {
            stopPreview()
        } else {
            soundCenter.startPreview(named: assetName, volume: volume, isLoop: isLoop)
            if soundCenter.previewingAssetName != nil {
                previewingCardKey = cardKey
            } else {
                previewingCardKey = nil
            }
        }
    }

    func stopPreview() {
        previewingCardKey = nil
        soundCenter.stopPreview()
    }

    func setBackgroundSoundEnabled(_ isEnabled: Bool) {
        preferencesStore.setBackgroundSoundEnabled(isEnabled)
    }

    func updateSessionSoundName(_ assetName: String) {
        preferencesStore.updateSessionSoundName(assetName)
        if previewingCardKey == "sessionSound" {
            soundCenter.startPreview(named: assetName, volume: preferences.sessionSoundVolume, isLoop: true)
        }
    }

    func updateSessionSoundVolume(_ volume: Double) {
        preferencesStore.updateSessionSoundVolume(volume)
        if previewingCardKey == "sessionSound" {
            soundCenter.updatePreviewVolume(volume)
        }
    }

    func updateSessionEndSoundName(_ assetName: String) {
        preferencesStore.updateSessionEndSoundName(assetName)
        if previewingCardKey == "sessionEndSound" {
            soundCenter.startPreview(named: assetName, volume: preferences.sessionEndSoundVolume, isLoop: false)
        }
    }

    func updateSessionEndSoundVolume(_ volume: Double) {
        preferencesStore.updateSessionEndSoundVolume(volume)
        if previewingCardKey == "sessionEndSound" {
            soundCenter.updatePreviewVolume(volume)
        }
    }

    func updateBreakSoundName(_ assetName: String) {
        preferencesStore.updateBreakSoundName(assetName)
        if previewingCardKey == "breakSound" {
            soundCenter.startPreview(named: assetName, volume: preferences.breakSoundVolume, isLoop: true)
        }
    }

    func updateBreakSoundVolume(_ volume: Double) {
        preferencesStore.updateBreakSoundVolume(volume)
        if previewingCardKey == "breakSound" {
            soundCenter.updatePreviewVolume(volume)
        }
    }

    func updateBreakEndSoundName(_ assetName: String) {
        preferencesStore.updateBreakEndSoundName(assetName)
        if previewingCardKey == "breakEndSound" {
            soundCenter.startPreview(named: assetName, volume: preferences.breakEndSoundVolume, isLoop: false)
        }
    }

    func updateBreakEndSoundVolume(_ volume: Double) {
        preferencesStore.updateBreakEndSoundVolume(volume)
        if previewingCardKey == "breakEndSound" {
            soundCenter.updatePreviewVolume(volume)
        }
    }

    func displayTitle(for assetName: String) -> String {
        Self.displayTitle(for: assetName)
    }

    private static let ambientSoundAssetNames = [
        "Clock Ticking.wav",
        "Duskfall on a River.mp3",
        "Gong.mp3",
        "Kitchen Timer.wav",
        "Light Rain Falling on Forest Floor.mp3",
        "Mountain Atmosphere.mp3",
        "Ocean Waves.mp3",
        "Peaceful Wind Atop a Hill.mp3",
        "Thunder in the Woods.mp3"
    ]

    private static let eventSoundAssetNames = [
        "achievement.wav",
        "confident.wav",
        "ending-soon.wav",
        "eventually.wav",
        "light.wav",
        "stop.wav",
        "default.wav",
        "Clock.m4a",
        "africa.mp3",
        "blocks.mp3",
        "chimes.mp3",
        "crystal.mp3",
        "drip.aac",
        "harp.mp3",
        "jingle.aac",
        "knock.aac",
        "ladder.mp3",
        "lattice.mp3",
        "leap.mp3",
        "matrix.mp3",
        "music_box.mp3",
        "pomo_end.aac",
        "pulse.mp3",
        "spiral.aac",
        "Gong.mp3"
    ]

    private static func soundOption(for assetName: String) -> AppDropdownOption<String> {
        AppDropdownOption(value: assetName, title: displayTitle(for: assetName))
    }

    private static func displayTitle(for assetName: String) -> String {
        let baseName = URL(fileURLWithPath: assetName).deletingPathExtension().lastPathComponent
        let normalizedTitle = baseName
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .localizedCapitalized
        return AppText.tr(normalizedTitle)
    }
}
