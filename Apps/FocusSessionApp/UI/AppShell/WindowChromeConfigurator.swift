import AppKit
import SwiftUI

struct WindowChromeSettings {
    let titleVisibility: NSWindow.TitleVisibility
    let titlebarAppearsTransparent: Bool
    let isMovableByWindowBackground: Bool
    let backgroundColor: NSColor
    let isOpaque: Bool

    // Opaque fallback prevents other apps from showing through during animated view transitions.
    private static let canvasFallbackBackgroundColor = NSColor(
        red: 0.92,
        green: 0.89,
        blue: 0.84,
        alpha: 1.0
    )

    static let `default` = WindowChromeSettings(
        titleVisibility: .hidden,
        titlebarAppearsTransparent: true,
        isMovableByWindowBackground: false,
        backgroundColor: canvasFallbackBackgroundColor,
        isOpaque: true
    )
}

struct WindowChromeConfigurator: NSViewRepresentable {
    var isDimmed: Bool = false

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async {
            configure(view)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            configure(nsView)
        }
    }

    @MainActor
    private func configure(_ nsView: NSView) {
        guard let window = nsView.window else {
            return
        }

        let settings = WindowChromeSettings.default
        window.titleVisibility = settings.titleVisibility
        window.titlebarAppearsTransparent = settings.titlebarAppearsTransparent
        window.isMovableByWindowBackground = settings.isMovableByWindowBackground
        window.backgroundColor = isDimmed
            ? NSColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)
            : settings.backgroundColor
        window.isOpaque = settings.isOpaque
        if window.delegate == nil {
            window.delegate = MainWindowCloseInterceptor.shared
        }
        if #unavailable(macOS 15.0) {
            window.toolbar?.showsBaselineSeparator = false
        }
    }
}

@MainActor
final class MainWindowCloseInterceptor: NSObject, NSWindowDelegate {
    static let shared = MainWindowCloseInterceptor()

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }
}

// MARK: - Window Fullscreen Helper

@MainActor
enum WindowFullscreenHelper {
    static func targetWindow() -> NSWindow? {
        if let keyWindow = NSApp.keyWindow, keyWindow.canBecomeMain {
            return keyWindow
        }
        if let mainWindow = NSApp.mainWindow {
            return mainWindow
        }
        return NSApplication.shared.windows.first(where: { $0.canBecomeMain && !($0 is NSPanel) })
    }

    static var isFullScreen: Bool {
        targetWindow()?.styleMask.contains(.fullScreen) ?? false
    }

    static func toggleFullScreen() {
        guard let window = targetWindow() else { return }
        window.toggleFullScreen(nil)
    }

    static func exitFullScreen() {
        guard let window = targetWindow(), window.styleMask.contains(.fullScreen) else { return }
        window.toggleFullScreen(nil)
    }

    static func enterFullScreen() {
        guard let window = targetWindow(), !window.styleMask.contains(.fullScreen) else { return }
        window.toggleFullScreen(nil)
    }
}

