import XCTest
@testable import FocusSessionCore

final class FocusDimmingModeTests: XCTestCase {
    func testAppSurfaceThemeCanvasSupportsIsDimmed() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/AppSurfaceTheme.swift",
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("struct AppCanvasBackground: View"))
        XCTAssertTrue(source.contains("var isDimmed: Bool = false"))
        XCTAssertTrue(source.contains("ClaySphereView"))
    }

    func testAppShellViewContainsFocusDimmingAndHover() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/AppShell/AppShellView.swift",
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("isFocusingActive"))
        XCTAssertTrue(source.contains("AppCanvasBackground(isDimmed: isFocusingActive)"))
        XCTAssertTrue(source.contains("WindowChromeConfigurator(isDimmed: isFocusingActive)"))
        XCTAssertTrue(source.contains("isHoveringTopBar"))
        XCTAssertTrue(source.contains(".opacity(isFocusingActive ? (isHoveringTopBar ? 0.92 : 0.22) : 1.0)"))
    }

    func testCurrentSessionViewContainsFocusActiveDimming() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/CurrentSession/CurrentSessionView.swift",
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("isFocusActive"))
        XCTAssertTrue(source.contains("AppCanvasBackground(isDimmed: isFocusActive)"))
        XCTAssertTrue(source.contains("warmCardBackground"))
        XCTAssertTrue(source.contains("runtimeCardBackground"))
    }

    func testWindowChromeConfiguratorSupportsIsDimmed() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/AppShell/WindowChromeConfigurator.swift",
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("var isDimmed: Bool = false"))
        XCTAssertTrue(source.contains("window.backgroundColor = isDimmed"))
    }

    func testAppShellViewKeepsNonFocusPagesDimmedDuringFocus() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/AppShell/AppShellView.swift",
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("isNonFocusSectionDimmed"))
        XCTAssertTrue(source.contains(".brightness(isNonFocusSectionDimmed ? -0.20 : 0)"))
        XCTAssertTrue(source.contains(".colorMultiply(isNonFocusSectionDimmed ? Color(white: 0.65) : Color.white)"))
        XCTAssertTrue(source.contains("正在专注中 · 点击返回专注页面"))
    }

    func testCurrentSessionViewQuadrantLabelsAndNotesClarity() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/CurrentSession/CurrentSessionView.swift",
            encoding: .utf8
        )

        // Quadrant labels check: 00:00 凌晨, 06:00 早上, 12:00 下午, 18:00 晚上
        XCTAssertTrue(source.contains("Text(\"00:00\")"))
        XCTAssertTrue(source.contains("Text(\"凌晨\")"))
        XCTAssertTrue(source.contains("Text(\"06:00\")"))
        XCTAssertTrue(source.contains("Text(\"早上\")"))
        XCTAssertTrue(source.contains("Text(\"12:00\")"))
        XCTAssertTrue(source.contains("Text(\"下午\")"))
        XCTAssertTrue(source.contains("Text(\"18:00\")"))
        XCTAssertTrue(source.contains("Text(\"晚上\")"))

        // Quick notes box check: 15pt font, crisp high contrast styling
        XCTAssertTrue(source.contains("fontSize: 15"))
        XCTAssertTrue(source.contains("promptColor: Color.white.opacity(0.78)"))

        // Menu popover check: 完成专注
        XCTAssertTrue(source.contains("Text(\"完成专注\")"))
    }

    func testTimeTrackBarContainsPeriodLabelsAndRanges() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/CurrentSession/CurrentSessionView.swift",
            encoding: .utf8
        )

        // Time track scale labels contain the period names
        XCTAssertTrue(source.contains("(0, \"00:00\", \"凌晨\", .leading)"))
        XCTAssertTrue(source.contains("(6 * 60, \"06:00\", \"早上\", .center)"))
        XCTAssertTrue(source.contains("(12 * 60, \"12:00\", \"下午\", .center)"))
        XCTAssertTrue(source.contains("(18 * 60, \"18:00\", \"晚上\", .center)"))

        // Period metrics grid displays time range label
        XCTAssertTrue(source.contains("Text(\"\\(period.rawValue) \\(period.timeRangeLabel)\")"))
    }
}
