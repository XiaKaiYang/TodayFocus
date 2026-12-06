import Foundation
import AppKit
import CoreGraphics

// Read-only window/process state inspector used by the TodayFocus WeChat-fix QA tooling.
// It never captures screen content and never activates anything: it only queries public
// window metadata (owner, bounds, layer, on-screen flag) and the frontmost application.
//
// Usage:
//   window_state [--all] [--json]
//
// --all   include off-screen / minimized windows (CGWindowList optionAll)
// --json  machine readable output

let arguments = CommandLine.arguments
let includeAll = arguments.contains("--all")
let jsonOutput = arguments.contains("--json")
let wantedOwners: Set<String> = ["TodayFocus", "FocusSession", "微信", "WeChat"]

func windowList(_ option: CGWindowListOption) -> [[String: Any]] {
    (CGWindowListCopyWindowInfo(option, kCGNullWindowID) as? [[String: Any]]) ?? []
}

func yesNo(_ value: Bool) -> String {
    return value ? "yes" : "no"
}

func windowBounds(_ window: [String: Any]) -> (x: Double, y: Double, width: Double, height: Double)? {
    guard let raw = window[kCGWindowBounds as String] as? [String: Any] else { return nil }
    func number(_ key: String) -> Double? {
        if let value = raw[key] as? NSNumber { return value.doubleValue }
        if let value = raw[key] as? Double { return value }
        return nil
    }
    guard let x = number("X"), let y = number("Y"),
          let width = number("Width"), let height = number("Height") else { return nil }
    return (x, y, width, height)
}

func windowRows(_ windows: [[String: Any]]) -> [[String: Any]] {
    var rows: [[String: Any]] = []
    for window in windows {
        guard let owner = window[kCGWindowOwnerName as String] as? String,
              wantedOwners.contains(owner) else { continue }
        var row: [String: Any] = [:]
        row["owner"] = owner
        row["pid"] = (window[kCGWindowOwnerPID as String] as? NSNumber)?.intValue ?? -1
        row["layer"] = (window[kCGWindowLayer as String] as? NSNumber)?.intValue ?? -1
        row["onscreen"] = (window[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? false
        row["alpha"] = (window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 0
        row["name"] = window[kCGWindowName as String] as? String ?? ""
        if let bounds = windowBounds(window) {
            row["x"] = bounds.x
            row["y"] = bounds.y
            row["width"] = bounds.width
            row["height"] = bounds.height
        }
        rows.append(row)
    }
    return rows
}

func mainWindow(owner: String, in windows: [[String: Any]]) -> [String: Any]? {
    var best: [String: Any]?
    var bestPriority = 0.0
    for window in windows {
        guard let windowOwner = window[kCGWindowOwnerName as String] as? String,
              windowOwner == owner,
              let bounds = windowBounds(window),
              bounds.width > 350, bounds.height > 250 else { continue }
        let layer = (window[kCGWindowLayer as String] as? NSNumber)?.intValue ?? -1
        let onscreen = (window[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? false
        let area = bounds.width * bounds.height
        // Prefer a normal (layer 0) application window over helper/overlay windows;
        // within the same kind, the largest window is the main window.
        var priority = area
        if layer != 0 {
            priority = area / 1000.0
        }
        if best == nil || priority > bestPriority {
            var row: [String: Any] = [
                "width": bounds.width,
                "height": bounds.height,
                "x": bounds.x,
                "y": bounds.y,
                "onscreen": onscreen,
                "layer": layer
            ]
            row["pid"] = (window[kCGWindowOwnerPID as String] as? NSNumber)?.intValue ?? -1
            best = row
            bestPriority = priority
        }
    }
    return best
}

let frontmost = NSWorkspace.shared.frontmostApplication
let onScreenWindows = windowList([.optionOnScreenOnly, .excludeDesktopElements])
let allWindows = windowList([.optionAll])

let onScreenRows = windowRows(onScreenWindows)
let allRows = windowRows(allWindows)

let wechatAll = mainWindow(owner: "微信", in: allWindows)
let wechatOnScreen = mainWindow(owner: "微信", in: onScreenWindows)
let todayFocusAll = mainWindow(owner: "TodayFocus", in: allWindows)
let todayFocusOnScreen = mainWindow(owner: "TodayFocus", in: onScreenWindows)

var runningApps: [[String: Any]] = []
for bundleID in ["com.example.FocusSession", "com.tencent.xinWeChat"] {
    for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) {
        var row: [String: Any] = [:]
        row["bundle"] = bundleID
        row["pid"] = Int(app.processIdentifier)
        row["name"] = app.localizedName ?? ""
        row["active"] = app.isActive
        row["hidden"] = app.isHidden
        row["terminated"] = app.isTerminated
        if let url = app.executableURL { row["executable"] = url.path }
        if let started = app.launchDate {
            row["launchDate"] = ISO8601DateFormatter().string(from: started)
        }
        runningApps.append(row)
    }
}

if jsonOutput {
    let payload: [String: Any] = [
        "timestamp": ISO8601DateFormatter().string(from: Date()),
        "frontmost": [
            "name": frontmost?.localizedName ?? "",
            "bundle": frontmost?.bundleIdentifier ?? "",
            "pid": frontmost?.processIdentifier ?? -1
        ],
        "windows": includeAll ? allRows : onScreenRows,
        "onscreenWindowCount": onScreenRows.count,
        "allWindowCount": allRows.count,
        "wechatMainWindow": wechatAll ?? [:],
        "wechatMainWindowOnscreen": wechatOnScreen != nil,
        "todayFocusMainWindow": todayFocusAll ?? [:],
        "todayFocusMainWindowOnscreen": todayFocusOnScreen != nil,
        "runningApps": runningApps
    ]
    let data = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys, .prettyPrinted])
    print(String(data: data, encoding: .utf8) ?? "{}")
} else {
    print("== frontmost ==")
    print("frontmost_name=" + (frontmost?.localizedName ?? "?"))
    print("frontmost_bundle=" + (frontmost?.bundleIdentifier ?? "?"))
    print("frontmost_pid=" + String(frontmost?.processIdentifier ?? -1))
    print("== running apps ==")
    for app in runningApps {
        print("bundle=" + (app["bundle"] as? String ?? "?")
              + " pid=" + String(app["pid"] as? Int ?? -1)
              + " name=" + (app["name"] as? String ?? "?")
              + " active=" + yesNo(app["active"] as? Bool ?? false)
              + " hidden=" + yesNo(app["hidden"] as? Bool ?? false)
              + " executable=" + (app["executable"] as? String ?? "?"))
    }
    print("== windows (" + (includeAll ? "all" : "onscreen-only") + ") ==")
    let rows = includeAll ? allRows : onScreenRows
    for row in rows {
        print("owner=" + (row["owner"] as? String ?? "?")
              + " pid=" + String(row["pid"] as? Int ?? -1)
              + " layer=" + String(row["layer"] as? Int ?? -1)
              + " onscreen=" + yesNo(row["onscreen"] as? Bool ?? false)
              + " alpha=" + String(row["alpha"] as? Double ?? 0)
              + " bounds=" + String(row["width"] as? Double ?? 0) + "x" + String(row["height"] as? Double ?? 0)
              + "@(" + String(row["x"] as? Double ?? 0) + "," + String(row["y"] as? Double ?? 0) + ")"
              + " name=" + (row["name"] as? String ?? ""))
    }
    print("== summary ==")
    print("wechat_main_window_present=" + yesNo(wechatAll != nil))
    print("wechat_main_window_onscreen=" + yesNo(wechatOnScreen != nil))
    if let wechat = wechatAll {
        print("wechat_main_window_bounds=" + String(wechat["width"] as? Double ?? 0) + "x" + String(wechat["height"] as? Double ?? 0))
        print("wechat_main_window_pid=" + String(wechat["pid"] as? Int ?? -1))
        print("wechat_main_window_layer=" + String(wechat["layer"] as? Int ?? -1))
    }
    print("todayfocus_main_window_present=" + yesNo(todayFocusAll != nil))
    print("todayfocus_main_window_onscreen=" + yesNo(todayFocusOnScreen != nil))
    if let todayFocus = todayFocusAll {
        print("todayfocus_main_window_bounds=" + String(todayFocus["width"] as? Double ?? 0) + "x" + String(todayFocus["height"] as? Double ?? 0))
    }
    print("onscreen_windows_for_targets=" + String(onScreenRows.count))
}
