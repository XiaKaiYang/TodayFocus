import Foundation

#if os(macOS)
import AppKit
import CoreGraphics
import ScreenCaptureKit

public enum ScreenCaptureResult {
    case success(jpegData: Data)
    case excludedApp(name: String)
    case permissionDenied
    case failed
}

public final class AIVisionScreenCapturer {
    public static func captureOptimizedJPEG(
        maxDimension: CGFloat = 960,
        excludedAppNames: [String] = []
    ) async -> ScreenCaptureResult {
        // 1. 检查前台应用是否命中系统级敏感排除规则（Fail-safe 密码管理器/银行等）或用户自定义排除名单
        if let frontApp = NSWorkspace.shared.frontmostApplication {
            let appName = frontApp.localizedName ?? ""
            let bundleID = frontApp.bundleIdentifier ?? ""
            if PerceptionExclusionManager.shared.isSensitiveExcluded(appName: appName, bundleId: bundleID) {
                return .excludedApp(name: appName.isEmpty ? bundleID : appName)
            }
            for excluded in excludedAppNames {
                let trimmed = excluded.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                if appName.localizedCaseInsensitiveContains(trimmed) ||
                   bundleID.localizedCaseInsensitiveContains(trimmed) {
                    return .excludedApp(name: appName.isEmpty ? trimmed : appName)
                }
            }
        }

        // 2. 预检录屏权限，未授权时绝不静默触发系统弹窗
        guard CGPreflightScreenCaptureAccess() else {
            return .permissionDenied
        }

        // 3. 利用现代 ScreenCaptureKit 高性能截取主屏幕并硬件缩放
        let shareableContent: SCShareableContent
        do {
            shareableContent = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            return .permissionDenied
        }

        guard let display = shareableContent.displays.first else {
            return .failed
        }

        // 从底层屏捕过滤器中直接剔除分屏或后台可见的敏感应用窗口（密码管理器/私人聊天等）
        let trimmedExclusions = excludedAppNames
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let excludedApplications = shareableContent.applications.filter { app in
            if PerceptionExclusionManager.shared.isSensitiveExcluded(
                appName: app.applicationName,
                bundleId: app.bundleIdentifier
            ) {
                return true
            }
            return trimmedExclusions.contains { kw in
                app.applicationName.localizedCaseInsensitiveContains(kw) ||
                app.bundleIdentifier.localizedCaseInsensitiveContains(kw)
            }
        }

        let filter = SCContentFilter(
            display: display,
            excludingApplications: excludedApplications,
            exceptingWindows: []
        )
        let config = SCStreamConfiguration()
        let scale = min(maxDimension / CGFloat(max(display.width, display.height)), 1.0)
        config.width = max(Int(CGFloat(display.width) * scale), 1)
        config.height = max(Int(CGFloat(display.height) * scale), 1)
        config.showsCursor = false

        guard let image = try? await SCScreenshotManager.captureImage(
            contentFilter: filter,
            configuration: config
        ) else {
            return .failed
        }

        let bitmapRep = NSBitmapImageRep(cgImage: image)
        guard let jpegData = bitmapRep.representation(using: .jpeg, properties: [.compressionFactor: 0.6]) else {
            return .failed
        }

        return .success(jpegData: jpegData)
    }
}
#else
public enum ScreenCaptureResult {
    case success(jpegData: Data)
    case excludedApp(name: String)
    case permissionDenied
    case failed
}

public final class AIVisionScreenCapturer {
    public static func captureOptimizedJPEG(
        maxDimension: CGFloat = 960,
        excludedAppNames: [String] = []
    ) async -> ScreenCaptureResult {
        return .failed
    }
}
#endif
