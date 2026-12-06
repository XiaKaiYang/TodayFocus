import XCTest

final class HomeDashboardGoalPickerTests: XCTestCase {
    func testHomeDashboardSourceContainsGoalPickerAndInteractiveFlag() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/Home/HomeDashboardView.swift",
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("isShowingGoalPickerPopover"))
        XCTAssertTrue(source.contains("currentSelectedGoal"))
        XCTAssertTrue(source.contains("goalPickerPopoverView"))
        XCTAssertTrue(source.contains("updateSelectedGoal"))
        XCTAssertTrue(source.contains("onFlagTapped"))
        XCTAssertTrue(source.contains("isGoalSelected"))
        XCTAssertTrue(source.contains("home_selected_plan_goal_id"))
    }

    func testTwoToneDonutViewCenterFlagIsInteractiveButton() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/Home/HomeDashboardView.swift",
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("var isGoalSelected: Bool = false"))
        XCTAssertTrue(source.contains("var onFlagTapped: (() -> Void)? = nil"))
        XCTAssertTrue(source.contains("onFlagTapped?()"))
        XCTAssertTrue(source.contains("isHovering"))
    }

    func testGoalPickerPopoverHasAllOverviewOptionAndPlanNavigation() throws {
        let source = try String(
            contentsOfFile: "\(TestSourceRoot.path)/Apps/FocusSessionApp/UI/Home/HomeDashboardView.swift",
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("全部规划 (总览)"))
        XCTAssertTrue(source.contains("前往规划页面管理目标"))
        XCTAssertTrue(source.contains("goalStatusBadge(for: goal.status)"))
        XCTAssertTrue(source.contains("goalSubtaskSummaryText(for: goal)"))
    }
}
