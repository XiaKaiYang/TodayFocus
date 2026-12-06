import AppKit
import Foundation
import SwiftUI

public enum DreamSetupTheme: String, CaseIterable, Identifiable, Sendable {
    case cyberpunk = "赛博朋克"
    case aurora = "极光幻境"
    case matrix = "黑客终端"
    case sunset = "日落暖橙"
    case studioWhite = "极简白"

    /// 房间里那几块屏幕（双联屏、机箱侧透、灯板）的固定配色。
    ///
    /// 以前这里是可选项，玩家在「桌搭定制」面板里切。那个面板删掉了 ——
    /// 原版就是自己一件件摆家具，不该再单开一层主题定制。
    /// 配色保留成常量，渲染层照旧按它上色。
    public static let current: DreamSetupTheme = .cyberpunk

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .cyberpunk: return "sparkles.rectangle.stack.fill"
        case .aurora: return "waveform.path"
        case .matrix: return "terminal.fill"
        case .sunset: return "sun.horizon.fill"
        case .studioWhite: return "circle.lefthalf.filled"
        }
    }

    public var primaryColor: NSColor {
        switch self {
        case .cyberpunk:
            return NSColor(srgbRed: 0.0, green: 0.94, blue: 1.0, alpha: 1.0) // Electric Cyan
        case .aurora:
            return NSColor(srgbRed: 0.0, green: 1.0, blue: 0.55, alpha: 1.0) // Neon Emerald
        case .matrix:
            return NSColor(srgbRed: 0.15, green: 1.0, blue: 0.30, alpha: 1.0) // Terminal Green
        case .sunset:
            return NSColor(srgbRed: 1.0, green: 0.68, blue: 0.15, alpha: 1.0) // Golden Amber
        case .studioWhite:
            return NSColor(srgbRed: 0.95, green: 0.96, blue: 1.0, alpha: 1.0) // Studio White
        }
    }

    public var secondaryColor: NSColor {
        switch self {
        case .cyberpunk:
            return NSColor(srgbRed: 1.0, green: 0.0, blue: 0.55, alpha: 1.0) // Hot Magenta
        case .aurora:
            return NSColor(srgbRed: 0.65, green: 0.15, blue: 1.0, alpha: 1.0) // Mystic Violet
        case .matrix:
            return NSColor(srgbRed: 0.0, green: 0.45, blue: 0.22, alpha: 1.0) // Cyber Dark Green
        case .sunset:
            return NSColor(srgbRed: 1.0, green: 0.32, blue: 0.22, alpha: 1.0) // Sunset Coral
        case .studioWhite:
            return NSColor(srgbRed: 0.82, green: 0.68, blue: 0.25, alpha: 1.0) // Champagne Gold
        }
    }

    public var primarySwiftUIColor: Color {
        Color(nsColor: primaryColor)
    }

    public var secondarySwiftUIColor: Color {
        Color(nsColor: secondaryColor)
    }

    public var description: String {
        switch self {
        case .cyberpunk: return "霓虹电青 × 魅影洋红"
        case .aurora: return "翡翠极光 × 幻影深紫"
        case .matrix: return "黑客荧光 × 赛博深绿"
        case .sunset: return "日落琥珀 × 晚霞暖橘"
        case .studioWhite: return "5000K 录音室 × 香槟金"
        }
    }
}
