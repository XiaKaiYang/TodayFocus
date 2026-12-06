import Foundation
#if os(macOS)
import AppKit
import ApplicationServices

/// 窗口文本感知抽取上下文
public struct WindowTextContext: Sendable {
    public let appName: String
    public let bundleId: String
    public let pid: pid_t
    public let windowTitle: String
    public let browserUrl: String?
    public let visibleTexts: [String]
    public let fullText: String
    public let isAXRich: Bool
}

/// 基于 macOS Accessibility (AXUIElement) 技术的跨应用纯原生无感文本抽取器
public final class AXWindowTextExtractor: Sendable {

    /// 检查当前进程是否具备辅助功能权限
    public static func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    /// 引导用户打开辅助功能系统设置授权
    public static func requestAccessibilityPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        #if os(macOS)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }

    /// 提取当前最前台窗口的完整文本上下文
    public static func extractFrontmostWindowContext(maxCharacters: Int = 4000, maxDepth: Int = 10) -> WindowTextContext? {
        guard isAccessibilityTrusted() else {
            return nil
        }

        guard let frontApp = NSWorkspace.shared.frontmostApplication else {
            return nil
        }

        let appName = frontApp.localizedName ?? "未知应用"
        let bundleId = frontApp.bundleIdentifier ?? ""
        let pid = frontApp.processIdentifier

        // 排除 TodayFocus 自身
        if bundleId == Bundle.main.bundleIdentifier {
            return nil
        }

        let appElement = AXUIElementCreateApplication(pid)

        // 尝试获取焦点窗口或主窗口
        var windowRef: CFTypeRef?
        var status = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &windowRef)
        if status != .success || windowRef == nil {
            status = AXUIElementCopyAttributeValue(appElement, kAXMainWindowAttribute as CFString, &windowRef)
        }

        guard status == .success, let windowElement = windowRef else {
            return WindowTextContext(
                appName: appName,
                bundleId: bundleId,
                pid: pid,
                windowTitle: "",
                browserUrl: extractBrowserUrl(appName: appName),
                visibleTexts: [],
                fullText: "",
                isAXRich: false
            )
        }

        let window = windowElement as! AXUIElement

        // 提取窗口标题
        var titleRef: CFTypeRef?
        var windowTitle = ""
        if AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &titleRef) == .success,
           let title = titleRef as? String {
            windowTitle = title
        }

        // 针对主流浏览器提取活动标签页 URL
        let browserUrl = extractBrowserUrl(appName: appName)

        // 递归遍历子节点收集可见纯文本
        var collectedTexts: [String] = []
        var totalLength = 0

        traverseElement(
            element: window,
            depth: 0,
            maxDepth: maxDepth,
            collected: &collectedTexts,
            totalLength: &totalLength,
            maxLength: maxCharacters
        )

        let joined = collectedTexts.joined(separator: "\n")
        let isRich = collectedTexts.count > 3 || joined.count > 60

        return WindowTextContext(
            appName: appName,
            bundleId: bundleId,
            pid: pid,
            windowTitle: windowTitle,
            browserUrl: browserUrl,
            visibleTexts: collectedTexts,
            fullText: joined,
            isAXRich: isRich
        )
    }

    // MARK: - 递归遍历节点

    private static func traverseElement(
        element: AXUIElement,
        depth: Int,
        maxDepth: Int,
        collected: inout [String],
        totalLength: inout Int,
        maxLength: Int
    ) {
        guard depth <= maxDepth, totalLength < maxLength else { return }

        // 提取节点自身的文本属性
        extractText(from: element, attribute: kAXValueAttribute as CFString, collected: &collected, totalLength: &totalLength)
        extractText(from: element, attribute: kAXDescriptionAttribute as CFString, collected: &collected, totalLength: &totalLength)
        extractText(from: element, attribute: kAXTitleAttribute as CFString, collected: &collected, totalLength: &totalLength)

        guard totalLength < maxLength else { return }

        // 获取子节点
        var childrenRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef)
        guard result == .success, let children = childrenRef as? [AXUIElement] else {
            return
        }

        for child in children {
            guard totalLength < maxLength else { break }
            traverseElement(
                element: child,
                depth: depth + 1,
                maxDepth: maxDepth,
                collected: &collected,
                totalLength: &totalLength,
                maxLength: maxLength
            )
        }
    }

    private static func extractText(
        from element: AXUIElement,
        attribute: CFString,
        collected: inout [String],
        totalLength: inout Int
    ) {
        var valueRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &valueRef) == .success,
              let str = valueRef as? String else {
            return
        }

        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count > 1 else { return }

        // 避免重复行
        if collected.last != trimmed {
            collected.append(trimmed)
            totalLength += trimmed.count
        }
    }

    // MARK: - 浏览器 URL 提取（AppleScript 极速查询）

    private static func extractBrowserUrl(appName: String) -> String? {
        let script: String
        if appName.contains("Safari") {
            script = "tell application \"Safari\" to if (count of windows) > 0 then return URL of current tab of front window"
        } else if appName.contains("Chrome") || appName.contains("Arc") || appName.contains("Edge") || appName.contains("Brave") {
            script = "tell application \"\(appName)\" to if (count of windows) > 0 then return URL of active tab of front window"
        } else {
            return nil
        }

        var error: NSDictionary?
        if let appleScript = NSAppleScript(source: script) {
            let output = appleScript.executeAndReturnError(&error)
            if error == nil, let urlStr = output.stringValue, !urlStr.isEmpty {
                return urlStr
            }
        }
        return nil
    }
}
#endif
