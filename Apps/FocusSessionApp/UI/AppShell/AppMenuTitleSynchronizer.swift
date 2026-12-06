import AppKit
import SwiftUI

enum AppMenuTitleController {
    static let activeTaskTitleColor = NSColor(
        calibratedRed: 0.82,
        green: 0.67,
        blue: 0.21,
        alpha: 1
    )

    @MainActor
    static func synchronize(
        title: String,
        highlightsActiveTask: Bool,
        in menu: NSMenu?,
        onCommitTask: ((String) -> Void)? = nil
    ) {
        guard let firstItem = menu?.items.first else {
            return
        }

        if firstItem.title != title {
            firstItem.title = title
        }

        if highlightsActiveTask {
            let attributes: [NSAttributedString.Key: Any] = [
                .foregroundColor: activeTaskTitleColor
            ]
            let attributedTitle = NSAttributedString(
                string: title,
                attributes: attributes
            )
            if firstItem.attributedTitle != attributedTitle {
                firstItem.attributedTitle = attributedTitle
            }
        } else if firstItem.attributedTitle != nil {
            firstItem.attributedTitle = nil
        }

        if let submenu = firstItem.submenu, let onCommitTask {
            let identifier = NSUserInterfaceItemIdentifier("TodayFocusAppMenuQuickTaskInput")
            if let existingItem = submenu.items.first(where: { $0.identifier == identifier }),
               let existingView = existingItem.view as? QuickTaskMenuInputView {
                existingView.onCommit = onCommitTask
            } else if !submenu.items.contains(where: { $0.identifier == identifier }) {
                let inputItem = NSMenuItem()
                inputItem.identifier = identifier
                let inputView = QuickTaskMenuInputView()
                inputView.onCommit = onCommitTask
                inputItem.view = inputView

                let insertIndex = min(1, submenu.items.count)
                submenu.insertItem(inputItem, at: insertIndex)
                submenu.insertItem(NSMenuItem.separator(), at: insertIndex + 1)
            }
        }
    }

    @MainActor
    static func synchronize(
        title: String,
        highlightsActiveTask: Bool,
        onCommitTask: ((String) -> Void)? = nil
    ) {
        synchronize(
            title: title,
            highlightsActiveTask: highlightsActiveTask,
            in: NSApp.mainMenu,
            onCommitTask: onCommitTask
        )
    }
}

struct AppMenuTitleSynchronizer: NSViewRepresentable {
    let title: String
    let highlightsActiveTask: Bool
    var onCommitTask: ((String) -> Void)? = nil

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async {
            AppMenuTitleController.synchronize(
                title: title,
                highlightsActiveTask: highlightsActiveTask,
                onCommitTask: onCommitTask
            )
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            AppMenuTitleController.synchronize(
                title: title,
                highlightsActiveTask: highlightsActiveTask,
                onCommitTask: onCommitTask
            )
        }
    }
}
