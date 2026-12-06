import SwiftUI
#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

enum AppSurfaceTheme {
    static let primaryTextOpacity = 0.82
    static let secondaryTextOpacity = 0.58
    static let tertiaryTextOpacity = 0.50
    static let mutedTextOpacity = 0.46
    static let accentTextOpacity = 0.88
    static let cardBorderOpacity = 0.06
    static let standardCardFillOpacity = 0.56
    static let elevatedCardFillOpacity = 0.72
    static let softCardFillOpacity = 0.74
    static let sidebarFillOpacity = 0.0
    static let sidebarSelectedFillOpacity = 0.0
    static let sidebarSelectionAccentOpacity = 0.18
    static let taskSelectorGlyphOpacity = 0.74
    static let taskSelectorWarmGlyphRed = 0.40
    static let taskSelectorWarmGlyphGreen = 0.35
    static let taskSelectorWarmGlyphBlue = 0.31
    static let taskSelectorWarmBorderRed = 0.63
    static let taskSelectorWarmBorderGreen = 0.56
    static let taskSelectorWarmBorderBlue = 0.49
    static let inputFillOpacity = 0.0
    static let inputStrokeOpacity = 0.12
    static let glassFillTopOpacity = 0.24
    static let glassFillBottomOpacity = 0.12
    static let glassStrokeOpacity = 0.10
    static let glassShadowOpacity = 0.12

    static var canvasGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.965, green: 0.952, blue: 0.938), // Warm Sand Ivory #F6F3EF
                Color(red: 0.942, green: 0.925, blue: 0.905)  // Warm Sand Tone #F0ECE7
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    // MARK: - Neumorphic Design System Tokens (Design Specification)
    static let deepTeal = Color(red: 0.043, green: 0.306, blue: 0.345) // #0B4E58 Legacy Accent (Retained for compatibility)
    static let deepTealDark = Color(red: 0.027, green: 0.224, blue: 0.255)
    static let deepTealLight = Color(red: 0.063, green: 0.380, blue: 0.424)
    static let deepTealGlow = Color(red: 0.043, green: 0.306, blue: 0.345).opacity(0.28)

    // MARK: - Claymorphic Coral & Porcelain Design System Tokens (From Reference Image)
    static let coralClay = Color(red: 0.88, green: 0.49, blue: 0.43) // #E07D6E Warm Terracotta Coral
    static let coralClayDark = Color(red: 0.80, green: 0.41, blue: 0.35)
    static let coralClayLight = Color(red: 0.94, green: 0.58, blue: 0.52)
    static let coralGlow = coralClay.opacity(0.32)
    static var coralGradient: LinearGradient {
        LinearGradient(
            colors: [coralClayLight, coralClay],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static let mintCeladon = Color(red: 0.56, green: 0.79, blue: 0.73) // #8EC9BA Soft Sage Mint
    static let mintCeladonDark = Color(red: 0.44, green: 0.69, blue: 0.63)
    static let mintGlow = mintCeladon.opacity(0.28)

    static let warmOat = Color(red: 0.88, green: 0.74, blue: 0.59) // #E0BD96 Warm Oat Biscuit
    static let warmOatDark = Color(red: 0.78, green: 0.63, blue: 0.48)

    static let porcelainWhite = Color(red: 0.985, green: 0.978, blue: 0.970) // Porcelain Ceramic White
    static let ribbonCoral = Color(red: 0.95, green: 0.70, blue: 0.66) // Flowing Coral Backdrop Ribbon

    static let sandBase = Color(red: 0.952, green: 0.938, blue: 0.920) // Base Layer
    static let sandRaised = Color(red: 0.985, green: 0.978, blue: 0.970) // Porcelain Ceramic White
    static let sandSunken = Color(red: 0.930, green: 0.910, blue: 0.885) // Inset Ceramic Layer
    static let sandBorder = Color(red: 0.880, green: 0.850, blue: 0.815) // Border
    static let lightShadow = Color.white.opacity(0.92)
    static let darkShadow = Color(red: 0.68, green: 0.60, blue: 0.54).opacity(0.24)
    static let deepShadow = Color(red: 0.58, green: 0.50, blue: 0.44).opacity(0.20)
    static let invertedText = Color(red: 0.98, green: 0.98, blue: 0.99)
    static let charcoalText = Color(red: 0.17, green: 0.15, blue: 0.14) // Warm Charcoal from reference image

    // MARK: - Accessible Accent Pairs (WCAG 2.2 AA)
    // 珊瑚/薄荷/燕麦的实底与文字组合经过对比度校验（见设计规范 02 节）。
    // 规则：珊瑚实底只用炭黑字，按下态反相为深珊瑚底 + 瓷白字。

    /// 珊瑚按下态实底 #B14E3F
    static let coralClayPressed = Color(red: 0.694, green: 0.306, blue: 0.247)
    /// 珊瑚实底上的文字：炭黑 #2B2624（对 coralClay 为 5.2:1）。禁止改用白色 —— 仅 2.9:1
    static let onCoralText = charcoalText
    /// 珊瑚按下态实底上的文字：瓷白（对 coralClayPressed 为 5.2:1）
    static let onCoralPressedText = porcelainWhite
    /// 浅色底上的珊瑚文字 #8F3B2E（对沙底 6.7:1，对珊瑚淡底 5.6:1）
    static let coralText = Color(red: 0.561, green: 0.231, blue: 0.180)
    /// 浅色底上的薄荷文字 #356E60（对沙底 5.3:1）
    static let mintText = Color(red: 0.208, green: 0.431, blue: 0.376)
    /// 浅色底上的燕麦文字 #6B4E22（对沙底 6.9:1）
    static let oatText = Color(red: 0.420, green: 0.306, blue: 0.133)

    static var deepTealGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.05, green: 0.35, blue: 0.40),
                Color(red: 0.03, green: 0.26, blue: 0.30)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var primaryText: Color {
        Color.black.opacity(primaryTextOpacity)
    }

    static var secondaryText: Color {
        Color.black.opacity(secondaryTextOpacity)
    }

    static var tertiaryText: Color {
        Color.black.opacity(tertiaryTextOpacity)
    }

    static var mutedText: Color {
        Color.black.opacity(mutedTextOpacity)
    }

    static var accentText: Color {
        Color.black.opacity(accentTextOpacity)
    }

    static var outline: Color {
        Color.black.opacity(cardBorderOpacity)
    }

    static var accentGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.16, green: 0.66, blue: 0.58),
                Color(red: 0.09, green: 0.48, blue: 0.46)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    // MARK: - Tencent VIP Metallic Gold (腾讯会员金色)
    static var tencentVipGoldGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 1.00, green: 0.94, blue: 0.72), // #FFF0B8 Top Lustrous Champagne Sheen
                Color(red: 0.99, green: 0.80, blue: 0.32), // #FDCC52 Vibrant Radiant Gold
                Color(red: 0.92, green: 0.60, blue: 0.12), // #EB991F Imperial Amber Gold
                Color(red: 0.76, green: 0.44, blue: 0.05)  // #C2700D Deep Metallic Bronze Base
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    static var tencentVipGoldShadow: Color {
        Color(red: 0.65, green: 0.35, blue: 0.05).opacity(0.32)
    }

    static var sidebarSelectionAccent: Color {
        Color.black.opacity(sidebarSelectionAccentOpacity)
    }

    static var taskSelectorGlyph: Color {
        Color.black.opacity(taskSelectorGlyphOpacity)
    }

    static var taskSelectorWarmGlyph: Color {
        Color(
            red: taskSelectorWarmGlyphRed,
            green: taskSelectorWarmGlyphGreen,
            blue: taskSelectorWarmGlyphBlue
        )
    }

    static var taskSelectorWarmBorder: Color {
        Color(
            red: taskSelectorWarmBorderRed,
            green: taskSelectorWarmBorderGreen,
            blue: taskSelectorWarmBorderBlue
        )
    }

    static var taskSelectorWarmText: Color {
        taskSelectorWarmGlyph.opacity(0.88)
    }

    static var inputBorder: Color {
        Color.black.opacity(inputStrokeOpacity)
    }

    static var glassTopTint: Color {
        Color(red: 0.88, green: 0.91, blue: 0.97).opacity(glassFillTopOpacity)
    }

    static var glassBottomTint: Color {
        Color(red: 0.81, green: 0.86, blue: 0.95).opacity(glassFillBottomOpacity)
    }

    static var glassStroke: Color {
        Color.black.opacity(glassStrokeOpacity)
    }

    static var glassShadow: Color {
        Color(red: 0.56, green: 0.62, blue: 0.72).opacity(glassShadowOpacity)
    }
}

enum AppCardSurfaceStyle {
    case standard
    case elevated
    case soft
    case sidebar
    case sidebarSelected
}

struct ClaySphereView: View {
    let color: Color
    let size: CGFloat

    var body: some View {
        ZStack {
            // Main spherical gradient
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            color.opacity(0.95),
                            color,
                            color.opacity(0.85)
                        ],
                        center: .init(x: 0.35, y: 0.30),
                        startRadius: 2,
                        endRadius: size * 0.7
                    )
                )
                .overlay(
                    // Soft specular bounce highlight
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color.white.opacity(0.85),
                                    Color.white.opacity(0.0)
                                ],
                                center: .init(x: 0.32, y: 0.28),
                                startRadius: 1,
                                endRadius: size * 0.35
                            )
                        )
                )
                .shadow(
                    color: Color(red: 0.65, green: 0.58, blue: 0.52).opacity(0.24),
                    radius: size * 0.22,
                    x: size * 0.12,
                    y: size * 0.16
                )
                .frame(width: size, height: size)
        }
    }
}

struct AppBackgroundTextureView: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                // Fallback base warm cream canvas gradient
                AppSurfaceTheme.canvasGradient

                // High-resolution tactile parchment texture
                if let image = Self.loadedTextureImage {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                } else {
                    Image("AppBackgroundTexture")
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                }
            }
        }
    }

    private static let loadedTextureImage: NSImage? = {
        if let img = NSImage(named: "AppBackgroundTexture") {
            return img
        }
        if let url = Bundle.main.url(forResource: "app_background_texture", withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        let fallbackPath = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/app_background_texture.png")
            .path
        if FileManager.default.fileExists(atPath: fallbackPath),
           let img = NSImage(contentsOfFile: fallbackPath) {
            return img
        }
        return nil
    }()
}

private struct AppDimmedEnvironmentKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

extension EnvironmentValues {
    var isAppDimmed: Bool {
        get { self[AppDimmedEnvironmentKey.self] }
        set { self[AppDimmedEnvironmentKey.self] = newValue }
    }
}

struct AppCanvasBackground: View {
    @Environment(\.isAppDimmed) private var environmentIsDimmed
    var isDimmed: Bool = false

    private var effectiveDimmed: Bool {
        isDimmed || environmentIsDimmed
    }

    var body: some View {
        ZStack {
            if effectiveDimmed {
                // Dimmed, dark ambient background to eliminate visual noise during focus
                LinearGradient(
                    colors: [
                        Color(red: 0.10, green: 0.11, blue: 0.13),
                        Color(red: 0.07, green: 0.08, blue: 0.09)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                RadialGradient(
                    colors: [
                        Color(red: 0.14, green: 0.16, blue: 0.19).opacity(0.45),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 80,
                    endRadius: 650
                )
            } else {
                // Base warm textured paper background
                AppBackgroundTextureView()

                // Floating 3D pastel clay spheres (from reference image)
                GeometryReader { proxy in
                    let w = proxy.size.width
                    let h = proxy.size.height
                    // 1. Top left mint sphere
                    ClaySphereView(color: AppSurfaceTheme.mintCeladon, size: 36)
                        .offset(x: w * 0.03, y: h * 0.36)

                    // 2. Top middle coral sphere
                    ClaySphereView(color: AppSurfaceTheme.coralClayLight, size: 20)
                        .offset(x: w * 0.62, y: h * 0.05)

                    // 3. Top right mint sphere
                    ClaySphereView(color: AppSurfaceTheme.mintCeladon, size: 34)
                        .offset(x: w * 0.90, y: h * 0.11)

                    // 4. Middle right large oat sphere
                    ClaySphereView(color: AppSurfaceTheme.warmOat, size: 56)
                        .offset(x: w * 0.92, y: h * 0.22)

                    // 5. Left lower coral sphere
                    ClaySphereView(color: AppSurfaceTheme.coralClay, size: 48)
                        .offset(x: w * 0.02, y: h * 0.68)

                    // 6. Bottom right mint sphere
                    ClaySphereView(color: AppSurfaceTheme.mintCeladon, size: 52)
                        .offset(x: w * 0.90, y: h * 0.78)

                    // 7. Small coral sphere near center-right
                    ClaySphereView(color: AppSurfaceTheme.coralClayLight, size: 16)
                        .offset(x: w * 0.93, y: h * 0.58)
                }
                .allowsHitTesting(false)
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.35), value: isDimmed)
    }
}

struct AppCardSurface: View {
    let style: AppCardSurfaceStyle
    let cornerRadius: CGFloat

    init(style: AppCardSurfaceStyle, cornerRadius: CGFloat = 28) {
        self.style = style
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(fillColor)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(borderColor, lineWidth: 1)
            )
    }

    private var fillColor: Color {
        switch style {
        case .standard:
            Color.white.opacity(AppSurfaceTheme.standardCardFillOpacity)
        case .elevated:
            Color.white.opacity(AppSurfaceTheme.elevatedCardFillOpacity)
        case .soft:
            Color.white.opacity(AppSurfaceTheme.softCardFillOpacity)
        case .sidebar:
            Color.white.opacity(AppSurfaceTheme.sidebarFillOpacity)
        case .sidebarSelected:
            Color.white.opacity(AppSurfaceTheme.sidebarSelectedFillOpacity)
        }
    }

    private var borderColor: Color {
        switch style {
        case .sidebarSelected:
            Color.black.opacity(0.08)
        case .standard, .elevated, .soft, .sidebar:
            AppSurfaceTheme.outline
        }
    }
}

struct AppInputSurface: View {
    let cornerRadius: CGFloat
    let fillColor: Color
    let strokeColor: Color

    init(
        cornerRadius: CGFloat = 22,
        fillColor: Color = Color.black.opacity(AppSurfaceTheme.inputFillOpacity),
        strokeColor: Color = AppSurfaceTheme.inputBorder
    ) {
        self.cornerRadius = cornerRadius
        self.fillColor = fillColor
        self.strokeColor = strokeColor
    }

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(fillColor)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(strokeColor, lineWidth: 1)
            )
    }
}

struct AppGlassRoundedSurface: View {
    let cornerRadius: CGFloat
    let tint: Color?

    init(cornerRadius: CGFloat = 20, tint: Color? = nil) {
        self.cornerRadius = cornerRadius
        self.tint = tint
    }

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        AppSurfaceTheme.glassTopTint,
                        AppSurfaceTheme.glassBottomTint
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .opacity(0.52)
            )
            .overlay {
                if let tint {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(tint.opacity(0.16))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(AppSurfaceTheme.glassStroke, lineWidth: 1)
            )
            .shadow(color: AppSurfaceTheme.glassShadow, radius: 14, y: 8)
    }
}

struct AppGlassCapsuleSurface: View {
    let tint: Color?

    init(tint: Color? = nil) {
        self.tint = tint
    }

    var body: some View {
        Capsule(style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        AppSurfaceTheme.glassTopTint,
                        AppSurfaceTheme.glassBottomTint
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                Capsule(style: .continuous)
                    .fill(.ultraThinMaterial)
                    .opacity(0.52)
            )
            .overlay {
                if let tint {
                    Capsule(style: .continuous)
                        .fill(tint.opacity(0.16))
                }
            }
            .overlay(
                Capsule(style: .continuous)
                    .stroke(AppSurfaceTheme.glassStroke, lineWidth: 1)
            )
            .shadow(color: AppSurfaceTheme.glassShadow, radius: 12, y: 7)
    }
}

struct AppGlassCircleSurface: View {
    let tint: Color?

    init(tint: Color? = nil) {
        self.tint = tint
    }

    var body: some View {
        Circle()
            .fill(
                LinearGradient(
                    colors: [
                        AppSurfaceTheme.glassTopTint,
                        AppSurfaceTheme.glassBottomTint
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                Circle()
                    .fill(.ultraThinMaterial)
                    .opacity(0.52)
            )
            .overlay {
                if let tint {
                    Circle()
                        .fill(tint.opacity(0.16))
                }
            }
            .overlay(
                Circle()
                    .stroke(AppSurfaceTheme.glassStroke, lineWidth: 1)
            )
            .shadow(color: AppSurfaceTheme.glassShadow, radius: 12, y: 8)
    }
}

struct AppAccentButtonStyle: ButtonStyle {
    let cornerRadius: CGFloat

    init(cornerRadius: CGFloat = 16) {
        self.cornerRadius = cornerRadius
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundStyle(AppSurfaceTheme.invertedText)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(configuration.isPressed ? AppSurfaceTheme.deepTealDark : AppSurfaceTheme.deepTeal)
            )
            .shadow(
                color: AppSurfaceTheme.deepTealGlow.opacity(configuration.isPressed ? 0.18 : 0.35),
                radius: 10,
                y: 5
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Neumorphic Design System Button Styles
struct NeumorphicPrimaryButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 14

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(
                configuration.isPressed ? AppSurfaceTheme.onCoralPressedText : AppSurfaceTheme.onCoralText
            )
            .padding(.horizontal, 20)
            .padding(.vertical, 10.5)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        configuration.isPressed ? AppSurfaceTheme.coralClayPressed : AppSurfaceTheme.coralClay
                    )
            )
            .shadow(
                color: AppSurfaceTheme.coralGlow.opacity(configuration.isPressed ? 0.20 : 0.45),
                radius: configuration.isPressed ? 4 : 8,
                y: configuration.isPressed ? 2 : 4
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct NeumorphicSecondaryButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 14

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(AppSurfaceTheme.primaryText)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(
                Group {
                    if configuration.isPressed {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(AppSurfaceTheme.sandSunken)
                            .overlay(
                                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                    .stroke(AppSurfaceTheme.sandBorder.opacity(0.6), lineWidth: 0.5)
                            )
                    } else {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(AppSurfaceTheme.sandRaised)
                            .overlay(
                                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                    .stroke(Color.black.opacity(0.04), lineWidth: 0.5)
                            )
                            .shadow(color: AppSurfaceTheme.lightShadow, radius: 4, x: -2, y: -2)
                            .shadow(color: AppSurfaceTheme.darkShadow, radius: 5, x: 2, y: 3)
                    }
                }
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct NeumorphicCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 20
    var isSunken: Bool = false

    func body(content: Content) -> some View {
        content
            .background(
                Group {
                    if isSunken {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(AppSurfaceTheme.sandSunken)
                            .overlay(
                                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                    .stroke(AppSurfaceTheme.sandBorder.opacity(0.6), lineWidth: 1)
                            )
                    } else {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(AppSurfaceTheme.sandRaised)
                            .overlay(
                                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                    .stroke(Color.black.opacity(0.04), lineWidth: 0.5)
                            )
                            .shadow(color: AppSurfaceTheme.lightShadow, radius: 6, x: -3, y: -3)
                            .shadow(color: AppSurfaceTheme.darkShadow, radius: 8, x: 4, y: 5)
                    }
                }
            )
    }
}

extension View {
    func neumorphicCard(cornerRadius: CGFloat = 20) -> some View {
        modifier(NeumorphicCardModifier(cornerRadius: cornerRadius, isSunken: false))
    }

    func neumorphicSunken(cornerRadius: CGFloat = 16) -> some View {
        modifier(NeumorphicCardModifier(cornerRadius: cornerRadius, isSunken: true))
    }

    func tencentVipGoldStyle() -> some View {
        self
            .foregroundStyle(AppSurfaceTheme.tencentVipGoldGradient)
            .shadow(color: AppSurfaceTheme.tencentVipGoldShadow, radius: 1.2, x: 0, y: 1)
    }
}

struct AppSegmentedControl<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let tint: Color?
    let title: (Option) -> String
    let fontSize: CGFloat
    let verticalPadding: CGFloat
    let itemCornerRadius: CGFloat
    let itemSpacing: CGFloat
    let containerPadding: CGFloat
    let containerCornerRadius: CGFloat

    init(
        options: [Option],
        selection: Binding<Option>,
        tint: Color? = nil,
        fontSize: CGFloat = 15,
        verticalPadding: CGFloat = 11,
        itemCornerRadius: CGFloat = 14,
        itemSpacing: CGFloat = 8,
        containerPadding: CGFloat = 6,
        containerCornerRadius: CGFloat = 18,
        title: @escaping (Option) -> String
    ) {
        self.options = options
        _selection = selection
        self.tint = tint
        self.fontSize = fontSize
        self.verticalPadding = verticalPadding
        self.itemCornerRadius = itemCornerRadius
        self.itemSpacing = itemSpacing
        self.containerPadding = containerPadding
        self.containerCornerRadius = containerCornerRadius
        self.title = title
    }

    var body: some View {
        HStack(spacing: itemSpacing) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection

                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                        .foregroundStyle(isSelected ? AppSurfaceTheme.primaryText : AppSurfaceTheme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, verticalPadding)
                        .background(
                            Group {
                                if isSelected {
                                    AppGlassRoundedSurface(cornerRadius: itemCornerRadius, tint: tint)
                                } else {
                                    RoundedRectangle(cornerRadius: itemCornerRadius, style: .continuous)
                                        .fill(Color.clear)
                                }
                            }
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: itemCornerRadius, style: .continuous)
                                .stroke(
                                    isSelected ? Color.clear : AppSurfaceTheme.outline.opacity(0.9),
                                    lineWidth: 1
                                )
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(containerPadding)
        .background(AppInputSurface(cornerRadius: containerCornerRadius))
    }
}

enum DashboardTimeNavigatorMetrics {
    static let outerPadding: CGFloat = 14
    static let sectionSpacing: CGFloat = 12
    static let rowSpacing: CGFloat = 8
    static let segmentedFontSize: CGFloat = 13
    static let segmentedVerticalPadding: CGFloat = 8
    static let segmentedItemCornerRadius: CGFloat = 12
    static let segmentedItemSpacing: CGFloat = 6
    static let segmentedContainerPadding: CGFloat = 4
    static let segmentedContainerCornerRadius: CGFloat = 14
    static let navigatorButtonSize: CGFloat = 38
    static let navigatorButtonCornerRadius: CGFloat = 14
    static let navigatorButtonFontSize: CGFloat = 12
    static let titleFontSize: CGFloat = 18
    static let titleGlyphFontSize: CGFloat = 10
    static let titleHorizontalPadding: CGFloat = 12
    static let titleVerticalPadding: CGFloat = 10
    static let titleCornerRadius: CGFloat = 14
    static let scopeTabSpacing: CGFloat = 18
    static let scopeTabFontSize: CGFloat = 16
    static let scopeTabIndicatorWidth: CGFloat = 22
    static let scopeTabIndicatorHeight: CGFloat = 2
    static let scopeTabVerticalPadding: CGFloat = 2
    static let dayGridSpacing: CGFloat = 8
    static let dayWeekdayFontSize: CGFloat = 9
    static let dayNumberFontSize: CGFloat = 14
    static let dayIndicatorSize: CGFloat = 6
    static let dayCardHeight: CGFloat = 60
    static let dayCardVerticalPadding: CGFloat = 5
    static let dayCardCornerRadius: CGFloat = 14
    static let scopeCardSpacing: CGFloat = 10
    static let scopeCardTopFontSize: CGFloat = 11
    static let scopeCardBottomFontSize: CGFloat = 13
    static let scopeCardMinimumHeight: CGFloat = 52
    static let scopeCardHorizontalPadding: CGFloat = 12
    static let scopeCardVerticalPadding: CGFloat = 9
    static let scopeCardCornerRadius: CGFloat = 14
    static let scopeCardMinimumWidth: CGFloat = 120
    static let scopeCardPreferredWidth: CGFloat = 150
    static let railHeight: CGFloat = 76
    static let outerCornerRadius: CGFloat = 22
}

struct AppDropdownOption<Value: Hashable>: Identifiable, Hashable {
    let value: Value
    let title: String
    let subtitle: String?

    var id: Value { value }

    init(value: Value, title: String, subtitle: String? = nil) {
        self.value = value
        self.title = title
        self.subtitle = subtitle
    }
}

struct AppDropdownField<Value: Hashable>: View {
    let selection: Value?
    let selectedTitle: String
    let options: [AppDropdownOption<Value>]
    let isInteractive: Bool
    let height: CGFloat
    let cornerRadius: CGFloat
    let fillColor: Color
    let strokeColor: Color
    let textColor: Color
    let glyphColor: Color
    let subtitleColor: Color
    let popoverTint: Color?
    let onSelect: (Value) -> Void

    @State private var isPresented = false

    init(
        selection: Value?,
        selectedTitle: String,
        options: [AppDropdownOption<Value>],
        isInteractive: Bool = true,
        height: CGFloat = 48,
        cornerRadius: CGFloat = 18,
        fillColor: Color = Color.clear,
        strokeColor: Color = AppSurfaceTheme.inputBorder,
        textColor: Color = AppSurfaceTheme.primaryText,
        glyphColor: Color = AppSurfaceTheme.secondaryText,
        subtitleColor: Color = AppSurfaceTheme.secondaryText,
        popoverTint: Color? = nil,
        onSelect: @escaping (Value) -> Void
    ) {
        self.selection = selection
        self.selectedTitle = selectedTitle
        self.options = options
        self.isInteractive = isInteractive
        self.height = height
        self.cornerRadius = cornerRadius
        self.fillColor = fillColor
        self.strokeColor = strokeColor
        self.textColor = textColor
        self.glyphColor = glyphColor
        self.subtitleColor = subtitleColor
        self.popoverTint = popoverTint
        self.onSelect = onSelect
    }

    var body: some View {
        Button {
            guard isInteractive, !options.isEmpty else { return }
            isPresented.toggle()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(glyphColor)

                Text(selectedTitle)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(textColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Spacer(minLength: 0)

                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(glyphColor)
                    .opacity(options.isEmpty ? 0.68 : 1)
            }
            .padding(.horizontal, 16)
            .frame(height: height)
            .background(
                AppInputSurface(
                    cornerRadius: cornerRadius,
                    fillColor: fillColor,
                    strokeColor: strokeColor
                )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(
            isPresented: $isPresented,
            attachmentAnchor: .rect(.bounds),
            arrowEdge: .bottom
        ) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(options) { option in
                    dropdownOptionRow(option)
                }
            }
            .padding(12)
            .frame(minWidth: 280, maxWidth: 320, alignment: .leading)
            .background(
                AppGlassRoundedSurface(cornerRadius: 22, tint: popoverTint)
            )
            .padding(8)
        }
    }

    private func dropdownOptionRow(_ option: AppDropdownOption<Value>) -> some View {
        let isSelected = option.value == selection

        return Button {
            onSelect(option.value)
            isPresented = false
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: option.subtitle == nil ? 0 : 3) {
                    Text(option.title)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(textColor)

                    if let subtitle = option.subtitle {
                        Text(subtitle)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(subtitleColor)
                    }
                }

                Spacer(minLength: 12)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(glyphColor)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? fillColor.opacity(0.95) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isSelected ? strokeColor.opacity(0.85) : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct AppGlassButtonStyle: ButtonStyle {
    let cornerRadius: CGFloat
    let tint: Color?
    let foregroundColor: Color
    let horizontalPadding: CGFloat
    let verticalPadding: CGFloat

    init(
        cornerRadius: CGFloat = 16,
        tint: Color? = nil,
        foregroundColor: Color = AppSurfaceTheme.primaryText,
        horizontalPadding: CGFloat = 16,
        verticalPadding: CGFloat = 10
    ) {
        self.cornerRadius = cornerRadius
        self.tint = tint
        self.foregroundColor = foregroundColor
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundStyle(foregroundColor.opacity(configuration.isPressed ? 0.76 : 1))
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(
                AppGlassRoundedSurface(cornerRadius: cornerRadius, tint: tint)
                    .opacity(configuration.isPressed ? 0.84 : 1)
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct DashboardTimeNavigator: View {
    let selectedScope: DashboardTimeScope
    let referenceTitle: String
    let timeStrip: DashboardTimeStrip
    let onSelectScope: @MainActor (DashboardTimeScope) -> Void
    let onMoveBackward: @MainActor () -> Void
    let onMoveForward: @MainActor () -> Void
    let onSelectDate: @MainActor (Date) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardTimeNavigatorMetrics.sectionSpacing) {
            scopeHeaderTabs

            HStack(spacing: DashboardTimeNavigatorMetrics.rowSpacing) {
                navigatorButton(systemName: "chevron.left", action: onMoveBackward)

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    Text(referenceTitle)
                        .font(.system(size: DashboardTimeNavigatorMetrics.titleFontSize, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                        .lineLimit(1)

                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: DashboardTimeNavigatorMetrics.titleGlyphFontSize, weight: .semibold))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .center)

                Spacer(minLength: 0)

                navigatorButton(systemName: "chevron.right", action: onMoveForward)
            }

            stripContent
        }
    }

    private var scopeHeaderTabs: some View {
        HStack(spacing: DashboardTimeNavigatorMetrics.scopeTabSpacing) {
            ForEach(DashboardTimeScope.allCases, id: \.self) { scope in
                let isSelected = scope == selectedScope

                Button {
                    onSelectScope(scope)
                } label: {
                    VStack(spacing: 6) {
                        Text(scope.title)
                            .font(
                                .system(
                                    size: DashboardTimeNavigatorMetrics.scopeTabFontSize,
                                    weight: isSelected ? .bold : .semibold,
                                    design: .rounded
                                )
                            )
                            .foregroundStyle(
                                isSelected
                                    ? AppSurfaceTheme.primaryText
                                    : AppSurfaceTheme.secondaryText
                            )

                        Capsule(style: .continuous)
                            .fill(Color(red: 0.90, green: 0.33, blue: 0.35))
                            .frame(
                                width: DashboardTimeNavigatorMetrics.scopeTabIndicatorWidth,
                                height: DashboardTimeNavigatorMetrics.scopeTabIndicatorHeight
                            )
                            .opacity(isSelected ? 0.95 : 0)
                    }
                    .padding(.vertical, DashboardTimeNavigatorMetrics.scopeTabVerticalPadding)
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var stripContent: some View {
        switch timeStrip {
        case let .days(days):
            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: DashboardTimeNavigatorMetrics.dayGridSpacing),
                    count: 7
                ),
                spacing: DashboardTimeNavigatorMetrics.dayGridSpacing
            ) {
                ForEach(days) { item in
                    Button {
                        onSelectDate(item.date)
                    } label: {
                        VStack(spacing: 4) {
                            Text(item.weekdayText)
                                .font(.system(size: DashboardTimeNavigatorMetrics.dayWeekdayFontSize, weight: .bold, design: .rounded))
                                .foregroundStyle(item.isSelected ? AppSurfaceTheme.primaryText : AppSurfaceTheme.secondaryText)

                            Text(item.dayText)
                                .font(.system(size: DashboardTimeNavigatorMetrics.dayNumberFontSize, weight: .bold, design: .rounded))
                                .foregroundStyle(item.isSelected ? AppSurfaceTheme.primaryText : AppSurfaceTheme.secondaryText)

                            Circle()
                                .fill(Color(red: 0.90, green: 0.33, blue: 0.35))
                                .frame(
                                    width: DashboardTimeNavigatorMetrics.dayIndicatorSize,
                                    height: DashboardTimeNavigatorMetrics.dayIndicatorSize
                                )
                                .opacity(item.isToday ? 1 : 0)
                        }
                        .frame(maxWidth: .infinity, minHeight: DashboardTimeNavigatorMetrics.dayCardHeight)
                        .padding(.vertical, DashboardTimeNavigatorMetrics.dayCardVerticalPadding)
                        .background(weekdayBackground(for: item))
                    }
                    .buttonStyle(.plain)
                }
            }
        case let .weeks(weeks):
            stripRail { cardWidth in
                ForEach(weeks) { item in
                    Button {
                        onSelectDate(item.startDate)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.topText)
                                .font(.system(size: DashboardTimeNavigatorMetrics.scopeCardTopFontSize, weight: .medium, design: .rounded))
                                .foregroundStyle(item.isSelected ? AppSurfaceTheme.primaryText : AppSurfaceTheme.secondaryText)

                            Text(item.bottomText)
                                .font(.system(size: DashboardTimeNavigatorMetrics.scopeCardBottomFontSize, weight: .bold, design: .rounded))
                                .foregroundStyle(item.isSelected ? AppSurfaceTheme.primaryText : AppSurfaceTheme.secondaryText)
                        }
                        .frame(maxWidth: .infinity, minHeight: DashboardTimeNavigatorMetrics.scopeCardMinimumHeight, alignment: .leading)
                        .padding(.horizontal, DashboardTimeNavigatorMetrics.scopeCardHorizontalPadding)
                        .padding(.vertical, DashboardTimeNavigatorMetrics.scopeCardVerticalPadding)
                        .background(scopeCardBackground(isSelected: item.isSelected))
                    }
                    .frame(width: cardWidth)
                    .buttonStyle(.plain)
                }
            }
        case let .months(months):
            stripRail { cardWidth in
                ForEach(months) { item in
                    Button {
                        onSelectDate(item.date)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.yearText)
                                .font(.system(size: DashboardTimeNavigatorMetrics.scopeCardTopFontSize, weight: .medium, design: .rounded))
                                .foregroundStyle(item.isSelected ? AppSurfaceTheme.primaryText : AppSurfaceTheme.secondaryText)

                            Text(item.monthText)
                                .font(.system(size: DashboardTimeNavigatorMetrics.scopeCardBottomFontSize, weight: .bold, design: .rounded))
                                .foregroundStyle(item.isSelected ? AppSurfaceTheme.primaryText : AppSurfaceTheme.secondaryText)
                        }
                        .frame(maxWidth: .infinity, minHeight: DashboardTimeNavigatorMetrics.scopeCardMinimumHeight, alignment: .leading)
                        .padding(.horizontal, DashboardTimeNavigatorMetrics.scopeCardHorizontalPadding)
                        .padding(.vertical, DashboardTimeNavigatorMetrics.scopeCardVerticalPadding)
                        .background(scopeCardBackground(isSelected: item.isSelected))
                    }
                    .frame(width: cardWidth)
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func navigatorButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: DashboardTimeNavigatorMetrics.navigatorButtonFontSize, weight: .bold))
                .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.78))
                .frame(
                    width: DashboardTimeNavigatorMetrics.navigatorButtonSize,
                    height: DashboardTimeNavigatorMetrics.navigatorButtonSize
                )
        }
        .contentShape(Rectangle())
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func weekdayBackground(for item: DashboardWeekdayItem) -> some View {
        if item.isSelected {
            AppGlassRoundedSurface(
                cornerRadius: DashboardTimeNavigatorMetrics.dayCardCornerRadius,
                tint: Color(red: 0.90, green: 0.33, blue: 0.35)
            )
        } else {
            AppCardSurface(style: .elevated, cornerRadius: DashboardTimeNavigatorMetrics.dayCardCornerRadius)
        }
    }

    @ViewBuilder
    private func scopeCardBackground(isSelected: Bool) -> some View {
        if isSelected {
            AppGlassRoundedSurface(
                cornerRadius: DashboardTimeNavigatorMetrics.scopeCardCornerRadius,
                tint: Color(red: 0.90, green: 0.33, blue: 0.35)
            )
        } else {
            AppCardSurface(style: .elevated, cornerRadius: DashboardTimeNavigatorMetrics.scopeCardCornerRadius)
        }
    }

    private func stripRail<Content: View>(
        @ViewBuilder content: @escaping (_ cardWidth: CGFloat) -> Content
    ) -> some View {
        GeometryReader { geometry in
            let totalSpacing = DashboardTimeNavigatorMetrics.scopeCardSpacing * 4
            let fittedWidth = (geometry.size.width - totalSpacing) / 5
            let cardWidth = min(
                DashboardTimeNavigatorMetrics.scopeCardPreferredWidth,
                max(DashboardTimeNavigatorMetrics.scopeCardMinimumWidth, fittedWidth)
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DashboardTimeNavigatorMetrics.scopeCardSpacing) {
                    content(cardWidth)
                }
                .frame(minWidth: geometry.size.width, alignment: .center)
            }
        }
        .frame(height: DashboardTimeNavigatorMetrics.railHeight)
    }
}

struct AppPromptedTextField: View {
    let prompt: String
    @Binding var text: String
    let axis: Axis
    let cornerRadius: CGFloat
    let horizontalPadding: CGFloat
    let verticalPadding: CGFloat

    init(
        _ prompt: String,
        text: Binding<String>,
        axis: Axis = .horizontal,
        cornerRadius: CGFloat = 22,
        horizontalPadding: CGFloat = 16,
        verticalPadding: CGFloat = 12
    ) {
        self.prompt = prompt
        _text = text
        self.axis = axis
        self.cornerRadius = cornerRadius
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
    }

    var body: some View {
        ZStack(alignment: axis == .vertical ? .topLeading : .leading) {
            if text.isEmpty {
                Text(AppText.tr(prompt))
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.mutedText)
                    .padding(.horizontal, horizontalPadding)
                    .padding(.vertical, verticalPadding)
                    .allowsHitTesting(false)
            }

            TextField("", text: $text, axis: axis)
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)
                .tint(AppSurfaceTheme.primaryText)
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, verticalPadding)
        }
        .background(AppInputSurface(cornerRadius: cornerRadius))
    }
}

#if os(macOS)
typealias AppTextPlatformColor = NSColor
#else
typealias AppTextPlatformColor = UIColor
#endif

struct AppPromptedTextEditor: View {
    let prompt: String
    @Binding var text: String
    let fontSize: CGFloat
    let cornerRadius: CGFloat
    let horizontalInset: CGFloat
    let verticalInset: CGFloat
    var focus: Binding<Bool>? = nil
    var textColor: AppTextPlatformColor? = nil
    var promptColor: Color? = nil
    var fillColor: Color? = nil
    var strokeColor: Color? = nil

    var body: some View {
        ZStack(alignment: .topLeading) {
            AppPromptedTextEditorRepresentable(
                text: $text,
                fontSize: fontSize,
                horizontalInset: horizontalInset,
                verticalInset: verticalInset,
                focus: focus,
                customTextColor: textColor
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(AppText.tr(prompt))
                    .font(.system(size: fontSize, weight: .medium, design: .rounded))
                    .foregroundStyle(promptColor ?? AppSurfaceTheme.mutedText)
                    .padding(.horizontal, horizontalInset)
                    .padding(.vertical, verticalInset)
                    .allowsHitTesting(false)
            }
        }
        .background(
            AppInputSurface(
                cornerRadius: cornerRadius,
                fillColor: fillColor ?? Color.black.opacity(AppSurfaceTheme.inputFillOpacity),
                strokeColor: strokeColor ?? AppSurfaceTheme.inputBorder
            )
        )
    }
}

#if os(macOS)
private final class AppFixedInkTextView: NSTextView {
    var fixedTypingAttributes: [NSAttributedString.Key: Any] = [:] {
        didSet {
            super.typingAttributes = fixedTypingAttributes
            applyFixedInkToExistingText()
        }
    }

    var fixedTextColor: NSColor = .black {
        didSet {
            super.textColor = fixedTextColor
            applyFixedInkToExistingText()
        }
    }

    func applyFixedInkToExistingText() {
        guard let textStorage, textStorage.length > 0 else { return }

        textStorage.addAttributes(
            fixedTypingAttributes,
            range: NSRange(location: 0, length: textStorage.length)
        )
    }

    override func didChangeText() {
        super.didChangeText()
        applyFixedInkToExistingText()
        super.typingAttributes = fixedTypingAttributes
    }

    override func setSelectedRange(
        _ charRange: NSRange,
        affinity: NSSelectionAffinity,
        stillSelecting flag: Bool
    ) {
        super.setSelectedRange(charRange, affinity: affinity, stillSelecting: flag)
        super.typingAttributes = fixedTypingAttributes
    }
}

private struct AppPromptedTextEditorRepresentable: NSViewRepresentable {
    @Binding var text: String
    let fontSize: CGFloat
    let horizontalInset: CGFloat
    let verticalInset: CGFloat
    let focus: Binding<Bool>?
    var customTextColor: AppTextPlatformColor? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        let textView = AppFixedInkTextView()
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.importsGraphics = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.minSize = .zero
        textView.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.textContainerInset = NSSize(width: horizontalInset, height: verticalInset)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.textContainer?.lineFragmentPadding = 0
        textView.string = text
        textView.font = editorFont
        textView.fixedTextColor = editorTextColor
        textView.fixedTypingAttributes = typingAttributes
        textView.insertionPointColor = customTextColor ?? .textColor

        scrollView.documentView = textView
        context.coordinator.textView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self

        guard let textView = scrollView.documentView as? AppFixedInkTextView else { return }

        if textView.string != text {
            textView.string = text
        }

        textView.font = editorFont
        textView.fixedTextColor = editorTextColor
        textView.fixedTypingAttributes = typingAttributes
        textView.insertionPointColor = customTextColor ?? .textColor
        textView.textContainerInset = NSSize(width: horizontalInset, height: verticalInset)
        textView.textContainer?.containerSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.textContainer?.lineFragmentPadding = 0
        textView.applyFixedInkToExistingText()

        if let focus {
            let isFocused = focus.wrappedValue
            let isFirstResponder = textView.window?.firstResponder === textView

            if isFocused && !isFirstResponder {
                textView.window?.makeFirstResponder(textView)
            }
        }
    }

    private var editorFont: NSFont {
        let base = NSFont.systemFont(ofSize: fontSize, weight: .medium)
        if let descriptor = base.fontDescriptor.withDesign(.rounded),
           let rounded = NSFont(descriptor: descriptor, size: fontSize) {
            return rounded
        }
        return base
    }

    private var editorTextColor: NSColor {
        customTextColor ?? NSColor(
            calibratedRed: 0,
            green: 0,
            blue: 0,
            alpha: AppSurfaceTheme.primaryTextOpacity
        )
    }

    private var typingAttributes: [NSAttributedString.Key: Any] {
        [
            .font: editorFont,
            .foregroundColor: editorTextColor
        ]
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: AppPromptedTextEditorRepresentable
        weak var textView: NSTextView?

        init(_ parent: AppPromptedTextEditorRepresentable) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            parent.text = textView?.string ?? ""
        }

        func textDidBeginEditing(_ notification: Notification) {
            parent.focus?.wrappedValue = true
        }

        func textDidEndEditing(_ notification: Notification) {
            parent.focus?.wrappedValue = false
        }
    }
}
#elseif os(iOS)
private final class AppFixedInkTextView: UITextView {}

private struct AppPromptedTextEditorRepresentable: UIViewRepresentable {
    @Binding var text: String
    let fontSize: CGFloat
    let horizontalInset: CGFloat
    let verticalInset: CGFloat
    let focus: Binding<Bool>?
    var customTextColor: AppTextPlatformColor? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = AppFixedInkTextView()
        textView.delegate = context.coordinator
        textView.backgroundColor = .clear
        textView.text = text
        textView.font = editorFont
        textView.textColor = editorTextColor
        textView.tintColor = .systemBlue
        textView.textContainerInset = UIEdgeInsets(
            top: verticalInset,
            left: horizontalInset,
            bottom: verticalInset,
            right: horizontalInset
        )
        textView.textContainer.lineFragmentPadding = 0
        textView.keyboardDismissMode = .interactive
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.parent = self

        if textView.text != text {
            textView.text = text
        }

        textView.font = editorFont
        textView.textColor = editorTextColor
        textView.textContainerInset = UIEdgeInsets(
            top: verticalInset,
            left: horizontalInset,
            bottom: verticalInset,
            right: horizontalInset
        )
        textView.textContainer.lineFragmentPadding = 0

        if let focus {
            if focus.wrappedValue, !textView.isFirstResponder {
                textView.becomeFirstResponder()
            } else if !focus.wrappedValue, textView.isFirstResponder {
                textView.resignFirstResponder()
            }
        }
    }

    private var editorFont: UIFont {
        UIFont.systemFont(ofSize: fontSize, weight: .medium)
    }

    private var editorTextColor: UIColor {
        customTextColor ?? UIColor(
            red: 0,
            green: 0,
            blue: 0,
            alpha: AppSurfaceTheme.primaryTextOpacity
        )
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: AppPromptedTextEditorRepresentable

        init(_ parent: AppPromptedTextEditorRepresentable) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text ?? ""
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            parent.focus?.wrappedValue = true
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            parent.focus?.wrappedValue = false
        }
    }
}
#endif

struct AppInlineStepper: View {
    let title: String
    let valueText: String
    let decrementDisabled: Bool
    let incrementDisabled: Bool
    let onDecrement: () -> Void
    let onIncrement: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
                .foregroundStyle(AppSurfaceTheme.primaryText)

            HStack(spacing: 12) {
                appStepperButton(systemImage: "minus", isDisabled: decrementDisabled, action: onDecrement)
                Text(valueText)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                    .frame(minWidth: 64)
                appStepperButton(systemImage: "plus", isDisabled: incrementDisabled, action: onIncrement)
            }
        }
    }

    private func appStepperButton(
        systemImage: String,
        isDisabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(isDisabled ? AppSurfaceTheme.mutedText : AppSurfaceTheme.primaryText)
                .frame(width: 34, height: 34)
                .background(
                    AppGlassCircleSurface(
                        tint: isDisabled ? Color.black.opacity(0.02) : Color(red: 0.58, green: 0.68, blue: 0.84)
                    )
                )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }
}

extension View {
    func appInputChrome(
        cornerRadius: CGFloat = 22,
        horizontalPadding: CGFloat = 16,
        verticalPadding: CGFloat = 12
    ) -> some View {
        self
            .textFieldStyle(.plain)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(AppInputSurface(cornerRadius: cornerRadius))
    }
}

// MARK: - Design System Components（规范 07 节的 SwiftUI 实现）
//
// 新增界面请优先使用这里的组件，不要再手写
// `Capsule().fill(coralClay)` + `.font(.system(size: 11.5, ...))` 这类一次性样式。
// 所有取值来自 AppSurfaceTheme 令牌，颜色/字号/圆角不在此处重新定义。

/// 圆角阶梯：8 / 12 / 16 / 22 / 28 / 999
enum AppRadius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 22
    static let xxl: CGFloat = 28
    static let full: CGFloat = 999
}

/// 间距阶梯：4pt 基准，2 为唯一半步
enum AppSpace {
    static let s2: CGFloat = 2
    static let s4: CGFloat = 4
    static let s6: CGFloat = 6
    static let s8: CGFloat = 8
    static let s12: CGFloat = 12
    static let s16: CGFloat = 16
    static let s20: CGFloat = 20
    static let s24: CGFloat = 24
    static let s32: CGFloat = 32
    static let s40: CGFloat = 40
    static let s56: CGFloat = 56
}

// MARK: Tag

/// 状态标签。底色用 14–20% 淡底，文字用 800 阶深色 —— 对淡底 5:1 以上。
struct AppTag: View {
    enum Tone {
        case coral, mint, oat, neutral
    }

    let text: String
    var tone: Tone = .neutral

    init(_ text: String, tone: Tone = .neutral) {
        self.text = text
        self.tone = tone
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(foreground)
            .padding(.horizontal, AppSpace.s8)
            .frame(height: 20)
            .background(Capsule().fill(background))
    }

    private var foreground: Color {
        switch tone {
        case .coral: AppSurfaceTheme.coralText
        case .mint: AppSurfaceTheme.mintText
        case .oat: AppSurfaceTheme.oatText
        case .neutral: AppSurfaceTheme.secondaryText
        }
    }

    private var background: Color {
        switch tone {
        case .coral: AppSurfaceTheme.coralClay.opacity(0.14)
        case .mint: AppSurfaceTheme.mintCeladon.opacity(0.18)
        case .oat: AppSurfaceTheme.warmOat.opacity(0.22)
        case .neutral: AppSurfaceTheme.sandSunken
        }
    }
}

// MARK: Progress

struct AppProgressBar: View {
    enum Tone {
        case coral, mint
    }

    let progress: Double
    var tone: Tone = .coral
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            let clamped = min(max(progress, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(AppSurfaceTheme.sandSunken)
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: tone == .coral
                                ? [AppSurfaceTheme.coralClayLight, AppSurfaceTheme.coralClay]
                                : [AppSurfaceTheme.mintCeladon, AppSurfaceTheme.mintCeladonDark],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(0, proxy.size.width * clamped))
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.32), value: progress)
    }
}

/// 计时环。产品签名组件：环宽 10、圆头端点、珊瑚光晕。
struct AppRingProgress: View {
    let progress: Double
    var lineWidth: CGFloat = 10
    var tint: Color = AppSurfaceTheme.coralClay

    var body: some View {
        ZStack {
            Circle()
                .stroke(AppSurfaceTheme.sandSunken, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(
                    tint,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: AppSurfaceTheme.coralGlow, radius: 6, y: 2)
                .animation(.spring(response: 0.42, dampingFraction: 0.78), value: progress)
        }
    }
}

// MARK: Task Row

struct AppTaskRow: View {
    enum State {
        case pending, active, done
    }

    let title: String
    var detail: String?
    var state: State = .pending
    var tag: AppTag?
    var onToggle: (() -> Void)?

    var body: some View {
        HStack(spacing: AppSpace.s12) {
            Button {
                onToggle?()
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(checkboxFill)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(checkboxBorder, lineWidth: state == .done ? 0 : 1.6)
                        )
                        .frame(width: 22, height: 22)

                    if state == .done {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(AppSurfaceTheme.onCoralPressedText)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state == .done ? "标记为未完成" : "标记为完成")

            VStack(alignment: .leading, spacing: AppSpace.s2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(state == .done ? AppSurfaceTheme.tertiaryText : AppSurfaceTheme.primaryText)
                    .strikethrough(state == .done, color: AppSurfaceTheme.tertiaryText)

                if detail != nil || tag != nil {
                    HStack(spacing: AppSpace.s6) {
                        if let detail {
                            Text(detail)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.tertiaryText)
                        }
                        if let tag {
                            tag
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, AppSpace.s12 + 2)
        .padding(.vertical, AppSpace.s12)
        .background(rowBackground)
        .overlay(
            RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous)
                .stroke(rowBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous))
        .shadow(
            color: state == .active ? AppSurfaceTheme.coralGlow.opacity(0.35) : Color.black.opacity(0.04),
            radius: state == .active ? 8 : 2,
            y: state == .active ? 4 : 1
        )
    }

    private var checkboxFill: Color {
        switch state {
        case .done: AppSurfaceTheme.mintCeladonDark
        case .pending, .active: .clear
        }
    }

    private var checkboxBorder: Color {
        state == .active ? AppSurfaceTheme.coralClay : Color.black.opacity(0.20)
    }

    private var rowBackground: Color {
        switch state {
        case .active: AppSurfaceTheme.coralClay.opacity(0.16)
        case .pending: Color.white.opacity(AppSurfaceTheme.elevatedCardFillOpacity)
        case .done: Color.white.opacity(AppSurfaceTheme.standardCardFillOpacity)
        }
    }

    private var rowBorder: Color {
        state == .active ? AppSurfaceTheme.coralClay.opacity(0.36) : AppSurfaceTheme.outline
    }
}

// MARK: Empty State

struct AppEmptyState: View {
    let systemImage: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: AppSpace.s12) {
            ZStack {
                RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous)
                    .fill(AppSurfaceTheme.sandSunken)
                    .frame(width: 48, height: 48)
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
            }

            Text(title)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            Text(message)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.tertiaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(NeumorphicPrimaryButtonStyle())
                    .padding(.top, AppSpace.s4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(AppSpace.s24)
        .background(
            RoundedRectangle(cornerRadius: AppRadius.xl, style: .continuous)
                .fill(Color.white.opacity(AppSurfaceTheme.softCardFillOpacity))
                .overlay(
                    RoundedRectangle(cornerRadius: AppRadius.xl, style: .continuous)
                        .strokeBorder(
                            AppSurfaceTheme.outline,
                            style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                        )
                )
        )
    }
}

// MARK: Toast

struct AppToast: View {
    enum Tone {
        case success, warning
    }

    let text: String
    var tone: Tone = .success

    var body: some View {
        HStack(spacing: AppSpace.s8) {
            Image(systemName: tone == .success ? "checkmark" : "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tone == .success ? AppSurfaceTheme.mintCeladon : AppSurfaceTheme.warmOat)
            Text(text)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.invertedText)
        }
        .padding(.horizontal, AppSpace.s16)
        .padding(.vertical, AppSpace.s12)
        .background(
            RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous)
                .fill(AppSurfaceTheme.charcoalText.opacity(0.92))
        )
        .shadow(color: Color.black.opacity(0.18), radius: 18, y: 10)
    }
}

// MARK: Section Header

struct AppSectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpace.s4) {
            Text(title)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if DEBUG
// MARK: - Preview Gallery

#Preview("组件库") {
    ScrollView {
        VStack(alignment: .leading, spacing: AppSpace.s24) {
            AppSectionHeader(title: "今日概览", subtitle: "4 个任务 · 预计 1 小时 40 分")

            HStack(spacing: AppSpace.s8) {
                AppTag("进行中", tone: .coral)
                AppTag("已完成", tone: .mint)
                AppTag("已中断", tone: .oat)
                AppTag("+2")
            }

            VStack(spacing: AppSpace.s8) {
                AppTaskRow(
                    title: "完成设计规范初稿",
                    detail: "09:00 – 10:30",
                    state: .active,
                    tag: AppTag("进行中", tone: .coral)
                )
                AppTaskRow(
                    title: "评审组件库令牌命名",
                    detail: "11:00",
                    state: .pending,
                    tag: AppTag("待开始", tone: .oat)
                )
                AppTaskRow(
                    title: "整理上周专注数据",
                    detail: "已完成",
                    state: .done,
                    tag: AppTag("25 分钟", tone: .mint)
                )
            }

            VStack(alignment: .leading, spacing: AppSpace.s8) {
                AppProgressBar(progress: 0.68)
                AppProgressBar(progress: 0.42, tone: .mint, height: 4)
            }

            HStack(spacing: AppSpace.s24) {
                AppRingProgress(progress: 0.74)
                    .frame(width: 120, height: 120)
                VStack(spacing: AppSpace.s8) {
                    AppToast(text: "已记录 25 分钟专注")
                    AppToast(text: "专注已中断 · 未计入统计", tone: .warning)
                }
            }

            AppEmptyState(
                systemImage: "checklist",
                title: "今天还没有任务",
                message: "从一个 25 分钟的专注开始，比列一份长清单更有效。",
                actionTitle: "新建第一个任务",
                action: {}
            )
        }
        .padding(AppSpace.s24)
    }
    .background(AppSurfaceTheme.sandBase)
}
#endif

// MARK: - Session Scene Palette（专注会话场景调色板）
//
// 专注页有一套独立于主界面的视觉语言：会话红、拨盘金、夜间深色。
// 这些颜色不参与主题切换（专注态本身就是暗色场景），因此不放进语义层，
// 而是集中命名 —— 避免同一个红在文件里出现 4 个几乎一样的字面量。

enum AppSessionPalette {
    /// 会话主红 #D64240 —— 「今天」徽标、选中描边、拨盘旋钮
    static let alert = Color(red: 0.84, green: 0.26, blue: 0.25)
    /// 会话红亮阶 #E0524F —— 渐变起点、旋钮本体
    static let alertLight = Color(red: 0.88, green: 0.32, blue: 0.31)
    /// 会话红淡阶 #E06B61 —— 渐变过渡
    static let alertSoft = Color(red: 0.88, green: 0.42, blue: 0.38)

    /// 拨盘金 #E6AD52
    static let gold = Color(red: 0.90, green: 0.68, blue: 0.32)
    /// 拨盘金亮阶 #F2B84C —— 暂停态指示点
    static let goldLight = Color(red: 0.95, green: 0.72, blue: 0.30)
    /// 拨盘金淡阶 #F2C766
    static let goldPale = Color(red: 0.95, green: 0.78, blue: 0.40)

    /// 会话成功绿 #59D994 —— 进行中指示点
    static let success = Color(red: 0.35, green: 0.85, blue: 0.58)
    /// 会话信息蓝 #478FE0
    static let info = Color(red: 0.28, green: 0.56, blue: 0.88)

    /// 暖灰描边 #D1C9BF —— 未选中卡片描边
    static let border = Color(red: 0.82, green: 0.79, blue: 0.75)

    /// 夜间深棕 #261A14
    static let nightBrown = Color(red: 0.15, green: 0.10, blue: 0.08)
    /// 夜间深绿 #122621
    static let nightGreen = Color(red: 0.07, green: 0.15, blue: 0.13)
    /// 夜间近黑 #0A1412
    static let nightInk = Color(red: 0.04, green: 0.08, blue: 0.07)

    // MARK: 夜间渐变与描边（专注态 / 休息态两套）
    //
    // 深色卡片不是纯色，是「顶部略亮 → 底部更深」的渐变，再叠一层同色系
    // 描边。原本这 6 个值以字面量形式出现在两个不同的视图里，同一个
    // 「休息夜渐变起点」甚至写了两个略有差异的值（#38261F / #33231C，d=8.7）。

    /// 休息夜渐变起点 #38261F
    static let nightBrownTop = Color(red: 0.22, green: 0.15, blue: 0.12)
    /// 专注夜渐变起点 #1C362E
    static let nightGreenTop = Color(red: 0.11, green: 0.21, blue: 0.18)
    /// 休息夜描边亮 #8C614D
    static let nightBrownEdge = Color(red: 0.55, green: 0.38, blue: 0.30)
    /// 休息夜描边暗 #593829
    static let nightBrownEdgeDeep = Color(red: 0.35, green: 0.22, blue: 0.16)
    /// 专注夜描边亮 #427061
    static let nightGreenEdge = Color(red: 0.26, green: 0.44, blue: 0.38)
    /// 专注夜描边暗 #244238
    static let nightGreenEdgeDeep = Color(red: 0.14, green: 0.26, blue: 0.22)

    /// 夜间径向光晕：休息 #66402E / 专注 #2E614D
    static let nightGlowBrown = Color(red: 0.40, green: 0.25, blue: 0.18)
    static let nightGlowGreen = Color(red: 0.18, green: 0.38, blue: 0.30)

    /// 拨盘中央托盘（专注态）#1A3029
    static let nightPlatter = Color(red: 0.10, green: 0.19, blue: 0.16)

    /// 夜间浅文字 #E6E6EB —— 深色卡片上的副标题
    static let nightText = Color(red: 0.90, green: 0.90, blue: 0.92)

    // MARK: 深色场景里的彩色记号
    //
    // 这些是「深底上的亮色」，如果直接拿到浅底上会不达标；反过来把它们
    // 压暗，深底上又糊掉。所以它们只在会话场景内使用。

    /// 随手记图标珊瑚 #F5947A
    static let coralBright = Color(red: 0.96, green: 0.58, blue: 0.48)
    /// 珊瑚淡阶 #EB8575 —— 选中卡片 tint、光晕
    static let coralLight = Color(red: 0.92, green: 0.52, blue: 0.46)
    /// 代码任务图标蓝 #2E7394
    static let infoDeep = Color(red: 0.18, green: 0.45, blue: 0.58)

    /// 休息 / 暂停斜线纹：常态 #D99E40 / 暗态 #C78C33
    static let goldHatch = Color(red: 0.85, green: 0.62, blue: 0.25)
    static let goldHatchDim = Color(red: 0.78, green: 0.55, blue: 0.20)

    /// 统计卡图标：专注效率火焰 #F09E38 / 最长时段趋势绿 #66B87A
    /// （图标为装饰性，旁边必有文字标签，因此不按 3:1 图形标准收紧）
    static let statEmber = Color(red: 0.94, green: 0.62, blue: 0.22)
    static let statGreen = Color(red: 0.40, green: 0.72, blue: 0.48)

    /// 卡片暖色投影 #736659 —— 比纯黑阴影更贴合陶土质感
    static let warmShadow = Color(red: 0.45, green: 0.40, blue: 0.35)

    /// 傍晚时段色 #9970D1 —— 与 dawn(info)/morning(goldLight)/afternoon(coralClay) 同一组
    static let periodEvening = Color(red: 0.60, green: 0.44, blue: 0.82)

    /// 入场星尘 #87766B —— 专注入口的星野
    static let starDust = Color(red: 0.53, green: 0.46, blue: 0.42)
}

// MARK: - Rest Palette（休息态中性灰）
//
// 专注页在「休息」时会整卡换成冷灰，与专注态的暖砂形成对比 —— 这是刻意
// 的状态提示，不是主题色。7 个值全部集中在这里，改休息态只改一处。

enum AppRestPalette {
    /// 休息卡渐变 #DBE0E6 → #D1D6DB
    static let surfaceLight = Color(red: 0.86, green: 0.88, blue: 0.90)
    static let surfaceDeep = Color(red: 0.82, green: 0.84, blue: 0.86)
    /// 内叠层 #595E66
    static let overlay = Color(red: 0.35, green: 0.37, blue: 0.40)
    /// 卡片描边 #A6ABB3
    static let border = Color(red: 0.65, green: 0.67, blue: 0.70)
    /// 休息态文字 #2E333D —— 压 surfaceLight 为 9.5:1
    static let text = Color(red: 0.18, green: 0.20, blue: 0.24)
    /// 休息胶囊：底 #999EA8 / 描边 #737880
    static let capsuleFill = Color(red: 0.60, green: 0.62, blue: 0.66)
    static let capsuleBorder = Color(red: 0.45, green: 0.47, blue: 0.50)
}

// MARK: - Dial Palette（专注拨盘）
//
// 拨盘是产品里细节最密的一处：刻度、陶土外环、暖砂光晕、中央圆盘、拖拽点。
// 光渐变就有 3 组（5 段砂色 / 4 段日出 / 2 段高光），全部集中在这里。
// 这 11 个色只在拨盘内部使用，不外泄。

enum AppDialPalette {
    /// 刻度 #59524D —— 主刻度 0.38 / 次刻度 0.16，空态再降一档
    static let tick = Color(red: 0.35, green: 0.30, blue: 0.26)

    /// 暖砂光晕环三段：砂 #F0EBE3 / 蜜桃 #F5E3D9 / 燕麦 #F0E0D4
    static let rimSand = Color(red: 0.94, green: 0.92, blue: 0.89)
    static let rimPeach = Color(red: 0.96, green: 0.89, blue: 0.85)
    static let rimOat = Color(red: 0.94, green: 0.88, blue: 0.83)
    /// 光晕弥散 #EB8C73 —— 配 blur 使用
    static let aura = Color(red: 0.92, green: 0.55, blue: 0.45)

    /// 陶土进度环四段（日出方向）：琥珀 → 蜜桃 → 珊瑚 → 深陶土
    static let ringAmber = Color(red: 1.00, green: 0.72, blue: 0.35)
    static let ringPeach = Color(red: 1.00, green: 0.50, blue: 0.30)
    static let ringCoral = Color(red: 0.94, green: 0.38, blue: 0.28)
    static let ringTerracotta = Color(red: 0.86, green: 0.26, blue: 0.22)

    /// 外环高光起点 #FFA659 —— 终点接 AppSessionPalette.alertLight
    static let rimHighlight = Color(red: 1.00, green: 0.65, blue: 0.35)

    /// 中央圆盘描边 #EBE6E0
    static let discStroke = Color(red: 0.92, green: 0.90, blue: 0.88)
}

// MARK: - Analytics Palette（分析页语义色）
//
// 分析页反复出现的「好 / 坏」用 AppFeedbackPalette（跨页面共用）；
// 这里只剩一个分析页专属的强调青。

enum AppAnalyticsPalette {
    /// 强调青 #29A894 —— 会话列表圆点、AI 洞察图标
    /// 与 AppRankPalette.teal(#1FA694) 相差 d=5.4，肉眼同色。
    /// 暂不合并：两者分属分析页与首页排行榜，合并前需要一次视觉走查。
    static let accent = Color(red: 0.16, green: 0.66, blue: 0.58)
}

// MARK: - Chart Palette（图表分类系列色）
//
// 饼图 / 堆叠条的分类配色。7 个色相间隔约 40–50°，保证相邻扇区可区分；
// 循环使用，第 8 个分类回到第一个色。

enum AppChartPalette {
    /// 珊瑚 #DB6157
    static let coral = Color(red: 0.86, green: 0.38, blue: 0.34)
    /// 琥珀 #EDA64A
    static let amber = Color(red: 0.93, green: 0.64, blue: 0.29)
    /// 草绿 #70B37A
    static let grass = Color(red: 0.44, green: 0.70, blue: 0.48)
    /// 青 #389EAB
    static let teal = Color(red: 0.22, green: 0.62, blue: 0.67)
    /// 蓝 #4C7AC7
    static let blue = Color(red: 0.30, green: 0.48, blue: 0.78)
    /// 紫 #9C73BD
    static let violet = Color(red: 0.61, green: 0.45, blue: 0.74)
    /// 品红 #C77594
    static let magenta = Color(red: 0.78, green: 0.46, blue: 0.58)

    /// 按此顺序循环取色，第 8 个分类回到珊瑚
    static let series: [Color] = [coral, amber, grass, teal, blue, violet, magenta]
}

// MARK: - Danger Palette（危险 / 破坏性操作）
//
// 这套色原本在 Plan 与 Tasks 两个文件里逐字重复了一遍（Delete 按钮的
// tint + 前景），属于典型的「同一语义抄两遍」。抽到语义层，改一处即可。
//
// 对比度实测：dangerText 压 porcelainWhite 为 6.86:1；danger 仅用于图标
// 与描边（4.39:1，满足图形 3:1），禁止拿来写小字。

enum AppDangerPalette {
    /// 危险实色 #D63D38 —— 图标、删除标记、未完成状态点
    static let solid = Color(red: 0.84, green: 0.24, blue: 0.22)
    /// 危险淡底 #E6666B —— 玻璃按钮 tint
    static let soft = Color(red: 0.90, green: 0.40, blue: 0.42)
    /// 危险文字 #A02E33 —— 6.86:1，小字唯一可用的一档
    static let text = Color(red: 0.63, green: 0.18, blue: 0.20)
    /// 警示卡淡底 #FAE0D9 —— 账号情绪卡 / 提示条
    static let surface = Color(red: 0.98, green: 0.88, blue: 0.85)
    /// 警示卡描边 #E68073
    static let border = Color(red: 0.90, green: 0.50, blue: 0.45)
}

// MARK: - Feedback Palette（正向 / 分心）
//
// 「这条数据是好是坏」只有两个答案，全产品都用这一对。原本在分析页和
// 分心弹窗里各写了一份一模一样的值。

enum AppFeedbackPalette {
    /// 正向绿 #29A36B —— 专注达成、无分心、好习惯
    static let positive = Color(red: 0.16, green: 0.64, blue: 0.42)
    /// 正向淡底 #E0F2EB —— 情绪卡 / 提示条
    static let positiveSurface = Color(red: 0.88, green: 0.95, blue: 0.92)
    /// 分心橙 #FA7347 —— 分心次数、非专注判定
    static let caution = Color(red: 0.98, green: 0.45, blue: 0.28)
}

// MARK: - Sentiment Palette（账号情绪金标）
//
// 账号页的「情绪 / 成就」卡有 warning / positive / gold 三种调性，
// 前两种已经在用 coralText / mintText，只有 gold 是手写的四连。

enum AppSentimentPalette {
    /// 金标强调 #D9991A
    static let goldAccent = Color(red: 0.85, green: 0.60, blue: 0.10)
    /// 金标文字 #AD730D —— 压 goldSurface 为 4.9:1
    static let goldText = Color(red: 0.68, green: 0.45, blue: 0.05)
    /// 金标淡底 #FCF0D1
    static let goldSurface = Color(red: 0.99, green: 0.94, blue: 0.82)
    /// 金标描边 #E6B340
    static let goldBorder = Color(red: 0.90, green: 0.70, blue: 0.25)
}

// MARK: - Overlay Palette（暗色浮层）
//
// 弹窗、遮罩、专注态导航栏共用一套近黑底。原本健康提醒和分心弹窗
// 各写了一份几乎相同的三级文字色，AppShell 又写了两份遮罩色。

enum AppOverlayPalette {
    /// 弹窗底 #212429
    static let surface = Color(red: 0.13, green: 0.14, blue: 0.17)
    /// 遮罩 #1F2429 —— 压在内容上的半透明层
    static let scrim = Color(red: 0.12, green: 0.14, blue: 0.16)
    /// 专注态导航栏底 #26292E
    static let chrome = Color(red: 0.15, green: 0.16, blue: 0.18)

    /// 一级文字 #F5F7FA
    static let textPrimary = Color(red: 0.96, green: 0.97, blue: 0.98)
    /// 二级文字 #C7CEDB —— 9.7:1
    static let textSecondary = Color(red: 0.78, green: 0.81, blue: 0.86)
    /// 三级文字 #8C949E —— 5.0:1
    static let textMuted = Color(red: 0.55, green: 0.58, blue: 0.62)

    /// 弹窗内行动蓝 #2472E6
    static let actionBlue = Color(red: 0.14, green: 0.52, blue: 0.90)
}

// MARK: - Goal Status Palette（目标状态色）
//
// 键是模型里的 PlanGoalStatus，不是某个界面的场景，所以归语义层：
// 任何视图要展示目标状态都应取这里的颜色，不要再各写一份 switch。
//
// 五色只承担图形语义（甘特条、状态圆点，3:1 达标）；若要作为小字前景，
// 必须换成对应深阶 —— 目前的界面还没有这个用法。

enum AppGoalStatusPalette {
    static func color(for status: PlanGoalStatus) -> Color {
        switch status {
        case .notStarted: return Self.notStarted
        case .inProgress: return Self.inProgress
        case .completed: return Self.completed
        case .unfinished: return Self.unfinished
        case .onHold: return Self.onHold
        }
    }

    /// 未开始 #A1ADC2 —— 冷灰蓝，视觉上最退
    static let notStarted = Color(red: 0.63, green: 0.68, blue: 0.76)
    /// 进行中 #E0756B —— 珊瑚主色的状态表达
    static let inProgress = Color(red: 0.88, green: 0.46, blue: 0.42)
    /// 已完成 #6BAD85 —— 鼠尾草绿
    static let completed = Color(red: 0.42, green: 0.68, blue: 0.52)
    /// 未完成 #D63D38 —— 唯一用高饱和红的状态
    static let unfinished = Color(red: 0.84, green: 0.24, blue: 0.22)
    /// 搁置 #AB997D —— 燕麦灰
    static let onHold = Color(red: 0.67, green: 0.60, blue: 0.49)
}

// MARK: - Surface Palette（暖砂玻璃容器底）
//
// 「玻璃卡片背后的暖色底」在计划页和任务页都出现过，原来是三个几乎一样的
// 手写值（#E0C7A8 / #D1B399 / #CCAB99）。收敛成两档，色差 d<10，肉眼不可辨。

enum AppSurfacePalette {
    /// 暖砂浅 #E0C7A8 —— 时间轴外壳、容器底
    static let warmTint = Color(red: 0.88, green: 0.78, blue: 0.66)
    /// 暖砂深 #D1B399 —— 拖拽预览、子任务卡片
    static let warmTintDeep = Color(red: 0.82, green: 0.70, blue: 0.60)
    /// 暖砂更深 #C2AD9C —— 下拉浮层底
    static let popoverTint = Color(red: 0.76, green: 0.68, blue: 0.61)
}

// MARK: - Control Palette（交互控件）
//
// 分段控件选中态、徽标底色与徽标文字。这些是「控件」而不是「场景」，
// 两个页面用的是同一个 AppSegmentedControl，选中色就该是同一个。

enum AppControlPalette {
    /// 分段选中红 #E04D40 —— 时间跨度 / 计时方式切换的选中 tint
    static let segmentSelected = Color(red: 0.88, green: 0.30, blue: 0.25)
    /// 徽标底 #E6E6EB —— 重复任务徽标
    static let badgeFill = Color(red: 0.90, green: 0.90, blue: 0.92)
    /// 徽标文字 #5F616B —— 压 badgeFill 为 4.95:1（原 #6E707D 仅 3.95:1）
    static let badgeText = Color(red: 0.373, green: 0.380, blue: 0.420)

    /// 信息徽标：底 #388CDC / 文字 #2667AC（压 12% 淡底 4.84:1）
    static let info = Color(red: 0.22, green: 0.55, blue: 0.85)
    static let infoText = Color(red: 0.149, green: 0.404, blue: 0.675)

    /// 滑杆强调 #DB5959
    static let sliderAccent = Color(red: 0.86, green: 0.35, blue: 0.35)

    /// 屏蔽页按钮：主 #6390D1 / 警示 #DB7878
    static let blockerAccent = Color(red: 0.39, green: 0.56, blue: 0.82)
    static let blockerWarn = Color(red: 0.86, green: 0.47, blue: 0.47)
}

// MARK: - Priority Palette（任务优先级）
//
// 键是模型里的 TaskPriority。原本 TasksDashboardView 里两个 struct 各抄了
// 一份一模一样的 switch，共 8 处字面量。

enum AppPriorityPalette {
    static func color(for priority: TaskPriority) -> Color {
        switch priority {
        case .high: return Self.high
        case .medium: return Self.medium
        case .low: return Self.low
        case .none: return Self.none
        }
    }

    /// 高 #DB4D47 —— 3.90:1（2px 描边 / 12pt 图标，满足图形 3:1）
    static let high = Color(red: 0.86, green: 0.30, blue: 0.28)
    /// 中 #B98238 —— 3.19:1。原 #C7914A 只有 2.66:1，连图形门槛都不到
    static let medium = Color(red: 0.725, green: 0.510, blue: 0.220)
    /// 低 #738FAD —— 3.21:1
    static let low = Color(red: 0.45, green: 0.56, blue: 0.68)
    /// 无 #8F8F8F —— 3.10:1
    static let none = Color(red: 0.56, green: 0.56, blue: 0.56)
}

// MARK: - Plan Scene Palette（计划 / 甘特场景调色板）
//
// 甘特图有一套自己的记号色：里程碑红、今日金、进度铜、网格灰。
// 它们跟着「计划」这个场景走，不参与主题切换，因此集中命名。

enum AppPlanPalette {
    /// 里程碑主红 #EB4242 —— 甘特图竖线、旗标图标
    static let milestone = Color(red: 0.92, green: 0.26, blue: 0.26)
    /// 里程碑文字红 #B3352F —— 压 12% 淡底为 4.82:1。
    /// 主红直接当 10–11pt 小字只有 3.19:1，不达标，文字一律用这一档。
    static let milestoneText = Color(red: 0.702, green: 0.208, blue: 0.184)
    /// 里程碑亮阶 #EB8575 —— 时间轴卡片渐变起点、光晕底
    static let milestoneLight = Color(red: 0.92, green: 0.52, blue: 0.46)
    /// 里程碑深阶 #D67061 —— 渐变终点、引线、指针三角
    static let milestoneDeep = Color(red: 0.84, green: 0.44, blue: 0.38)

    /// 今日线金 #E6BA2E
    static let today = Color(red: 0.90, green: 0.73, blue: 0.18)
    /// 达成金星 #FADB73
    static let todayLight = Color(red: 0.98, green: 0.86, blue: 0.45)

    /// 进度铜 #C7875C —— 目标 / 子任务进度条
    static let progressClay = Color(red: 0.78, green: 0.53, blue: 0.36)

    /// 网格灰 #C2C2C2 —— 图表轴线、刻度点
    static let gridLine = Color(red: 0.76, green: 0.76, blue: 0.76)

    /// 快捷动作图标：新建橙 #D9731A / 关联蓝 #297AE0 / 勾选橄榄 #94A86B
    static let iconCreate = Color(red: 0.85, green: 0.45, blue: 0.10)
    static let iconLink = Color(red: 0.16, green: 0.48, blue: 0.88)
    static let iconCheck = Color(red: 0.58, green: 0.66, blue: 0.42)
}

// MARK: - Rank Palette（专注排行榜 / 时长分布）
//
// 首页数据区有一套青色系：进度条、降序徽标、空态图标。它在整个产品里
// 只此一家，属于场景色而非语义色，因此不并入主色阶。

enum AppRankPalette {
    /// 排行榜青 #1FA694 —— 选中胶囊、进度条底
    static let teal = Color(red: 0.12, green: 0.65, blue: 0.58)
    /// 亮阶 #24C7B3 —— 进度条渐变起点
    static let tealLight = Color(red: 0.14, green: 0.78, blue: 0.70)
    /// 中阶 #0F9989 —— 进度条渐变终点
    static let tealMid = Color(red: 0.08, green: 0.60, blue: 0.54)
    /// 深阶 #0F8C7A —— 阴影、描边
    static let tealDeep = Color(red: 0.06, green: 0.55, blue: 0.48)
    /// 文字阶 #0A6E60 —— 5.3:1。
    /// 深阶直接当 10.5–13pt 文字只有 3.5–4.0:1，文字一律用这一档。
    static let tealText = Color(red: 0.039, green: 0.431, blue: 0.376)

    /// 名次徽标底 #1A2447 —— 深藏青，压在彩色进度条上才读得出
    static let badge = Color(red: 0.10, green: 0.14, blue: 0.28)

    /// 名次强调：第一 #F26659 / 第二 #EBA640 / 第三 #40C7B3
    static let first = Color(red: 0.95, green: 0.40, blue: 0.35)
    static let second = Color(red: 0.92, green: 0.65, blue: 0.25)
    static let third = Color(red: 0.25, green: 0.78, blue: 0.70)
}

// MARK: - Mood Gauge Palette（心境彩虹仪表盘）
//
// 五段色采自参考图 media_1788584288348.png，是产品既定的美术方向。
// 集中命名是为了让「哪一档对应哪个绿」在代码里一眼可查，而不是散落成
// 五个 35/255.0 形式的字面量。

enum AppMoodGaugePalette {
    /// 低（心态平稳）#23A057
    static let low = Color(red: 35 / 255, green: 160 / 255, blue: 87 / 255)
    /// 中低 #91CE69
    static let mediumLow = Color(red: 145 / 255, green: 206 / 255, blue: 105 / 255)
    /// 中 #FBBA4D
    static let medium = Color(red: 251 / 255, green: 186 / 255, blue: 77 / 255)
    /// 中高 #EF846A
    static let mediumHigh = Color(red: 239 / 255, green: 132 / 255, blue: 106 / 255)
    /// 高（焦虑）#F11642
    static let high = Color(red: 241 / 255, green: 22 / 255, blue: 66 / 255)

    /// 未达到的档位 #B3B3B8 —— 一律配 opacity 使用
    static let inactive = Color(red: 0.70, green: 0.70, blue: 0.72)
}

// MARK: - Home Palette（首页零散场景色）
//
// 首页还剩下几个「只出现一两次、但确实有含义」的颜色。它们不值得进主色阶，
// 也不该继续以字面量形式漂在视图里。

enum AppHomePalette {
    /// 自由专注闪电 #C67E22 —— 3.14:1（12pt 图标，满足图形 3:1）。
    /// 原 #E09438 只有 2.38:1。
    static let boltOrange = Color(red: 0.776, green: 0.494, blue: 0.133)
    /// 「一般」反思标签 #B38547
    static let neutralTag = Color(red: 0.70, green: 0.52, blue: 0.28)

    /// 双色甜甜圈的非高亮环 #E6DBD1 → #D6CCBF
    static let donutTrackLight = Color(red: 0.90, green: 0.86, blue: 0.82)
    static let donutTrackDeep = Color(red: 0.84, green: 0.80, blue: 0.75)

    /// 数据来源图标：复盘暖橙 #F29959 / 任务冷蓝 #66A6F2 / 推进绿 #59C78C
    static let insightWarm = Color(red: 0.95, green: 0.60, blue: 0.35)
    static let insightCool = Color(red: 0.40, green: 0.65, blue: 0.95)
    static let insightGreen = Color(red: 0.35, green: 0.78, blue: 0.55)

    /// 心境分数变化：变差 #E6594D / 变好 #33A666
    static let deltaWorse = Color(red: 0.90, green: 0.35, blue: 0.30)
    static let deltaBetter = Color(red: 0.20, green: 0.65, blue: 0.40)
}
