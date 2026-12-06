import AppKit

@MainActor
final class HomeKeyboardInput {
    var isEnabled: () -> Bool = { true }
    var onKeyChange: ((HomeGameKey, Bool) -> Void)?

    private var monitor: Any?
    private var pressedKeys: Set<HomeGameKey> = []

    private static let keyMap: [UInt16: HomeGameKey] = [
        13: .up,      // W
        1: .down,     // S
        0: .left,     // A
        2: .right,    // D
        126: .up,     // Arrow Up
        125: .down,   // Arrow Down
        123: .left,   // Arrow Left
        124: .right,  // Arrow Right
        14: .interact // E
    ]

    func start() {
        guard monitor == nil else {
            return
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { event in
            var consumed = false
            MainActor.assumeIsolated {
                consumed = self.handle(event)
            }
            return consumed ? nil : event
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        pressedKeys.removeAll()
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard isEnabled(), NSApp.isActive else {
            return false
        }
        guard event.modifierFlags.intersection([.command, .control, .option]).isEmpty else {
            return false
        }
        guard !isEditingText() else {
            return false
        }
        guard let key = Self.keyMap[event.keyCode] else {
            return false
        }

        switch event.type {
        case .keyDown:
            if pressedKeys.contains(key) {
                return true
            }
            pressedKeys.insert(key)
            onKeyChange?(key, true)
        case .keyUp:
            pressedKeys.remove(key)
            onKeyChange?(key, false)
        default:
            return false
        }
        return true
    }

    private func isEditingText() -> Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else {
            return false
        }
        return responder is NSTextView
    }
}
