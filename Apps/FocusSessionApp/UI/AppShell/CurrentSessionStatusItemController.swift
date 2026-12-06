import AppKit
import Combine
import SwiftData

@MainActor
final class QuickTaskMenuInputView: NSView, NSTextFieldDelegate {
    private let containerBox = NSView()
    let textField = NSTextField()
    private let iconView = NSImageView()
    private let returnButton = NSButton()

    var onCommit: ((String) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: 250, height: 38))
        setupView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        super.updateLayer()
        containerBox.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.4).cgColor
        containerBox.layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.85).cgColor
    }

    private func setupView() {
        wantsLayer = true

        containerBox.wantsLayer = true
        containerBox.layer?.cornerRadius = 8
        containerBox.layer?.borderWidth = 1
        containerBox.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.4).cgColor
        containerBox.layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.85).cgColor
        containerBox.frame = NSRect(x: 10, y: 3, width: 230, height: 32)
        addSubview(containerBox)

        if let image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil) {
            let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .bold)
            iconView.image = image.withSymbolConfiguration(config)
            iconView.contentTintColor = NSColor(calibratedRed: 0.82, green: 0.53, blue: 0.25, alpha: 0.95)
        }
        iconView.frame = NSRect(x: 8, y: 8, width: 16, height: 16)
        containerBox.addSubview(iconView)

        textField.frame = NSRect(x: 28, y: 5, width: 168, height: 22)
        textField.placeholderString = AppText.tr("Add Today task, press Enter")
        textField.isBordered = false
        textField.focusRingType = .none
        textField.drawsBackground = false
        textField.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        textField.textColor = NSColor.labelColor
        textField.delegate = self
        textField.target = self
        textField.action = #selector(handleCommit)
        containerBox.addSubview(textField)

        returnButton.bezelStyle = .inline
        returnButton.isBordered = false
        returnButton.title = "⏎"
        returnButton.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        returnButton.contentTintColor = NSColor.secondaryLabelColor
        returnButton.frame = NSRect(x: 200, y: 5, width: 22, height: 22)
        returnButton.target = self
        returnButton.action = #selector(handleCommit)
        containerBox.addSubview(returnButton)
    }

    func focus() {
        window?.makeFirstResponder(textField)
    }

    func clear() {
        textField.stringValue = ""
    }

    @objc private func handleCommit() {
        let text = textField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let callback = onCommit
        textField.stringValue = ""
        enclosingMenuItem?.menu?.cancelTracking()
        callback?(text)
    }

    func control(
        _ control: NSControl,
        textView: NSTextView,
        doCommandBy commandSelector: Selector
    ) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            handleCommit()
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            enclosingMenuItem?.menu?.cancelTracking()
            return true
        }
        return false
    }

    override func mouseDown(with event: NSEvent) {
        focus()
    }
}

@MainActor
final class CurrentSessionStatusItemController: NSObject, NSMenuDelegate {
    static let activeTaskTitleColor = NSColor(
        calibratedRed: 0.82,
        green: 0.67,
        blue: 0.21,
        alpha: 1
    )
    static let defaultTitleColor = NSColor.labelColor
    static let incompleteTasksDotColor = NSColor(
        calibratedRed: 0.96,
        green: 0.23,
        blue: 0.20,
        alpha: 1
    )

    static let incompleteTasksDotImage: NSImage = {
        let size = NSSize(width: 6, height: 6)
        let image = NSImage(size: size, flipped: false) { rect in
            incompleteTasksDotColor.setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
        image.isTemplate = false
        return image
    }()

    private let currentSessionViewModel: CurrentSessionViewModel
    private let tasksViewModel: TasksViewModel?
    private let statusItem: NSStatusItem
    private var cancellables = Set<AnyCancellable>()
    private var statusTicker: AnyCancellable?
    private var isMenuOpen = false

    private lazy var quickTaskInputView: QuickTaskMenuInputView = {
        let view = QuickTaskMenuInputView()
        view.onCommit = { [weak self] taskTitle in
            self?.createTodayTask(title: taskTitle)
        }
        return view
    }()

    init(
        currentSessionViewModel: CurrentSessionViewModel,
        tasksViewModel: TasksViewModel? = nil
    ) {
        self.currentSessionViewModel = currentSessionViewModel
        self.tasksViewModel = tasksViewModel
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        configureStatusItem()
        observeSession()
        observeTicker()
        refresh()
    }

    static func attributedTitle(
        for title: String,
        highlightsActiveTask: Bool
    ) -> NSAttributedString {
        let attributes: [NSAttributedString.Key: Any] = [
            .foregroundColor: highlightsActiveTask ? activeTaskTitleColor : defaultTitleColor,
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold)
        ]
        return NSAttributedString(string: title, attributes: attributes)
    }

    private var highlightsActiveTask: Bool {
        switch currentSessionViewModel.sessionState.phase {
        case .focusing, .focusPaused, .breakRunning, .breakPaused:
            true
        case .idle, .reflecting, .completed, .abandoned:
            false
        }
    }

    var hasIncompleteTodayTasks: Bool {
        if let tasksViewModel {
            return tasksViewModel.hasIncompleteTodayTasks
        }
        return currentSessionViewModel.hasIncompleteTodayTasks
    }

    private func configureStatusItem() {
        statusItem.isVisible = true
        statusItem.behavior = .removalAllowed
        statusItem.button?.image = nil
        statusItem.button?.appearsDisabled = false
    }

    private func observeSession() {
        currentSessionViewModel.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                DispatchQueue.main.async {
                    self.refresh()
                }
            }
            .store(in: &cancellables)

        tasksViewModel?.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                DispatchQueue.main.async {
                    self.refresh()
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .focusTasksDidChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.currentSessionViewModel.reloadData()
                self.tasksViewModel?.load()
                self.refresh()
            }
            .store(in: &cancellables)
    }

    private func observeTicker() {
        statusTicker = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] currentDate in
                guard let self, self.highlightsActiveTask else {
                    return
                }
                self.currentSessionViewModel.handleTimelineTick(at: currentDate)
                self.updateTitle(at: currentDate)
            }
    }

    private func refresh(at currentDate: Date = Date()) {
        updateTitle(at: currentDate)
        rebuildMenu(at: currentDate)
    }

    private func updateTitle(at currentDate: Date) {
        let title = currentSessionViewModel.statusItemTitle(at: currentDate)
        statusItem.button?.title = title
        statusItem.button?.attributedTitle = Self.attributedTitle(
            for: title,
            highlightsActiveTask: highlightsActiveTask
        )
        if hasIncompleteTodayTasks {
            statusItem.button?.image = Self.incompleteTasksDotImage
            statusItem.button?.imagePosition = .imageTrailing
            statusItem.button?.imageHugsTitle = true
        } else {
            statusItem.button?.image = nil
            statusItem.button?.imagePosition = .noImage
        }
    }

    private func rebuildMenu(at currentDate: Date) {
        guard !isMenuOpen else { return }

        let menu = NSMenu()
        menu.delegate = self

        let titleItem = NSMenuItem(
            title: currentSessionViewModel.statusItemTitle(at: currentDate),
            action: nil,
            keyEquivalent: ""
        )
        titleItem.isEnabled = false
        titleItem.attributedTitle = Self.attributedTitle(
            for: currentSessionViewModel.statusItemTitle(at: currentDate),
            highlightsActiveTask: highlightsActiveTask
        )
        menu.addItem(titleItem)

        if currentSessionViewModel.sessionState.phase != .idle {
            let detailItem = NSMenuItem(
                title: "\(currentSessionViewModel.phaseText) • \(currentSessionViewModel.remainingTimeText(at: currentDate))",
                action: nil,
                keyEquivalent: ""
            )
            detailItem.isEnabled = false
            menu.addItem(detailItem)
        }

        menu.addItem(.separator())

        let taskInputItem = NSMenuItem()
        taskInputItem.view = quickTaskInputView
        menu.addItem(taskInputItem)

        menu.addItem(.separator())

        if currentSessionViewModel.canPauseSession {
            menu.addItem(actionItem(AppText.tr("Pause Session"), action: #selector(pauseSession)))
        }

        if currentSessionViewModel.canResumeSession {
            menu.addItem(actionItem(AppText.tr("Resume Session"), action: #selector(resumeSession)))
        }

        if currentSessionViewModel.canFinishSession {
            menu.addItem(actionItem(AppText.tr("Finish Session"), action: #selector(finishSession)))
        }

        menu.addItem(actionItem(AppText.tr("Open TodayFocus"), action: #selector(openFocus)))
        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        isMenuOpen = true
        quickTaskInputView.clear()
        DispatchQueue.main.async { [weak self] in
            self?.quickTaskInputView.focus()
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        isMenuOpen = false
        refresh()
    }

    private func createTodayTask(title: String) {
        if let tasksViewModel {
            _ = tasksViewModel.quickCreateTask(title: title)
        } else {
            let container = FocusSessionModelContainer.shared
            let repository = TasksRepository(modelContext: ModelContext(container))
            let task = FocusTask(
                title: title,
                estimatedMinutes: 25,
                priority: .none,
                displayOrder: 0
            )
            try? repository.save(task)
            currentSessionViewModel.reloadData()
        }
    }

    private func actionItem(_ title: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc
    private func pauseSession() {
        currentSessionViewModel.pauseSession()
        refresh()
    }

    @objc
    private func resumeSession() {
        currentSessionViewModel.resumeSession()
        refresh()
    }

    @objc
    private func finishSession() {
        currentSessionViewModel.finishSession()
        refresh()
    }

    @objc
    private func openFocus() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first(where: \.canBecomeMain)?.makeKeyAndOrderFront(nil)
    }
}
