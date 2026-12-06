import XCTest

final class GoalProgressWidgetSourceTests: XCTestCase {
    func testProjectNoLongerDeclaresWidgetAndIntentsTargets() throws {
        let projectSource = try String(
            contentsOfFile: "\(TestSourceRoot.path)/project.yml",
            encoding: .utf8
        )

        XCTAssertFalse(projectSource.contains("FocusSessionWidget:"))
        XCTAssertFalse(projectSource.contains("FocusSessionIntents:"))
    }

    func testWidgetAndIntentSourceFilesAreRemoved() {
        let fileManager = FileManager.default

        XCTAssertFalse(
            fileManager.fileExists(atPath: "\(TestSourceRoot.path)/Extensions/FocusSessionWidget/FocusSessionWidgetBundle.swift")
        )
        XCTAssertFalse(
            fileManager.fileExists(atPath: "\(TestSourceRoot.path)/Extensions/FocusSessionIntents/FocusSessionIntents.swift")
        )
        XCTAssertFalse(
            fileManager.fileExists(atPath: "\(TestSourceRoot.path)/Apps/FocusSessionApp/Widgets/GoalProgressWidgetSyncer.swift")
        )
        XCTAssertFalse(
            fileManager.fileExists(atPath: "\(TestSourceRoot.path)/Packages/FocusSessionCore/Sources/FocusSessionCore/Widgets/GoalProgressWidgetStore.swift")
        )
    }
}
