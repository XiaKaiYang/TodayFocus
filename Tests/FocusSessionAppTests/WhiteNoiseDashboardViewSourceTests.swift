import XCTest
@testable import FocusSession

final class WhiteNoiseDashboardViewSourceTests: XCTestCase {
    func testWhiteNoiseSidebarSectionIsWiredIntoAppShell() throws {
        let root = "\(TestSourceRoot.path)/Apps/FocusSessionApp"
        let appSectionSource = try String(
            contentsOfFile: "\(root)/UI/AppShell/AppSection.swift",
            encoding: .utf8
        )
        let appShellSource = try String(
            contentsOfFile: "\(root)/UI/AppShell/AppShellView.swift",
            encoding: .utf8
        )

        XCTAssertTrue(appSectionSource.contains("case whiteNoise"))
        XCTAssertTrue(appSectionSource.contains("case .whiteNoise"))
        XCTAssertTrue(appSectionSource.contains("\"app.section.whiteNoise.title\""))
        XCTAssertTrue(appSectionSource.contains("\"speaker.wave.3\""))

        XCTAssertTrue(appShellSource.contains("@StateObject private var whiteNoiseViewModel"))
        XCTAssertTrue(appShellSource.contains("let resolvedWhiteNoiseViewModel"))
        XCTAssertTrue(appShellSource.contains("case .whiteNoise"))
        XCTAssertTrue(appShellSource.contains("WhiteNoiseDashboardView(viewModel: whiteNoiseViewModel)"))
    }

    func testWhiteNoiseDashboardExposesAllRequestedSoundCards() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/WhiteNoise/WhiteNoiseDashboardView.swift",
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("Background sound"))
        XCTAssertTrue(source.contains("Session sound"))
        XCTAssertTrue(source.contains("Session end sound"))
        XCTAssertTrue(source.contains("Break sound"))
        XCTAssertTrue(source.contains("Break end sound"))
        XCTAssertTrue(source.contains("Volume"))
        XCTAssertTrue(source.contains("Clock Ticking"))
        XCTAssertTrue(source.contains("Ocean Waves"))
        XCTAssertTrue(source.contains("Gong"))
    }

    func testWhiteNoiseAuditionFeatureIsWired() throws {
        let viewSource = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/WhiteNoise/WhiteNoiseDashboardView.swift",
            encoding: .utf8
        )
        let vmSource = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/ViewModels/WhiteNoiseViewModel.swift",
            encoding: .utf8
        )
        let soundCenterSource = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/Sound/SoundCenter.swift",
            encoding: .utf8
        )

        XCTAssertTrue(viewSource.contains("试听"))
        XCTAssertTrue(viewSource.contains("停止"))
        XCTAssertTrue(viewSource.contains("onTogglePreview"))
        XCTAssertTrue(viewSource.contains("isPreviewing"))
        XCTAssertTrue(vmSource.contains("togglePreview"))
        XCTAssertTrue(vmSource.contains("stopPreview"))
        XCTAssertTrue(soundCenterSource.contains("startPreview"))
        XCTAssertTrue(soundCenterSource.contains("stopPreview"))
    }

    func testAppPreferencesDefaultWhiteNoiseEnabledAndVolume() {
        let prefs = AppPreferences()
        XCTAssertTrue(prefs.backgroundSoundEnabled, "Default background sound should be enabled so users hear white noise out of the box")
        XCTAssertEqual(prefs.sessionSoundVolume, 0.5, accuracy: 0.001, "Default session volume should be 0.5")
        XCTAssertEqual(prefs.breakSoundVolume, 0.5, accuracy: 0.001, "Default break volume should be 0.5")
    }

    func testCurrentSessionViewContainsWhiteNoisePopoverAndTracks() throws {
        let sourcePath = "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/CurrentSession/CurrentSessionView.swift"
        let source = try String(contentsOfFile: sourcePath, encoding: .utf8)

        XCTAssertTrue(source.contains("showWhiteNoisePopover"))
        XCTAssertTrue(source.contains("showWhiteNoisePreparationPopover"))
        XCTAssertTrue(source.contains("whiteNoisePopoverContent"))
        XCTAssertTrue(source.contains("whiteNoiseTracks"))
        XCTAssertTrue(source.contains("currentWhiteNoiseTitle"))

        // Verify tracks
        XCTAssertTrue(source.contains("Light Rain Falling on Forest Floor.mp3"))
        XCTAssertTrue(source.contains("Ocean Waves.mp3"))
        XCTAssertTrue(source.contains("Clock Ticking.wav"))
        XCTAssertTrue(source.contains("Peaceful Wind Atop a Hill.mp3"))
        XCTAssertTrue(source.contains("Thunder in the Woods.mp3"))
        XCTAssertTrue(source.contains("Duskfall on a River.mp3"))
        XCTAssertTrue(source.contains("Mountain Atmosphere.mp3"))
        XCTAssertTrue(source.contains("Kitchen Timer.wav"))
        XCTAssertTrue(source.contains("Gong.mp3"))

        // Verify friendly names
        XCTAssertTrue(source.contains("林间小雨"))
        XCTAssertTrue(source.contains("海浪"))
        XCTAssertTrue(source.contains("时钟滴答"))
        XCTAssertTrue(source.contains("山顶微风"))
        XCTAssertTrue(source.contains("林中雷声"))
        XCTAssertTrue(source.contains("河畔黄昏"))
        XCTAssertTrue(source.contains("山间氛围"))
        XCTAssertTrue(source.contains("厨房计时器"))
        XCTAssertTrue(source.contains("铜锣"))
    }
}
