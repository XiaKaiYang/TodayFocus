import AppKit
import SwiftData
import XCTest
@testable import FocusSession

@MainActor
final class AppMenuTitleControllerTests: XCTestCase {
    func testSynchronizeWritesVisibleAppMenuTitleIntoFirstMenuItem() {
        let menu = NSMenu(title: "Main")
        menu.addItem(withTitle: "TodayFocus", action: nil, keyEquivalent: "")
        menu.addItem(withTitle: "File", action: nil, keyEquivalent: "")

        AppMenuTitleController.synchronize(
            title: "Practice listening",
            highlightsActiveTask: false,
            in: menu
        )

        XCTAssertEqual(menu.items.first?.title, "Practice listening")
        XCTAssertEqual(menu.items.dropFirst().first?.title, "File")
    }

    func testSynchronizeHighlightsActiveTaskTitleInGold() {
        let menu = NSMenu(title: "Main")
        menu.addItem(withTitle: "TodayFocus", action: nil, keyEquivalent: "")

        AppMenuTitleController.synchronize(
            title: "Practice listening",
            highlightsActiveTask: true,
            in: menu
        )

        let attributes = menu.items.first?.attributedTitle?.attributes(
            at: 0,
            effectiveRange: nil as NSRangePointer?
        )

        XCTAssertEqual(menu.items.first?.title, "Practice listening")
        XCTAssertEqual(menu.items.first?.attributedTitle?.string, "Practice listening")
        XCTAssertEqual(
            attributes?[.foregroundColor] as? NSColor,
            AppMenuTitleController.activeTaskTitleColor
        )
    }

    func testSynchronizeClearsGoldHighlightWhenSessionEnds() {
        let menu = NSMenu(title: "Main")
        menu.addItem(withTitle: "TodayFocus", action: nil, keyEquivalent: "")

        AppMenuTitleController.synchronize(
            title: "Practice listening",
            highlightsActiveTask: true,
            in: menu
        )
        AppMenuTitleController.synchronize(
            title: "TodayFocus",
            highlightsActiveTask: false,
            in: menu
        )

        XCTAssertEqual(menu.items.first?.title, "TodayFocus")
        XCTAssertNil(menu.items.first?.attributedTitle)
    }

    func testAppShellInstallsMainMenuTitleSynchronizer() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let fileURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/AppShell/AppShellView.swift")
        let contents = try String(contentsOf: fileURL, encoding: .utf8)

        XCTAssertTrue(
            contents.contains("AppMenuTitleSynchronizer"),
            "The observed shell should install a main-menu title synchronizer so the visible macOS app menu title can switch from TodayFocus to the active task."
        )
        XCTAssertTrue(
            contents.contains("currentSessionViewModel.menuBarTitle"),
            "The synchronizer should be driven by the same observed CurrentSessionViewModel that powers the Session screen."
        )
        XCTAssertTrue(
            contents.contains("currentSessionViewModel.sessionState.phase"),
            "The shell should tell the title synchronizer when an active task is running so the macOS menu title can switch to its highlighted color."
        )
    }

    func testAppUsesCustomStatusItemControllerForRightMenuBarTitle() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let fileURL = root.appendingPathComponent("Apps/FocusSessionApp/FocusSessionApp.swift")
        let contents = try String(contentsOf: fileURL, encoding: .utf8)

        XCTAssertTrue(
            contents.contains("CurrentSessionStatusItemController"),
            "The app should own a custom status-item controller so the right-side macOS menu bar task title can use the requested gold highlight."
        )
        XCTAssertFalse(
            contents.contains("MenuBarExtra"),
            "MenuBarExtra keeps the menu bar title under system styling, so it should be replaced when the task title needs a custom gold color."
        )
    }

    func testStatusItemAttributedTitleHighlightsActiveTaskInGold() {
        let attributedTitle = CurrentSessionStatusItemController.attributedTitle(
            for: "Review English",
            highlightsActiveTask: true
        )

        let attributes = attributedTitle.attributes(
            at: 0,
            effectiveRange: nil as NSRangePointer?
        )

        XCTAssertEqual(attributedTitle.string, "Review English")
        XCTAssertEqual(
            attributes[.foregroundColor] as? NSColor,
            CurrentSessionStatusItemController.activeTaskTitleColor
        )
    }

    func testStatusItemAttributedTitleUsesDefaultLabelColorWhenIdle() {
        let attributedTitle = CurrentSessionStatusItemController.attributedTitle(
            for: "TodayFocus",
            highlightsActiveTask: false
        )

        let attributes = attributedTitle.attributes(
            at: 0,
            effectiveRange: nil as NSRangePointer?
        )

        XCTAssertEqual(
            attributes[.foregroundColor] as? NSColor,
            CurrentSessionStatusItemController.defaultTitleColor
        )
    }

    func testStatusItemControllerUsesLiveCountdownTitleAndSecondTicker() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let fileURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/AppShell/CurrentSessionStatusItemController.swift")
        let contents = try String(contentsOf: fileURL, encoding: .utf8)

        XCTAssertTrue(
            contents.contains("statusItemTitle(at:"),
            "The status item controller should use the session-specific countdown title instead of the static app-menu title."
        )
        XCTAssertTrue(
            contents.contains("Timer.publish(every: 1"),
            "The status item controller should refresh once per second so the remaining time actually moves in the macOS menu bar."
        )
    }

    func testStatusItemTickerAlsoDrivesCountdownCompletion() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let fileURL = root.appendingPathComponent("Apps/FocusSessionApp/UI/AppShell/CurrentSessionStatusItemController.swift")
        let contents = try String(contentsOf: fileURL, encoding: .utf8)

        XCTAssertTrue(
            contents.contains("handleTimelineTick(at: currentDate)"),
            "The always-on status-item ticker should also drive countdown completion so a session still auto-finishes when the Session screen is not the active page."
        )
    }

    func testStatusItemMenuContainsQuickTaskInputItem() throws {
        let container = try FocusSessionModelContainer.makeInMemory()
        let repository = TasksRepository(modelContext: ModelContext(container))
        let tasksViewModel = TasksViewModel(repository: repository)
        let currentSessionViewModel = CurrentSessionViewModel(snapshotStore: nil)
        let controller = CurrentSessionStatusItemController(
            currentSessionViewModel: currentSessionViewModel,
            tasksViewModel: tasksViewModel
        )

        let statusItemField = Mirror(reflecting: controller).children.first(where: { $0.label == "statusItem" })?.value as? NSStatusItem
        guard let menu = statusItemField?.menu else {
            XCTFail("Status item should have a menu attached")
            return
        }

        let inputItem = menu.items.first(where: { $0.view is QuickTaskMenuInputView })
        XCTAssertNotNil(inputItem, "Status item menu should have a QuickTaskMenuInputView item")

        guard let inputView = inputItem?.view as? QuickTaskMenuInputView else {
            XCTFail("Input item view should be QuickTaskMenuInputView")
            return
        }

        inputView.textField.stringValue = "刷高数题"
        _ = inputView.control(inputView.textField, textView: NSTextView(), doCommandBy: #selector(NSResponder.insertNewline(_:)))

        XCTAssertEqual(tasksViewModel.tasks.map(\.title), ["刷高数题"])
        XCTAssertEqual(inputView.textField.stringValue, "")
    }

    func testAppMenuTitleControllerSynchronizeInsertsQuickTaskInput() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        let appSubmenu = NSMenu(title: "TodayFocus")
        appSubmenu.addItem(withTitle: "About TodayFocus", action: nil, keyEquivalent: "")
        appItem.submenu = appSubmenu
        menu.addItem(appItem)

        var committedTask: String?
        AppMenuTitleController.synchronize(
            title: "TodayFocus",
            highlightsActiveTask: false,
            in: menu,
            onCommitTask: { task in
                committedTask = task
            }
        )

        let inputItem = appSubmenu.items.first(where: { $0.view is QuickTaskMenuInputView })
        XCTAssertNotNil(inputItem)
        guard let inputView = inputItem?.view as? QuickTaskMenuInputView else {
            XCTFail("Input item should host QuickTaskMenuInputView")
            return
        }

        inputView.textField.stringValue = "整理周报"
        _ = inputView.control(inputView.textField, textView: NSTextView(), doCommandBy: #selector(NSResponder.insertNewline(_:)))
        XCTAssertEqual(committedTask, "整理周报")
    }

    func testStatusItemShowsTAndRedDotOnlyWhenTodayTasksAreIncomplete() throws {
        let container = try FocusSessionModelContainer.makeInMemory()
        let repository = TasksRepository(modelContext: ModelContext(container))
        let tasksViewModel = TasksViewModel(repository: repository)
        let currentSessionViewModel = CurrentSessionViewModel(
            snapshotStore: nil,
            tasksRepository: repository
        )
        let controller = CurrentSessionStatusItemController(
            currentSessionViewModel: currentSessionViewModel,
            tasksViewModel: tasksViewModel
        )

        let statusItemField = Mirror(reflecting: controller).children.first(where: { $0.label == "statusItem" })?.value as? NSStatusItem
        guard let button = statusItemField?.button else {
            XCTFail("Status item should have a button")
            return
        }

        XCTAssertEqual(button.title, "T")
        XCTAssertFalse(controller.hasIncompleteTodayTasks)
        XCTAssertNil(button.image)

        guard let createdTask = tasksViewModel.quickCreateTask(title: "刷资料分析") else {
            XCTFail("Expected quickCreateTask to create a Today task")
            return
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        XCTAssertTrue(controller.hasIncompleteTodayTasks)
        XCTAssertNotNil(button.image)
        XCTAssertEqual(button.image?.isTemplate, false)

        tasksViewModel.markTaskCompleted(createdTask)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        XCTAssertFalse(controller.hasIncompleteTodayTasks)
        XCTAssertNil(button.image)
    }
}
