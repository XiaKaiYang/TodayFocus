import XCTest

final class CurrentSessionViewSourceTests: XCTestCase {
    func testCurrentSessionViewIncludesReflectionComposerOverlay() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/CurrentSession/CurrentSessionView.swift",
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("showReflectionComposer"))
        XCTAssertTrue(source.contains("🥳"))
        XCTAssertTrue(source.contains("🤩"))
        XCTAssertTrue(source.contains("😐"))
        XCTAssertTrue(source.contains("😞"))
        XCTAssertTrue(source.contains("取消"))
        XCTAssertTrue(source.contains("再来一局"))
        XCTAssertFalse(source.contains("提交并继续"))
    }

    func testCurrentSessionViewUsesTodayTaskOnlySelectorCopy() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/CurrentSession/CurrentSessionView.swift",
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("请先在“今日”里创建任务"))
        XCTAssertTrue(source.contains("请选择一个“今日”任务"))
        XCTAssertFalse(source.contains("Create a task in Tasks first"))
        XCTAssertFalse(source.contains("Select a task"))
    }

    func testCurrentSessionViewRendersFlattenedSubtaskSelectorTitles() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/CurrentSession/CurrentSessionView.swift",
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("availableTaskSelections"))
        XCTAssertTrue(source.contains("selection.selectorTitle"))
        XCTAssertTrue(source.contains("viewModel.selectedTaskSelection"))
    }

    func testCurrentSessionViewDisallowsTimerModeToggleDuringActiveSession() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/CurrentSession/CurrentSessionView.swift",
            encoding: .utf8
        )

        XCTAssertFalse(source.contains("点击切正计时"))
        XCTAssertFalse(source.contains("点击切倒计时"))
    }

    func testCurrentSessionViewSupportsFullscreenFocusWithClockAndNotes() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/CurrentSession/CurrentSessionView.swift",
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("fullscreenFocusView"))
        XCTAssertTrue(source.contains("fullscreenActiveFocusContent"))
        XCTAssertTrue(source.contains("fullscreenNotesRecordPanel"))
        XCTAssertTrue(source.contains("fullscreenIdleDialContent"))
        XCTAssertTrue(source.contains("isFullscreenActive"))
        XCTAssertTrue(source.contains("viewModel.toggleFullscreen()"))
        XCTAssertTrue(source.contains("viewModel.exitFullscreen()"))
        XCTAssertTrue(source.contains("onExitCommand"))
        XCTAssertTrue(source.contains("专注随手记"))
        XCTAssertTrue(source.contains("fullscreenTopBar"))
    }

    func testAISupervisionBadgeUsesConciseLabelsAndDefensiveLayout() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/CurrentSession/CurrentSessionView.swift",
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("专注偏离"))
        XCTAssertTrue(source.contains("AI 正在守护"))
        XCTAssertTrue(source.contains("viewModel.showLatestDistractionVerdict()"))
        XCTAssertTrue(source.contains(".help(badgeNotice)"))
        XCTAssertTrue(source.contains("Spacer(minLength: 8)"))
        XCTAssertTrue(source.contains(".layoutPriority(2)"))
    }
}
