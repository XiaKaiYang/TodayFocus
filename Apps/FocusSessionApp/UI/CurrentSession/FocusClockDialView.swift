import AudioToolbox
import SwiftUI

private struct FocusClockArcShape: Shape {
    var startAngle: Angle = .degrees(-90)
    var endAngle: Angle

    var animatableData: Double {
        get { endAngle.degrees }
        set { endAngle = .degrees(newValue) }
    }

    func path(in rect: CGRect) -> Path {
        let span = endAngle.degrees - startAngle.degrees
        guard span > 0.001 else {
            return Path()
        }

        if span >= 359.9 {
            return Path(ellipseIn: rect)
        }

        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2

        path.addArc(
            center: center,
            radius: radius,
            startAngle: startAngle,
            endAngle: endAngle,
            clockwise: false
        )
        return path
    }
}

enum FocusClockDialMath {
    static let dialMinutes = 60
    static let minMinutes = 0
    static let maxMinutes = 60
    static let majorTickMinutes = 5
    static let maxDialProgress = 1 - 0.0001

    static func normalizedValue(for point: CGPoint, in size: CGSize) -> Double {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let dx = point.x - center.x
        let dy = point.y - center.y
        let angle = atan2(dx, -dy)
        let positiveAngle = angle < 0 ? angle + (2 * .pi) : angle
        return positiveAngle / (2 * .pi)
    }

    static func minutes(for normalizedValue: Double) -> Int {
        let clamped = min(max(normalizedValue, 0), maxDialProgress)
        let rawMinutes = clamped * Double(dialMinutes)
        let roundedMinutes = rawMinutes.rounded()
        return min(max(Int(roundedMinutes), minMinutes), maxMinutes)
    }

    static func normalizedValue(forMinutes minutes: Int) -> Double {
        let clampedMinutes = min(max(minutes, minMinutes), maxMinutes)
        if clampedMinutes == maxMinutes {
            return maxDialProgress
        }
        return Double(clampedMinutes) / Double(dialMinutes)
    }

    static func point(
        for normalizedValue: Double,
        in size: CGSize,
        radiusInset: CGFloat = 26
    ) -> CGPoint {
        let wrappedValue = normalizedValue.truncatingRemainder(dividingBy: 1)
        let angle = wrappedValue * (2 * .pi)
        let radius = (min(size.width, size.height) / 2) - radiusInset
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        return CGPoint(
            x: center.x + CGFloat(sin(angle)) * radius,
            y: center.y - CGFloat(cos(angle)) * radius
        )
    }

    static func shouldTriggerFiveMinuteHaptic(from previous: Int, to current: Int) -> Bool {
        guard previous >= 0, previous != current else { return false }
        if current > previous {
            return (previous / majorTickMinutes) < (current / majorTickMinutes)
        } else {
            let step = majorTickMinutes
            let smallestMultipleAtOrAboveCurrent = ((current + step - 1) / step) * step
            return smallestMultipleAtOrAboveCurrent < previous
        }
    }
}

@MainActor
final class ClockDialSoundPlayer {
    static let shared = ClockDialSoundPlayer()

    private(set) var tickSoundID: SystemSoundID = 0
    private(set) var majorTickSoundID: SystemSoundID = 0
    private var isInitialized = false

    private init() {
        preloadSounds()
    }

    func preloadSounds() {
        guard !isInitialized else { return }
        isInitialized = true

        if let tickURL = resolveSoundURL(named: "clock_tick.wav") {
            var sound: SystemSoundID = 0
            if AudioServicesCreateSystemSoundID(tickURL as CFURL, &sound) == noErr {
                tickSoundID = sound
            }
        }

        if let majorURL = resolveSoundURL(named: "clock_tick_major.wav") {
            var sound: SystemSoundID = 0
            if AudioServicesCreateSystemSoundID(majorURL as CFURL, &sound) == noErr {
                majorTickSoundID = sound
            }
        }
    }

    func playTick(isMajor: Bool = false) {
        if !isInitialized {
            preloadSounds()
        }

        if isMajor, majorTickSoundID != 0 {
            AudioServicesPlaySystemSound(majorTickSoundID)
        } else if tickSoundID != 0 {
            AudioServicesPlaySystemSound(tickSoundID)
        } else if majorTickSoundID != 0 {
            AudioServicesPlaySystemSound(majorTickSoundID)
        }
    }

    private func resolveSoundURL(named name: String) -> URL? {
        let baseName = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension

        // 1. Check Bundle.main
        if let bundleURL = Bundle.main.url(forResource: baseName, withExtension: ext) {
            return bundleURL
        }
        if let bundleURL = Bundle.main.url(forResource: name, withExtension: nil) {
            return bundleURL
        }

        // 2. SoundCenter audio file resolution
        if let soundURL = SoundCenter.audioFileURL(named: name) {
            return soundURL
        }

        // 3. Fallback to direct development repository path
        let devAudioPath = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Audio/Session/SoundEffects/\(name)")
            .path
        if FileManager.default.fileExists(atPath: devAudioPath) {
            return URL(fileURLWithPath: devAudioPath)
        }

        return nil
    }

    deinit {
        if tickSoundID != 0 {
            AudioServicesDisposeSystemSoundID(tickSoundID)
        }
        if majorTickSoundID != 0 {
            AudioServicesDisposeSystemSoundID(majorTickSoundID)
        }
    }
}

struct FocusClockDialView: View {
    let progress: Double
    let minutes: Int
    let showsCenterReadout: Bool
    let usesSoftPlatter: Bool
    let hubDiameter: CGFloat
    let handShadowRadius: CGFloat
    let isInteractive: Bool
    let isCountUpMode: Bool
    let enablesTickSound: Bool
    let onToggleMode: (() -> Void)?
    let onChanged: (Double) -> Void

    @State private var dragProgress: Double? = nil
    @State private var lastHapticMinute: Int = -1
    @State private var isDragging: Bool = false
    @State private var hasDraggedRing: Bool = false

    init(
        progress: Double,
        minutes: Int,
        showsCenterReadout: Bool = true,
        usesSoftPlatter: Bool = false,
        hubDiameter: CGFloat = 26,
        handShadowRadius: CGFloat = 6,
        isInteractive: Bool = true,
        isCountUpMode: Bool = false,
        enablesTickSound: Bool = true,
        onToggleMode: (() -> Void)? = nil,
        onChanged: @escaping (Double) -> Void
    ) {
        self.progress = progress
        self.minutes = minutes
        self.showsCenterReadout = showsCenterReadout
        self.usesSoftPlatter = usesSoftPlatter
        self.hubDiameter = hubDiameter
        self.handShadowRadius = handShadowRadius
        self.isInteractive = isInteractive
        self.isCountUpMode = isCountUpMode
        self.enablesTickSound = enablesTickSound
        self.onToggleMode = onToggleMode
        self.onChanged = onChanged
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let minDim = min(size.width, size.height)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)

            let effectiveProgress: Double = isCountUpMode ? 0 : (dragProgress ?? min(max(progress, 0), FocusClockDialMath.maxDialProgress))
            let activeMinutes = isCountUpMode ? 0 : (dragProgress != nil ? FocusClockDialMath.minutes(for: dragProgress!) : minutes)
            let isZeroState = activeMinutes == 0 && !isCountUpMode

            // Geometry proportions matching refined clay aesthetic
            let trackCenterRadius = minDim * 0.355
            let trackDiameter = trackCenterRadius * 2
            let trackWidth = minDim * 0.165
            let outerRimDiameter = (trackCenterRadius + (trackWidth / 2)) * 2
            let centerDiscDiameter = max(50, (trackCenterRadius - (trackWidth / 2)) * 2 - 2)
            let centerDiscRadius = centerDiscDiameter / 2

            let startDeg: Double = -90.0
            let sweepDegrees = effectiveProgress * 360.0
            let endDeg = startDeg + sweepDegrees

            // Knob position at current angle on track
            let thumbAngleRad = endDeg * .pi / 180.0

            ZStack {
                // 1. Optional subtle ambient background plate
                if usesSoftPlatter {
                    Circle()
                        .fill(AppSurfaceTheme.porcelainWhite.opacity(0.85))
                        .frame(width: minDim * 0.98, height: minDim * 0.98)
                        .overlay(
                            Circle()
                                .stroke(Color.black.opacity(0.03), lineWidth: 1)
                        )
                }

                // 2. Outermost fine radial tick marks (60 minute markers in warm tone)
                dialTicks(in: size, minDim: minDim, isZeroState: isZeroState)

                // 3. Warm Ceramic Ambient Glow Ring (Base track in oat/sand)
                ambientGlowRing(trackDiameter: trackDiameter, trackWidth: trackWidth)

                // 4. Active Progress Arc (Terracotta Sunset gradient)
                if !isZeroState && sweepDegrees > 0.5 && !isCountUpMode {
                    activeProgressArc(
                        trackDiameter: trackDiameter,
                        trackWidth: trackWidth,
                        outerRimDiameter: outerRimDiameter,
                        startDeg: startDeg,
                        endDeg: endDeg
                    )
                }

                // 5. Central Elevated White Disc (Floating card with readout & tap to switch mode)
                centerElevatedDisc(
                    diameter: centerDiscDiameter,
                    activeMinutes: activeMinutes,
                    isZeroState: isZeroState
                )
                .contentShape(Circle())
                .onTapGesture {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                        onToggleMode?()
                    }
                }

                // 6. Tactile Knob Thumb (Constrained strictly to the track ring, hidden in count-up mode)
                if !isCountUpMode {
                    knobThumb(
                        minDim: minDim,
                        radius: trackCenterRadius,
                        angleRad: thumbAngleRad,
                        isZeroState: isZeroState,
                        isDragging: isDragging
                    )
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.32, dampingFraction: 0.8), value: isCountUpMode)
            .frame(width: size.width, height: size.height)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { gesture in
                        guard isInteractive, !isCountUpMode else { return }

                        let dx = gesture.location.x - center.x
                        let dy = gesture.location.y - center.y
                        let distance = hypot(dx, dy)

                        // Strictly constrain knob rotation to the circular ring!
                        // Touches inside the center disc are completely ignored so the knob never cuts across the center.
                        guard distance >= centerDiscRadius else {
                            return
                        }

                        hasDraggedRing = true
                        isDragging = true
                        if lastHapticMinute < 0 {
                            lastHapticMinute = activeMinutes
                        }

                        let rawNorm = FocusClockDialMath.normalizedValue(
                            for: gesture.location,
                            in: size
                        )
                        let currentMins = FocusClockDialMath.minutes(for: rawNorm)
                        let snappedNorm = FocusClockDialMath.normalizedValue(forMinutes: currentMins)

                        if currentMins != lastHapticMinute {
                            let previousMinute = lastHapticMinute
                            lastHapticMinute = currentMins

                            let isMajor = FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: previousMinute, to: currentMins)

                            #if os(macOS)
                            // 5 分钟为一个机械震颤刻度，避免刻度震颤过于密集
                            if isMajor {
                                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
                            }
                            #endif

                            if enablesTickSound {
                                ClockDialSoundPlayer.shared.playTick(isMajor: isMajor)
                            }

                            onChanged(snappedNorm)
                        }

                        // Silky spring-snapping to the discrete tick mark
                        withAnimation(.spring(response: 0.12, dampingFraction: 0.82)) {
                            dragProgress = snappedNorm
                        }
                    }
                    .onEnded { gesture in
                        defer {
                            withAnimation(.spring(response: 0.22, dampingFraction: 0.78)) {
                                dragProgress = nil
                                isDragging = false
                                hasDraggedRing = false
                                lastHapticMinute = -1
                            }
                        }

                        guard isInteractive, !isCountUpMode, hasDraggedRing else { return }

                        let finalNorm = FocusClockDialMath.normalizedValue(
                            for: gesture.location,
                            in: size
                        )
                        let finalMins = FocusClockDialMath.minutes(for: finalNorm)
                        let finalSnappedNorm = FocusClockDialMath.normalizedValue(forMinutes: finalMins)
                        onChanged(finalSnappedNorm)
                    }
            )
        }
    }

    // MARK: - Layer 2: Radial Tick Marks (Warm Bronze Charcoal)

    private func dialTicks(in size: CGSize, minDim: CGFloat, isZeroState: Bool) -> some View {
        let tickRadius = (minDim / 2) - 4

        return ZStack {
            ForEach(0..<FocusClockDialMath.dialMinutes, id: \.self) { index in
                let isMajor = index.isMultiple(of: FocusClockDialMath.majorTickMinutes)
                Capsule(style: .continuous)
                    .fill(
                        isMajor
                            ? AppDialPalette.tick.opacity(isZeroState ? 0.20 : 0.38)
                            : AppDialPalette.tick.opacity(isZeroState ? 0.08 : 0.16)
                    )
                    .frame(width: isMajor ? 1.6 : 1.0, height: isMajor ? 6.5 : 4.0)
                    .offset(y: -tickRadius)
                    .rotationEffect(.degrees(Double(index) * 6))
            }
        }
    }

    // MARK: - Layer 3: Warm Ceramic Sand Ambient Glow Ring

    private func ambientGlowRing(trackDiameter: CGFloat, trackWidth: CGFloat) -> some View {
        let warmSandGradient = AngularGradient(
            gradient: Gradient(colors: [
                AppDialPalette.rimSand, // Soft sand
                AppDialPalette.rimPeach, // Warm peach tint
                AppDialPalette.rimOat, // Warm oat tint
                AppDialPalette.rimPeach, // Warm peach tint
                AppDialPalette.rimSand  // Soft sand
            ]),
            center: .center,
            startAngle: .degrees(-90),
            endAngle: .degrees(270)
        )

        return ZStack {
            // Soft warm diffuse aura
            Circle()
                .stroke(
                    AppDialPalette.aura.opacity(0.18),
                    lineWidth: trackWidth + 6
                )
                .frame(width: trackDiameter, height: trackDiameter)
                .blur(radius: 6)

            // Base ceramic sand track
            Circle()
                .stroke(warmSandGradient, lineWidth: trackWidth)
                .frame(width: trackDiameter, height: trackDiameter)
                .overlay(
                    Circle()
                        .stroke(Color.black.opacity(0.04), lineWidth: 0.5)
                        .frame(width: trackDiameter + trackWidth, height: trackDiameter + trackWidth)
                )
        }
    }

    // MARK: - Layer 4: Active Progress Arc (Terracotta Sunset Gradient)

    private func activeProgressArc(
        trackDiameter: CGFloat,
        trackWidth: CGFloat,
        outerRimDiameter: CGFloat,
        startDeg: Double,
        endDeg: Double
    ) -> some View {
        let arcGradient = AngularGradient(
            gradient: Gradient(colors: [
                AppDialPalette.ringAmber, // Warm sunrise golden amber (#FFB74D)
                AppDialPalette.ringPeach, // Vibrant peach coral (#FF7043)
                AppDialPalette.ringCoral, // Signature terracotta coral (#EF5350)
                AppDialPalette.ringTerracotta  // Rich deep terracotta (#D32F2F)
            ]),
            center: .center,
            startAngle: .degrees(startDeg),
            endAngle: .degrees(max(endDeg, startDeg + 1))
        )

        return ZStack {
            // 1. Main dynamic gradient arc band
            FocusClockArcShape(startAngle: .degrees(startDeg), endAngle: .degrees(endDeg))
                .stroke(
                    arcGradient,
                    style: StrokeStyle(lineWidth: trackWidth, lineCap: .butt)
                )
                .frame(width: trackDiameter, height: trackDiameter)

            // 2. High-intensity warm coral outer rim highlight with rounded cap
            FocusClockArcShape(startAngle: .degrees(startDeg), endAngle: .degrees(endDeg))
                .stroke(
                    LinearGradient(
                        colors: [
                            AppDialPalette.rimHighlight,
                            AppSessionPalette.alertLight
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                )
                .frame(width: outerRimDiameter, height: outerRimDiameter)
                .shadow(color: AppSessionPalette.alertLight.opacity(0.35), radius: 4)
        }
    }

    // MARK: - Layer 5: Central Elevated Disc (Clickable to switch count-up mode)

    private func centerElevatedDisc(
        diameter: CGFloat,
        activeMinutes: Int,
        isZeroState: Bool
    ) -> some View {
        Circle()
            .fill(Color.white)
            .frame(width: diameter, height: diameter)
            .overlay(
                Circle()
                    .stroke(AppDialPalette.discStroke, lineWidth: 1)
            )
            .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.18), radius: 10, x: 0, y: 5)
            .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
            .shadow(color: AppSurfaceTheme.lightShadow.opacity(0.85), radius: 4, x: -2, y: -2)
            .overlay {
                if showsCenterReadout {
                    VStack(spacing: 2) {
                        if isCountUpMode {
                            Text("00:00")
                                .font(.system(size: diameter * 0.28, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(AppSessionPalette.alertLight)

                            HStack(spacing: 2) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 8, weight: .bold))
                                Text("正计时")
                                    .font(.system(size: max(8, diameter * 0.09), weight: .bold, design: .rounded))
                            }
                            .tracking(1.0)
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                        } else {
                            Text("\(activeMinutes)")
                                .font(.system(size: diameter * 0.36, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .foregroundStyle(AppSurfaceTheme.primaryText.opacity(isZeroState ? 0.45 : 0.95))

                            HStack(spacing: 2) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 6, weight: .semibold))
                                Text("MINUTES")
                                    .font(.system(size: max(8, diameter * 0.095), weight: .bold, design: .rounded))
                            }
                            .tracking(1.5)
                            .foregroundStyle(AppSurfaceTheme.secondaryText.opacity(isZeroState ? 0.50 : 0.85))
                        }
                    }
                }
            }
            .contentShape(Circle())
            .help(isCountUpMode ? "点击切换为倒计时" : "点击切换为正计时")
    }

    // MARK: - Layer 6: Tactile Knob Thumb (Warm Terracotta Coral)

    private func knobThumb(
        minDim: CGFloat,
        radius: CGFloat,
        angleRad: Double,
        isZeroState: Bool,
        isDragging: Bool
    ) -> some View {
        let knobDiameter = max(20, minDim * (isDragging ? 0.106 : 0.095))
        let dotDiameter = max(8, minDim * (isDragging ? 0.044 : 0.038))
        let offsetX = CGFloat(cos(angleRad)) * radius
        let offsetY = CGFloat(sin(angleRad)) * radius

        return ZStack {
            // White circular disc with tactile rim & shadow
            Circle()
                .fill(Color.white)
                .frame(width: knobDiameter, height: knobDiameter)
                .overlay(
                    Circle()
                        .stroke(Color.black.opacity(isDragging ? 0.12 : 0.08), lineWidth: 1)
                )
                .shadow(
                    color: Color.black.opacity(isDragging ? 0.22 : 0.16),
                    radius: isDragging ? 5 : 3,
                    x: 0,
                    y: isDragging ? 2.5 : 1.5
                )

            // Inner solid terracotta coral dot
            Circle()
                .fill(
                    isZeroState
                        ? Color.gray.opacity(0.35)
                        : AppSessionPalette.alertLight
                )
                .frame(width: dotDiameter, height: dotDiameter)
                .shadow(
                    color: isZeroState ? Color.clear : AppSessionPalette.alertLight.opacity(isDragging ? 0.45 : 0.35),
                    radius: isDragging ? 3 : 2,
                    y: 1
                )
        }
        .offset(x: offsetX, y: offsetY)
        .animation(.spring(response: 0.18, dampingFraction: 0.75), value: isDragging)
    }
}
