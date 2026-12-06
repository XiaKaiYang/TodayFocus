import SwiftUI
import FocusSessionCore
#if os(macOS)
import CoreGraphics
#endif

// MARK: - Day Time Period Definition (Matching 24-Hour Dial & Time Track)

enum DayTimePeriod: String, CaseIterable, Identifiable {
    case dawn = "凌晨"
    case morning = "早上"
    case afternoon = "下午"
    case evening = "晚上"

    var id: String { rawValue }

    var timeRangeLabel: String {
        switch self {
        case .dawn: return "00-06"
        case .morning: return "06-12"
        case .afternoon: return "12-18"
        case .evening: return "18-24"
        }
    }

    var startMinute: Int {
        switch self {
        case .dawn: return 0
        case .morning: return 6 * 60
        case .afternoon: return 12 * 60
        case .evening: return 18 * 60
        }
    }

    var endMinute: Int {
        switch self {
        case .dawn: return 6 * 60
        case .morning: return 12 * 60
        case .afternoon: return 18 * 60
        case .evening: return 24 * 60
        }
    }

    var color: Color {
        switch self {
        case .dawn:
            return AppSessionPalette.info
        case .morning:
            return AppSessionPalette.goldLight
        case .afternoon:
            return AppSurfaceTheme.coralClay
        case .evening:
            return AppSessionPalette.periodEvening
        }
    }

    static func period(for minute: Int) -> DayTimePeriod {
        let clamped = max(0, min(1439, minute))
        if clamped < 6 * 60 {
            return .dawn
        } else if clamped < 12 * 60 {
            return .morning
        } else if clamped < 18 * 60 {
            return .afternoon
        } else {
            return .evening
        }
    }
}

// MARK: - 24-Hour Circular Arc Shape

struct FocusClock24ArcShape: Shape {
    var startAngle: Angle
    var endAngle: Angle

    func path(in rect: CGRect) -> Path {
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

// MARK: - Dial Outer Radial Ticks Shape

struct DialTicksSegmentShape: Shape {
    static let cardinalMinutes: [Int] = [0, 360, 720, 1080]
    static let hourMinutes: [Int] = stride(from: 60, to: 1440, by: 60).filter { $0 % 360 != 0 }
    static let halfHourMinutes: [Int] = Array(stride(from: 30, to: 1440, by: 60))
    static let minorMinutes: [Int] = stride(from: 10, to: 1440, by: 10).filter { $0 % 30 != 0 }

    let minutes: [Int]
    let innerRadius: CGFloat
    let length: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        for min in minutes {
            let normalized = Double(min) / 1440.0
            let degrees = normalized * 360.0 - 90.0
            let rad = degrees * .pi / 180.0
            let cosRad = CGFloat(cos(rad))
            let sinRad = CGFloat(sin(rad))

            let p1 = CGPoint(
                x: center.x + innerRadius * cosRad,
                y: center.y + innerRadius * sinRad
            )
            let p2 = CGPoint(
                x: center.x + (innerRadius + length) * cosRad,
                y: center.y + (innerRadius + length) * sinRad
            )
            path.move(to: p1)
            path.addLine(to: p2)
        }
        return path
    }
}

// MARK: - Main CurrentSessionView

struct CurrentSessionView: View {
    @ObservedObject private var viewModel: CurrentSessionViewModel
    @ObservedObject private var preferencesStore: AppPreferencesStore
    @State private var selectedDate = Date()
    @State private var showMoreActions = false
    @State private var showCreateTaskSheet = false
    @State private var newQuickTaskTitle = ""
    @State private var newQuickTaskMinutes = 25
    @State private var newQuickTaskIsCountUp = false
    @State private var now = Date()
    @State private var showWhiteNoisePopover = false
    @State private var showWhiteNoisePreparationPopover = false
    @State private var isDraggingInnerDial = false
    @State private var lastHapticMinute: Int = -1
    @State private var isOrbitalExpanded: Bool = true
    @State private var hoveredTaskID: CurrentSessionTaskSelection.SelectionID? = nil
    @State private var isGloballyEnlarged = false
    private var isFullscreenActive: Bool {
        viewModel.isFullscreen || isGloballyEnlarged
    }
    private static let clockTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private let calendar = AppTimeConfiguration.beijingCalendar
    private let lightTextColor = AppSurfaceTheme.porcelainWhite
    private let lightSubtextColor = AppSessionPalette.nightText

    init(
        viewModel: CurrentSessionViewModel = CurrentSessionViewModel(),
        preferencesStore: AppPreferencesStore = AppPreferencesStore()
    ) {
        self.viewModel = viewModel
        self.preferencesStore = preferencesStore
    }

    var body: some View {
        GeometryReader { geometry in
            let widthTier = AppResponsiveWidthTier.detail(for: geometry.size.width)
            let layout = CurrentSessionLayoutMetrics.make(
                widthTier: widthTier,
                isCompactHeight: geometry.size.height < 820,
                phase: viewModel.sessionState.phase
            )
            let scene = CurrentSessionSceneConfiguration.make(phase: viewModel.sessionState.phase)

            ZStack {
                AppCanvasBackground(isDimmed: isFocusActive)

                contentContainer(
                    layout: layout,
                    scene: scene,
                    availableWidth: geometry.size.width,
                    availableHeight: geometry.size.height
                )
                .padding(20)

                if viewModel.showReflectionComposer {
                    reflectionComposerOverlay(
                        layout: layout,
                        availableWidth: geometry.size.width
                    )
                }
            }
            .animation(.easeInOut(duration: 0.28), value: isResting)
            .animation(.easeInOut(duration: 0.35), value: isFocusActive)
            .onReceive(Self.clockTimer) { tick in
                now = tick
                viewModel.handleTimelineTick(at: tick)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { _ in
                withAnimation(.easeInOut(duration: 0.28)) {
                    isGloballyEnlarged = true
                    viewModel.syncFullscreenState(isWindowFullScreen: true)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { _ in
                withAnimation(.easeInOut(duration: 0.28)) {
                    isGloballyEnlarged = false
                    viewModel.syncFullscreenState(isWindowFullScreen: false)
                }
            }
            .onAppear {
                now = Date()
                viewModel.reloadData()
            }
        }
    }

    // MARK: - Single Unified Card Container

    @ViewBuilder
    private func contentContainer(
        layout: CurrentSessionLayoutMetrics,
        scene: CurrentSessionSceneConfiguration,
        availableWidth: CGFloat,
        availableHeight: CGFloat
    ) -> some View {
        if isFullscreenActive {
            fullscreenFocusView(
                layout: layout,
                availableWidth: availableWidth,
                availableHeight: availableHeight
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(isFocusActive ? AnyView(fullscreenRuntimeBackground) : AnyView(fullscreenIdleBackground))
        } else {
            let isCompact = availableHeight < 780
            let cardWidth = min(960, availableWidth - 40)

            ScrollView(showsIndicators: false) {
                VStack(spacing: isCompact ? 10 : 14) {
                    // 1. Unified Card Top Header Bar
                    cardHeaderBar(layout: layout, isCompact: isCompact)

                    // 1.5 备考记忆与艾宾浩斯唤醒横幅
                    ExamMemoryRecallBanner(currentTaskTitle: viewModel.selectedTaskTitle)

                    // 2. Enlarged 24-Hour Focus Clock Dial with Turnable Inner Platter
                    twentyFourHourFocusDial(layout: layout, availableHeight: availableHeight, isCompact: isCompact)

                    if isFocusActive {
                        // 3. 正在专注/暂停时：同时展示时间轨迹栏（呈现专注与暂停斜线缎带）与专注随手记
                        dayTimeTrackBarView(isCompact: isCompact)
                        focusNotesEditorBox(layout: layout, isCompact: isCompact)
                    } else {
                        // 3. Time Track Display Bar (时间轨迹展示栏 - 一天视图)
                        dayTimeTrackBarView(isCompact: isCompact)

                        // 4. Bottom 4 Stats Grid (⏱ 专注总时长, 🎯 专注时段, 🔥 专注效率, 📈 最长时段)
                        bottomFocusStatsGrid(isCompact: isCompact)
                    }

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.horizontal, isCompact ? 16 : 24)
                .padding(.vertical, isCompact ? 12 : 16)
            }
            .frame(width: cardWidth)
            .background(isFocusActive ? AnyView(runtimeCardBackground) : AnyView(warmCardBackground))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Card Surface Backgrounds

    private var warmCardBackground: some View {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
            .fill(
                LinearGradient(
                    colors: isResting
                        ? [
                            AppRestPalette.surfaceLight,
                            AppRestPalette.surfaceDeep
                        ]
                        : [
                            AppSurfaceTheme.porcelainWhite,
                            AppSurfaceTheme.porcelainWhite
                        ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                if isResting {
                    // 休息时仅专注卡片呈现变色效果，导航栏及外部画布保持原样
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(AppRestPalette.overlay.opacity(0.12))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(
                        isResting
                            ? AppRestPalette.border.opacity(0.50)
                            : AppSessionPalette.border.opacity(0.40),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: AppSessionPalette.warmShadow.opacity(0.08),
                radius: 18,
                y: 8
            )
    }

    private var runtimeCardBackground: some View {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
            .fill(
                LinearGradient(
                    colors: isBreakPhase
                        ? [
                            AppSessionPalette.nightBrownTop,
                            AppSessionPalette.nightBrown
                        ]
                        : [
                            AppSessionPalette.nightGreenTop,
                            AppSessionPalette.nightGreen
                        ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: isBreakPhase
                                ? [
                                    AppSessionPalette.nightBrownEdge.opacity(0.35),
                                    AppSessionPalette.nightBrownEdgeDeep.opacity(0.15)
                                ]
                                : [
                                    AppSessionPalette.nightGreenEdge.opacity(0.40),
                                    AppSessionPalette.nightGreenEdgeDeep.opacity(0.18)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: isBreakPhase
                    ? AppSessionPalette.nightBrown.opacity(0.30)
                    : Color.black.opacity(0.50),
                radius: 28,
                y: 12
            )
    }

    // MARK: - Card Top Header Bar (No Zoom Button per Item 6)

    private func cardHeaderBar(layout: CurrentSessionLayoutMetrics, isCompact: Bool) -> some View {
        HStack(alignment: .center, spacing: 12) {
            // Left: Date Switcher Pill [ < 2026-09-06 📅 今天 > ]
            HStack(spacing: 4) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedDate = calendar.date(byAdding: .day, value: -1, to: selectedDate) ?? selectedDate
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(isFocusActive ? lightSubtextColor : AppSurfaceTheme.secondaryText)
                        .frame(width: 22, height: 22)
                        .background(isFocusActive ? Color.white.opacity(0.08) : Color.black.opacity(0.04))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedDate = Date()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(formatDatePill(selectedDate))
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                        Image(systemName: "calendar")
                            .font(.system(size: 11, weight: .medium))
                        if calendar.isDateInToday(selectedDate) {
                            Text("今天")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(lightTextColor)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(AppSessionPalette.alert)
                                .clipShape(Capsule())
                        }
                    }
                    .foregroundStyle(isFocusActive ? lightTextColor : AppSurfaceTheme.primaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(isFocusActive ? Color.white.opacity(0.10) : Color.white.opacity(0.60))
                    .clipShape(Capsule())
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)
                .help(calendar.isDateInToday(selectedDate) ? "今日视图" : "点击回到今天")

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedDate = calendar.date(byAdding: .day, value: 1, to: selectedDate) ?? selectedDate
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(isFocusActive ? lightSubtextColor : AppSurfaceTheme.secondaryText)
                        .frame(width: 22, height: 22)
                        .background(isFocusActive ? Color.white.opacity(0.08) : Color.black.opacity(0.04))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: 215, alignment: .leading)
            .layoutPriority(2)

            Spacer(minLength: 8)

            // Center: Header Title ("你想专注点什么？\n选一个，开启高效心流")
            dialHeaderTitleView(isCompact: isCompact)
                .layoutPriority(1)

            Spacer(minLength: 8)

            // Right: Break Button + White Noise
            HStack(spacing: 8) {
                // Break Mode Button: "休息" / "休息中"
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        if viewModel.durationMinutes == 5 && viewModel.intention == "休息" {
                            viewModel.intention = ""
                            viewModel.setDurationMinutes(preferencesStore.preferences.defaultFocusDurationMinutes)
                        } else {
                            viewModel.intention = "休息"
                            viewModel.setDurationMinutes(5)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(isResting ? "休息中" : "休息")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                    }
                    .foregroundStyle(isResting ? AppRestPalette.text : (isFocusActive ? lightSubtextColor : AppSurfaceTheme.secondaryText))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(isResting ? AppRestPalette.capsuleFill.opacity(0.35) : (isFocusActive ? Color.white.opacity(0.08) : Color.black.opacity(0.04)))
                            .overlay(
                                Capsule()
                                    .stroke(isResting ? AppRestPalette.capsuleBorder.opacity(0.45) : Color.clear, lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
                .help(isResting ? "退出休息状态" : "小憩一会儿（切换为休息模式）")

                // White Noise Popover Button
                Button {
                    if isFocusActive {
                        showWhiteNoisePopover.toggle()
                    } else {
                        showWhiteNoisePreparationPopover.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: preferencesStore.preferences.backgroundSoundEnabled ? "waveform" : "speaker.slash")
                            .font(.system(size: 11, weight: .semibold))
                        Text(currentWhiteNoiseTitle)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                    }
                    .foregroundStyle(preferencesStore.preferences.backgroundSoundEnabled ? (isFocusActive ? AppSurfaceTheme.porcelainWhite : AppSurfaceTheme.primaryText) : (isFocusActive ? lightSubtextColor.opacity(0.75) : AppSurfaceTheme.secondaryText))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(isFocusActive ? Color.white.opacity(0.10) : Color.black.opacity(0.04))
                            .overlay(
                                Capsule()
                                    .stroke(isFocusActive ? Color.white.opacity(0.15) : Color.black.opacity(0.06), lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
                .help("选择白噪音与调节音量")
                .popover(isPresented: $showWhiteNoisePreparationPopover, arrowEdge: .bottom) {
                    whiteNoisePopoverContent
                }
                .popover(isPresented: $showWhiteNoisePopover, arrowEdge: .bottom) {
                    whiteNoisePopoverContent
                }

                aiSupervisionBadge

                // Global Fullscreen Button: "放大" / "还原"
                Button {
                    withAnimation(.easeInOut(duration: 0.28)) {
                        viewModel.toggleFullscreen()
                        isGloballyEnlarged = viewModel.isFullscreen
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isFullscreenActive ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 11, weight: .semibold))
                        Text(isFullscreenActive ? "还原" : "放大")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                    }
                    .foregroundStyle(isFocusActive ? lightSubtextColor : AppSurfaceTheme.secondaryText)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(isFocusActive ? Color.white.opacity(0.10) : Color.black.opacity(0.04))
                            .overlay(
                                Capsule()
                                    .stroke(isFocusActive ? Color.white.opacity(0.15) : Color.black.opacity(0.06), lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
                .help(isFullscreenActive ? "退出全屏 (ESC)" : "全屏沉浸专注")
            }
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: 215, alignment: .trailing)
            .layoutPriority(2)
        }
        .frame(height: 48)
    }

    @ViewBuilder
    private var aiSupervisionBadge: some View {
        if preferencesStore.preferences.aiVisionEnabled && isFocusActive {
            #if os(macOS)
            let hasPermission = CGPreflightScreenCaptureAccess()
            #else
            let hasPermission = false
            #endif

            if !hasPermission {
                Button {
                    #if os(macOS)
                    _ = CGRequestScreenCaptureAccess()
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                        NSWorkspace.shared.open(url)
                    }
                    #endif
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.orange)
                        Text("未授权录屏")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                    }
                    .foregroundStyle(Color.orange)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(Color.orange.opacity(0.18))
                    )
                    .overlay(
                        Capsule()
                            .stroke(Color.orange.opacity(0.60), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .help("未授权录屏：点击弹出系统录屏授权弹窗并打开系统设置")
            } else {
                let isDistracted: Bool = (viewModel.aiDistractionNotice != nil)
                let dotColor: Color = isDistracted ? Color.orange : AppSessionPalette.success
                let badgeNotice: String = viewModel.aiDistractionNotice ?? "多模态视觉模型正在定时研判屏幕专注状态"
                let badgeLabel: String = isDistracted ? "专注偏离" : "AI 正在守护"
                let textColor: Color = isFocusActive ? AppSurfaceTheme.porcelainWhite : AppSurfaceTheme.primaryText
                let bgFill: Color = isDistracted ? Color.orange.opacity(0.25) : (isFocusActive ? Color.white.opacity(0.10) : Color.black.opacity(0.04))
                let strokeColor: Color = isDistracted ? Color.orange.opacity(0.70) : (isFocusActive ? Color.white.opacity(0.15) : Color.black.opacity(0.06))

                Button {
                    if isDistracted {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            viewModel.showLatestDistractionVerdict()
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(dotColor)
                            .frame(width: 7, height: 7)
                        Text(badgeLabel)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                    }
                    .foregroundStyle(textColor)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(bgFill)
                    )
                    .overlay(
                        Capsule()
                            .stroke(strokeColor, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .help(badgeNotice)
            }
        }
    }

    // MARK: - Enlarged 24-Hour Circular Focus Dial (Item 1, 2, 4, 5)

    private func orbitalAnchor(for index: Int, total: Int) -> Double {
        switch total {
        case 1:
            return 68.0 // Top-Right (~4:30 in 24h)
        case 2:
            // Symmetrical balance: Slot 0 on Top-Right, Slot 1 on Top-Left
            return index == 0 ? 68.0 : 295.0
        case 3:
            return [68.0, 295.0, 122.0][index]
        case 4:
            return [68.0, 122.0, 295.0, 245.0][index]
        case 5:
            return [68.0, 122.0, 295.0, 245.0, 160.0][index]
        default:
            let anchors = [68.0, 122.0, 295.0, 245.0, 160.0, 325.0]
            if index < anchors.count {
                return anchors[index]
            }
            return 68.0 + Double(index * 45)
        }
    }

    private func twentyFourHourFocusDial(
        layout: CurrentSessionLayoutMetrics,
        availableHeight: CGFloat,
        isCompact: Bool
    ) -> some View {
        let dialDimension: CGFloat = isCompact ? 300 : 330

        return VStack(spacing: 8) {
            // Central Clock Dial + Orbital Task Orbit
            ZStack {
                // Dotted Orbital Ring
                if !isFocusActive && !isBreakPhase {
                    dialDottedOrbitRing(dialDimension: dialDimension)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }

                // 24-Hour Circular Dial
                ZStack {
                    dialOuterTickRing(dialDimension: dialDimension)
                    dialBaseRing(dialDimension: dialDimension)
                    dialQuadrantTracks(dialDimension: dialDimension)
                    dialHourNumberLabels(dialDimension: dialDimension)
                    quadrantLabelView(dialDimension: dialDimension)
                    dialSessionArcs(dialDimension: dialDimension)
                    dialActiveSessionArc(dialDimension: dialDimension)
                    dialNeedleView(dialDimension: dialDimension)

                    // Turnable Inner Platter & Controls
                    turnableInnerDialPlatter(dialDimension: dialDimension, layout: layout)
                }
                .frame(width: dialDimension + 140, height: dialDimension + 120)

                // Orbital Floating Task Cards + Add Button
                if !isFocusActive && !isBreakPhase {
                    orbitalTaskCardsView(dialDimension: dialDimension, isCompact: isCompact)
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                }
            }
            .frame(width: dialDimension + 380, height: dialDimension + 120)
        }
    }

    // MARK: - Fullscreen Focus View: 时钟 + 记录（如果时钟正在专注走动）

    private func fullscreenFocusView(
        layout: CurrentSessionLayoutMetrics,
        availableWidth: CGFloat,
        availableHeight: CGFloat
    ) -> some View {
        VStack(spacing: 0) {
            // Fullscreen Top Bar with exit & controls
            fullscreenTopBar

            if isFocusActive {
                // 正在专注与走动：全屏呈现【时钟】和【记录】
                fullscreenActiveFocusContent(
                    layout: layout,
                    availableWidth: availableWidth,
                    availableHeight: max(300, availableHeight - 64)
                )
            } else {
                // 空闲或准备阶段：全屏呈现完整 24 小时时钟与任务选择
                fullscreenIdleDialContent(
                    layout: layout,
                    availableWidth: availableWidth,
                    availableHeight: max(300, availableHeight - 64)
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onExitCommand {
            withAnimation(.easeInOut(duration: 0.28)) {
                viewModel.exitFullscreen()
                isGloballyEnlarged = false
            }
        }
        .transition(.opacity)
    }

    private var fullscreenTopBar: some View {
        HStack(alignment: .center, spacing: 12) {
            if isFocusActive {
                HStack(spacing: 8) {
                    Circle()
                        .fill(viewModel.sessionState.phase == .focusPaused ? AppSessionPalette.goldLight : AppSessionPalette.success)
                        .frame(width: 8, height: 8)
                        .shadow(color: (viewModel.sessionState.phase == .focusPaused ? AppSessionPalette.goldLight : AppSessionPalette.success).opacity(0.8), radius: 4)

                    Text(viewModel.sessionState.phase == .focusPaused ? "已暂停" : "正在专注")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(lightTextColor)

                    Text("·")
                        .foregroundStyle(lightSubtextColor.opacity(0.60))

                    Text(viewModel.intention.isEmpty ? "保持心流状态" : viewModel.intention)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(lightSubtextColor)
                        .lineLimit(1)
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "clock.badge.checkmark.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AppSurfaceTheme.coralClay)

                    Text("全屏专注")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                }
            }

            Spacer()

            // White Noise button
            Button {
                if isFocusActive {
                    showWhiteNoisePopover.toggle()
                } else {
                    showWhiteNoisePreparationPopover.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: preferencesStore.preferences.backgroundSoundEnabled ? "headphones" : "speaker.slash.fill")
                        .font(.system(size: 11, weight: .semibold))
                    Text(currentWhiteNoiseTitle)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                }
                .foregroundStyle(isFocusActive ? lightSubtextColor : AppSurfaceTheme.secondaryText)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(isFocusActive ? Color.white.opacity(0.10) : Color.black.opacity(0.04))
                        .overlay(
                            Capsule()
                                .stroke(isFocusActive ? Color.white.opacity(0.15) : Color.black.opacity(0.06), lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)
            .help("选择白噪音与调节音量")
            .popover(isPresented: $showWhiteNoisePreparationPopover, arrowEdge: .bottom) {
                whiteNoisePopoverContent
            }
            .popover(isPresented: $showWhiteNoisePopover, arrowEdge: .bottom) {
                whiteNoisePopoverContent
            }

            // Exit Fullscreen / 还原 Button
            Button {
                withAnimation(.easeInOut(duration: 0.28)) {
                    viewModel.exitFullscreen()
                    isGloballyEnlarged = false
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 11, weight: .semibold))
                    Text("还原")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                }
                .foregroundStyle(isFocusActive ? lightSubtextColor : AppSurfaceTheme.secondaryText)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(isFocusActive ? Color.white.opacity(0.12) : Color.black.opacity(0.06))
                        .overlay(
                            Capsule()
                                .stroke(isFocusActive ? Color.white.opacity(0.20) : Color.black.opacity(0.10), lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)
            .help("退出全屏 (ESC)")
        }
        .padding(.horizontal, 28)
        .padding(.top, 14)
        .padding(.bottom, 6)
        .frame(height: 52)
    }

    private func fullscreenActiveFocusContent(
        layout: CurrentSessionLayoutMetrics,
        availableWidth: CGFloat,
        availableHeight: CGFloat
    ) -> some View {
        let isWide = availableWidth >= 960
        let dialDimension: CGFloat = isWide
            ? min(availableWidth * 0.35, availableHeight - 160, 360)
            : min(availableWidth - 140, 320)

        return Group {
            if isWide {
                HStack(alignment: .center, spacing: 32) {
                    Spacer(minLength: 16)

                    // 左侧：24小时时钟
                    VStack(spacing: 12) {
                        Spacer(minLength: 0)

                        ZStack {
                            dialOuterTickRing(dialDimension: dialDimension)
                            dialBaseRing(dialDimension: dialDimension)
                            dialQuadrantTracks(dialDimension: dialDimension)
                            dialHourNumberLabels(dialDimension: dialDimension)
                            quadrantLabelView(dialDimension: dialDimension)
                            dialSessionArcs(dialDimension: dialDimension)
                            dialActiveSessionArc(dialDimension: dialDimension)
                            dialNeedleView(dialDimension: dialDimension)

                            turnableInnerDialPlatter(dialDimension: dialDimension, layout: layout)
                        }
                        .frame(width: dialDimension + 140, height: dialDimension + 120)

                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: availableWidth * 0.48)

                    // 右侧：记录（专注随手记）
                    fullscreenNotesRecordPanel(height: min(availableHeight - 40, 560))
                        .frame(maxWidth: 680)

                    Spacer(minLength: 16)
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {
                        ZStack {
                            dialOuterTickRing(dialDimension: dialDimension)
                            dialBaseRing(dialDimension: dialDimension)
                            dialQuadrantTracks(dialDimension: dialDimension)
                            dialHourNumberLabels(dialDimension: dialDimension)
                            quadrantLabelView(dialDimension: dialDimension)
                            dialSessionArcs(dialDimension: dialDimension)
                            dialActiveSessionArc(dialDimension: dialDimension)
                            dialNeedleView(dialDimension: dialDimension)

                            turnableInnerDialPlatter(dialDimension: dialDimension, layout: layout)
                        }
                        .frame(width: dialDimension + 140, height: dialDimension + 120)

                        fullscreenNotesRecordPanel(height: 280)
                            .padding(.horizontal, 20)
                    }
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func fullscreenNotesRecordPanel(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header: 专注随手记 + 字数
            HStack(spacing: 8) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(AppSessionPalette.coralBright)

                Text("专注随手记")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.invertedText)

                Spacer()

                if !viewModel.sessionNotes.isEmpty {
                    Text("\(viewModel.sessionNotes.count) 字 · 结束时自动保存")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.invertedText.opacity(0.85))
                } else {
                    Text("随手记录灵感与思考，结束时自动保存")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.invertedText.opacity(0.70))
                }
            }
            .padding(.horizontal, 4)

            // Large Text Editor
            AppPromptedTextEditor(
                prompt: "在此记录这趟专注的思考、关键点或待办事项...",
                text: $viewModel.sessionNotes,
                fontSize: 15,
                cornerRadius: 22,
                horizontalInset: 18,
                verticalInset: 16,
                textColor: .white,
                promptColor: Color.white.opacity(0.75),
                fillColor: AppSessionPalette.nightInk.opacity(0.80),
                strokeColor: Color.white.opacity(0.25)
            )
            .frame(maxHeight: .infinity)
            .shadow(color: Color.black.opacity(0.35), radius: 12, y: 4)

            // Footer info
            HStack(spacing: 16) {
                HStack(spacing: 4) {
                    Image(systemName: "timer")
                        .font(.system(size: 11, weight: .semibold))
                    Text("设定时长: \(viewModel.durationMinutes) 分钟")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                }
                .foregroundStyle(lightSubtextColor.opacity(0.78))

                HStack(spacing: 4) {
                    Image(systemName: "target")
                        .font(.system(size: 11, weight: .semibold))
                    Text("关联: \(viewModel.intention.isEmpty ? "保持心流状态" : viewModel.intention)")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .lineLimit(1)
                }
                .foregroundStyle(lightSubtextColor.opacity(0.78))

                Spacer()
            }
            .padding(.horizontal, 4)
            .padding(.top, 2)
        }
        .padding(18)
        .frame(height: height)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.black.opacity(0.24))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
        )
    }

    private func fullscreenIdleDialContent(
        layout: CurrentSessionLayoutMetrics,
        availableWidth: CGFloat,
        availableHeight: CGFloat
    ) -> some View {
        let dialDimension: CGFloat = min(availableWidth - 280, availableHeight - 200, 380)

        return VStack(spacing: 16) {
            Spacer(minLength: 8)

            ZStack {
                // Dotted Orbital Ring
                dialDottedOrbitRing(dialDimension: dialDimension)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))

                // 24-Hour Circular Dial
                ZStack {
                    dialOuterTickRing(dialDimension: dialDimension)
                    dialBaseRing(dialDimension: dialDimension)
                    dialQuadrantTracks(dialDimension: dialDimension)
                    dialHourNumberLabels(dialDimension: dialDimension)
                    quadrantLabelView(dialDimension: dialDimension)
                    dialSessionArcs(dialDimension: dialDimension)
                    dialActiveSessionArc(dialDimension: dialDimension)
                    dialNeedleView(dialDimension: dialDimension)

                    // Turnable Inner Platter & Controls
                    turnableInnerDialPlatter(dialDimension: dialDimension, layout: layout)
                }
                .frame(width: dialDimension + 140, height: dialDimension + 120)

                // Orbital Floating Task Cards
                orbitalTaskCardsView(dialDimension: dialDimension, isCompact: false)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
            .frame(width: dialDimension + 380, height: dialDimension + 140)

            Spacer(minLength: 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var fullscreenRuntimeBackground: some View {
        ZStack {
            LinearGradient(
                colors: isBreakPhase
                    ? [
                        AppSessionPalette.nightBrownTop,
                        AppSessionPalette.nightBrown
                    ]
                    : [
                        AppSessionPalette.nightGreen,
                        AppSessionPalette.nightInk
                    ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [
                    (isBreakPhase ? AppSessionPalette.nightGlowBrown : AppSessionPalette.nightGlowGreen).opacity(0.30),
                    Color.clear
                ],
                center: .topLeading,
                startRadius: 50,
                endRadius: 750
            )
        }
        .ignoresSafeArea(.all)
    }

    private var fullscreenIdleBackground: some View {
        AppCanvasBackground(isDimmed: false)
            .ignoresSafeArea(.all)
    }

    // MARK: - Focus Notes Editor Box (Item 3: Replaces bottom timeline & stats during active focus)

    private func focusNotesEditorBox(layout: CurrentSessionLayoutMetrics, isCompact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AppSessionPalette.coralBright)

                Text("专注随手记")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.invertedText)

                Spacer()

                if !viewModel.sessionNotes.isEmpty {
                    Text("\(viewModel.sessionNotes.count) 字 · 结束时自动保存在复盘中")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.invertedText.opacity(0.88))
                } else {
                    Text("随手记录灵感与思考，结束时自动保存")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.invertedText.opacity(0.75))
                }
            }
            .padding(.horizontal, 4)

            AppPromptedTextEditor(
                prompt: "在此记录这趟专注的思考、关键点或待办事项...",
                text: $viewModel.sessionNotes,
                fontSize: 15,
                cornerRadius: 16,
                horizontalInset: 16,
                verticalInset: 14,
                textColor: .white,
                promptColor: Color.white.opacity(0.78),
                fillColor: AppSessionPalette.nightInk.opacity(0.75),
                strokeColor: Color.white.opacity(0.32)
            )
            .frame(height: isCompact ? 120 : 150)
            .shadow(color: Color.black.opacity(0.30), radius: 8, y: 3)
        }
        .padding(.horizontal, 4)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }

    @ViewBuilder
    private func dialHeaderTitleView(isCompact: Bool) -> some View {
        if !isFocusActive && !isBreakPhase {
            VStack(spacing: 2) {
                Text("你想专注点什么？")
                    .font(.system(size: isCompact ? 16 : 18, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Text("选一个，开启高效心流")
                    .font(.system(size: isCompact ? 11.5 : 12.5, weight: .regular, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }
        } else if isBreakPhase {
            VStack(spacing: 2) {
                Text("正在休息")
                    .font(.system(size: isCompact ? 16 : 18, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Text(viewModel.intention.isEmpty ? "放松一下" : viewModel.intention)
                    .font(.system(size: isCompact ? 11.5 : 12.5, weight: .regular, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }
        }
    }

    private func dialDottedOrbitRing(dialDimension: CGFloat) -> some View {
        let orbitRadius = dialDimension / 2 + 54
        return Circle()
            .stroke(
                isFocusActive
                    ? Color.white.opacity(0.08)
                    : AppSessionPalette.border.opacity(0.45),
                style: StrokeStyle(lineWidth: 1, dash: [4, 6])
            )
            .frame(width: orbitRadius * 2, height: orbitRadius * 2)
    }

    private var displayedOrbitalTasks: [CurrentSessionTaskSelection] {
        Array(viewModel.availableTaskSelections.prefix(6))
    }

    private func orbitalTaskCardsView(dialDimension: CGFloat, isCompact: Bool) -> some View {
        let orbitRadius = dialDimension / 2 + 54
        let tasks = displayedOrbitalTasks

        return ZStack {
            ForEach(Array(tasks.enumerated()), id: \.element.id) { index, selection in
                let angle = orbitalAnchor(for: index, total: tasks.count)
                orbitalTaskPill(
                    selection: selection,
                    angleDegrees: angle,
                    orbitRadius: orbitRadius,
                    isCompact: isCompact
                )
            }
        }
    }

    private func orbitalTaskPill(
        selection: CurrentSessionTaskSelection,
        angleDegrees: Double,
        orbitRadius: CGFloat,
        isCompact: Bool
    ) -> some View {
        let isSelected = viewModel.selectedTaskSelection == selection || viewModel.intention == selection.activeTitle
        let isHovered = hoveredTaskID == selection.id
        let cardWidth: CGFloat = isCompact ? 152 : 172

        return Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                viewModel.selectTask(selection)
                viewModel.intention = selection.activeTitle
                if !selection.isCountUp && selection.estimatedMinutes > 0 {
                    viewModel.setDurationMinutes(selection.estimatedMinutes)
                }
            }
        } label: {
            HStack(spacing: 8) {
                taskIconView(for: selection.activeTitle)

                VStack(alignment: .leading, spacing: 2) {
                    let durationSuffix = selection.isCountUp ? "正计时" : "\(selection.estimatedMinutes) min"
                    Text("\(selection.activeTitle) / \(durationSuffix)")
                        .font(.system(size: isCompact ? 11.5 : 12.5, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                        .lineLimit(1)

                    Text(todayFocusTimeText(for: selection))
                        .font(.system(size: isCompact ? 10 : 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText.opacity(0.85))
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .frame(width: cardWidth)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppSurfaceTheme.porcelainWhite.opacity(0.95))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(
                        isSelected
                            ? AppSessionPalette.alert
                            : (isHovered
                                ? AppSessionPalette.alert.opacity(0.50)
                                : AppSessionPalette.border.opacity(0.40)),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            )
            .shadow(
                color: isSelected
                    ? AppSessionPalette.alert.opacity(0.20)
                    : Color.black.opacity(0.06),
                radius: isSelected ? 10 : 8,
                y: 3
            )
            .scaleEffect(isHovered ? 1.03 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                hoveredTaskID = hovering ? selection.id : nil
            }
        }
        .offset(orbitalCardOffset(angleDegrees: angleDegrees, orbitRadius: orbitRadius, cardWidth: cardWidth))
    }

    private func orbitalCardOffset(angleDegrees: Double, orbitRadius: CGFloat, cardWidth: CGFloat) -> CGSize {
        let rad = angleDegrees * .pi / 180.0
        let x0 = orbitRadius * CGFloat(sin(rad))
        let y0 = -orbitRadius * CGFloat(cos(rad))

        let x: CGFloat
        if sin(rad) > 0.05 {
            x = x0 + cardWidth / 2 - 14
        } else if sin(rad) < -0.05 {
            x = x0 - cardWidth / 2 + 14
        } else {
            x = x0
        }
        return CGSize(width: x, height: y0)
    }

    @ViewBuilder
    private func taskIconView(for title: String) -> some View {
        let icon = taskIconString(for: title)
        if icon == "< >" {
            Text("< >")
                .font(.system(size: 11, weight: .black, design: .monospaced))
                .foregroundStyle(AppSessionPalette.infoDeep)
        } else {
            Text(icon)
                .font(.system(size: 13))
        }
    }

    private func taskIconString(for title: String) -> String {
        let t = title.lowercased()
        if t.contains("行测") || t.contains("申论") || t.contains("考公") || t.contains("公务员") || t.contains("考研") || t.contains("政法") {
            return "🏛"
        } else if t.contains("论文") || t.contains("深度学习") || t.contains("ai") || t.contains("学术") || t.contains("算法") || t.contains("脑") {
            return "🧠"
        } else if t.contains("python") || t.contains("swift") || t.contains("项目") || t.contains("代码") || t.contains("开发") || t.contains("编程") || t.contains("code") {
            return "< >"
        } else if t.contains("阅读") || t.contains("书") || t.contains("文献") || t.contains("英语") || t.contains("背单词") || t.contains("看书") {
            return "📖"
        } else if t.contains("设计") || t.contains("ui") || t.contains("画") || t.contains("figma") {
            return "🎨"
        } else if t.contains("运动") || t.contains("健身") || t.contains("跑") || t.contains("瑜伽") {
            return "🏃"
        } else if t.contains("写") || t.contains("专利") || t.contains("总结") || t.contains("笔记") || t.contains("复盘") {
            return "📝"
        } else {
            return "🎯"
        }
    }

    private func todayFocusTimeText(for selection: CurrentSessionTaskSelection) -> String {
        let matchingSessions = daySessions.filter { session in
            session.intention.localizedCaseInsensitiveCompare(selection.activeTitle) == .orderedSame
                || session.intention.localizedCaseInsensitiveCompare(selection.selectorTitle) == .orderedSame
        }
        let totalSecs = matchingSessions.reduce(0) { $0 + $1.durationSeconds }
        if totalSecs <= 0 {
            return "今日 0m"
        }
        let h = totalSecs / 3600
        let m = (totalSecs % 3600) / 60
        if h > 0 {
            return "今日 \(h)h\(m)m"
        } else {
            return "今日 \(m)m"
        }
    }

    private func dialBaseRing(dialDimension: CGFloat) -> some View {
        Circle()
            .stroke(
                isFocusActive
                    ? Color.white.opacity(0.06)
                    : Color.black.opacity(0.05),
                lineWidth: 24
            )
            .frame(width: dialDimension, height: dialDimension)
    }

    private func dialQuadrantTracks(dialDimension: CGFloat) -> some View {
        ForEach(DayTimePeriod.allCases) { period in
            let startAngle = angle(forMinute: period.startMinute)
            let endAngle = angle(forMinute: period.endMinute)

            FocusClock24ArcShape(startAngle: startAngle, endAngle: endAngle)
                .stroke(
                    period.color.opacity(isFocusActive ? 0.25 : 0.22),
                    style: StrokeStyle(lineWidth: 18, lineCap: .butt)
                )
                .frame(width: dialDimension, height: dialDimension)
        }
    }

    // Outermost dial tick marks ring (围成一圈刻度竖线)
    private func dialOuterTickRing(dialDimension: CGFloat) -> some View {
        let baseRadius = (dialDimension / 2) + 14
        let tickColor = isFocusActive ? Color.white : AppSurfaceTheme.primaryText

        return ZStack {
            // 1. Minor 10-min ticks
            DialTicksSegmentShape(
                minutes: DialTicksSegmentShape.minorMinutes,
                innerRadius: baseRadius,
                length: 4.5
            )
            .stroke(tickColor.opacity(isFocusActive ? 0.32 : 0.18), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))

            // 2. Half-hour 30-min ticks
            DialTicksSegmentShape(
                minutes: DialTicksSegmentShape.halfHourMinutes,
                innerRadius: baseRadius,
                length: 6.5
            )
            .stroke(tickColor.opacity(isFocusActive ? 0.50 : 0.32), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))

            // 3. Hour ticks (every hour except 0, 6, 12, 18)
            DialTicksSegmentShape(
                minutes: DialTicksSegmentShape.hourMinutes,
                innerRadius: baseRadius,
                length: 8.5
            )
            .stroke(tickColor.opacity(isFocusActive ? 0.72 : 0.55), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))

            // 4. Cardinal ticks (00:00, 06:00, 12:00, 18:00)
            DialTicksSegmentShape(
                minutes: DialTicksSegmentShape.cardinalMinutes,
                innerRadius: baseRadius,
                length: 11.0
            )
            .stroke(tickColor.opacity(isFocusActive ? 0.95 : 0.80), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
        }
    }

    // 24 Hour numbers along the perimeter inside the color ring: 0, 1, 2, 3 ... 23
    private func dialHourNumberLabels(dialDimension: CGFloat) -> some View {
        let labelRadius = (dialDimension / 2) - 19
        let textColor = isFocusActive ? lightSubtextColor.opacity(0.85) : AppSurfaceTheme.secondaryText

        return ForEach(0..<24, id: \.self) { hour in
            let minute = hour * 60
            let ang = angle(forMinute: minute)
            let rad = ang.radians
            let xPos = labelRadius * CGFloat(cos(rad))
            let yPos = labelRadius * CGFloat(sin(rad))

            Text("\(hour)")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(textColor)
                .frame(width: 18, height: 14)
                .offset(x: xPos, y: yPos)
        }
    }

    private func dialSessionArcs(dialDimension: CGFloat) -> some View {
        ForEach(daySessions) { session in
            let startMin = minutesInDay(for: session.startedAt)
            let rawEndMin = minutesInDay(for: session.endedAt)
            let endMin = max(startMin + 4, rawEndMin)
            let startAng = angle(forMinute: startMin)
            let endAng = angle(forMinute: endMin)
            let period = DayTimePeriod.period(for: startMin)

            FocusClock24ArcShape(startAngle: startAng, endAngle: endAng)
                .stroke(
                    period.color,
                    style: StrokeStyle(lineWidth: 18, lineCap: .round)
                )
                .frame(width: dialDimension, height: dialDimension)
                .shadow(color: period.color.opacity(0.4), radius: 3)
        }
    }

    @ViewBuilder
    private func dialActiveSessionArc(dialDimension: CGFloat) -> some View {
        if calendar.isDateInToday(selectedDate) && isFocusActive {
            // 1. Completed segments in current session
            ForEach(viewModel.completedSegmentsInCurrentSession) { segment in
                let startMin = minutesInDay(for: segment.startedAt)
                let endMin = max(startMin + 2, minutesInDay(for: segment.endedAt))
                let startAng = angle(forMinute: startMin)
                let endAng = angle(forMinute: endMin)
                let period = DayTimePeriod.period(for: startMin)

                FocusClock24ArcShape(startAngle: startAng, endAngle: endAng)
                    .stroke(
                        period.color,
                        style: StrokeStyle(lineWidth: 18, lineCap: .round)
                    )
                    .frame(width: dialDimension, height: dialDimension)
                    .shadow(color: period.color.opacity(0.4), radius: 4)
            }

            // 2. Active Focus Arc (if currently focusing)
            if viewModel.sessionState.phase == .focusing {
                let start = viewModel.activeSegmentStartedAt ?? viewModel.sessionState.snapshot?.startedAt ?? now
                let startMin = minutesInDay(for: start)
                let currentMin = minutesInDay(for: now)
                let endMin = max(startMin + 2, currentMin)
                let startAng = angle(forMinute: startMin)
                let endAng = angle(forMinute: endMin)

                FocusClock24ArcShape(startAngle: startAng, endAngle: endAng)
                    .stroke(
                        AppSessionPalette.alertLight,
                        style: StrokeStyle(lineWidth: 18, lineCap: .round)
                    )
                    .frame(width: dialDimension, height: dialDimension)
                    .shadow(color: AppSessionPalette.alertLight.opacity(0.6), radius: 6)
            }

            // 3. Paused Arcs (intra-session pauses + active pause)
            ForEach(currentSessionPauseIntervals) { pause in
                let startMin = minutesInDay(for: pause.startedAt)
                let endMin = max(startMin + 2, minutesInDay(for: pause.endedAt))
                let startAng = angle(forMinute: startMin)
                let endAng = angle(forMinute: endMin)

                FocusClock24ArcShape(startAngle: startAng, endAngle: endAng)
                    .stroke(
                        AppSessionPalette.gold,
                        style: StrokeStyle(lineWidth: 14, lineCap: .round, dash: [4, 6])
                    )
                    .frame(width: dialDimension, height: dialDimension)
                    .shadow(color: AppSessionPalette.gold.opacity(0.4), radius: 4)
            }
        }
    }

    @ViewBuilder
    private func dialNeedleView(dialDimension: CGFloat) -> some View {
        if calendar.isDateInToday(selectedDate) {
            let currentMin = minutesInDay(for: now)
            // 00:00 (min 0) = 0° (Top)
            // 06:00 (min 360) = 90° (Right)
            // 12:00 (min 720) = 180° (Bottom)
            // 18:00 (min 1080) = 270° (Left)
            let needleRotation = Angle.degrees((Double(currentMin) / 1440.0) * 360.0)

            ZStack {
                Capsule()
                    .fill(AppSessionPalette.alert)
                    .frame(width: 3, height: dialDimension / 2 - 2)
                    .offset(y: -(dialDimension / 4) + 6)
                    .rotationEffect(needleRotation)

                Circle()
                    .fill(AppSessionPalette.alert)
                    .frame(width: 6, height: 6)
                    .offset(y: -(dialDimension / 2) + 9)
                    .rotationEffect(needleRotation)
                    .shadow(color: Color.red.opacity(0.6), radius: 4)
            }
        }
    }

    // MARK: - Turnable Inner Platter (Item 5)

    private func turnableInnerDialPlatter(dialDimension: CGFloat, layout: CurrentSessionLayoutMetrics) -> some View {
        let innerDiameter = dialDimension - 76
        let centerPlatterDiameter = innerDiameter - 34

        return ZStack {
            // 1. Ambient Background for Inner Track
            Circle()
                .fill(
                    isFocusActive
                        ? AppSessionPalette.nightGreen
                        : AppSurfaceTheme.porcelainWhite
                )
                .frame(width: innerDiameter, height: innerDiameter)
                .shadow(color: Color.black.opacity(isFocusActive ? 0.40 : 0.08), radius: 14, y: 5)

            // 2. Inner Track Ring
            Circle()
                .stroke(
                    isFocusActive ? Color.white.opacity(0.08) : AppSessionPalette.border.opacity(0.30),
                    lineWidth: 12
                )
                .frame(width: innerDiameter - 12, height: innerDiameter - 12)

            // 3. Active Turnable Duration Arc (sweeping clockwise from top 0 min)
            if isFocusActive || isBreakPhase {
                if viewModel.isCountUpMode {
                    // Count-up mode: Arc grows clockwise from top 12 o'clock as focus time accumulates (正计时走向)
                    let sweepDegrees = min(360.0, viewModel.currentProgress * 360.0)
                    if sweepDegrees > 0.01 {
                        FocusClock24ArcShape(
                            startAngle: .degrees(-90),
                            endAngle: .degrees(-90 + sweepDegrees)
                        )
                        .stroke(
                            LinearGradient(
                                colors: [
                                    AppSessionPalette.alertSoft,
                                    AppSessionPalette.alert
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            style: StrokeStyle(lineWidth: 12, lineCap: .round)
                        )
                        .frame(width: innerDiameter - 12, height: innerDiameter - 12)

                        innerDialKnobThumb(innerDiameter: innerDiameter - 12, sweepDegrees: sweepDegrees)
                    } else {
                        innerDialKnobThumb(innerDiameter: innerDiameter - 12, sweepDegrees: 0)
                    }
                } else {
                    // Countdown mode: Arc counts down remaining duration
                    let remainingFraction = min(max(1.0 - viewModel.currentProgress, 0.0), 1.0)
                    let sweepDegrees = remainingFraction * ((Double(viewModel.durationMinutes) / 60.0) * 360.0)
                    if sweepDegrees > 0.5 {
                        FocusClock24ArcShape(
                            startAngle: .degrees(-90),
                            endAngle: .degrees(-90 + sweepDegrees)
                        )
                        .stroke(
                            LinearGradient(
                                colors: [
                                    AppSessionPalette.alertSoft,
                                    AppSessionPalette.alert
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            style: StrokeStyle(lineWidth: 12, lineCap: .round)
                        )
                        .frame(width: innerDiameter - 12, height: innerDiameter - 12)

                        innerDialKnobThumb(innerDiameter: innerDiameter - 12, sweepDegrees: sweepDegrees)
                    }
                }
            } else {
                // Setup / Idle: Show duration arc only for countdown; count-up has no preset duration
                if !viewModel.isCountUpMode {
                    let sweepDegrees = (Double(viewModel.durationMinutes) / 60.0) * 360.0
                    FocusClock24ArcShape(
                        startAngle: .degrees(-90),
                        endAngle: .degrees(-90 + sweepDegrees)
                    )
                    .stroke(
                        LinearGradient(
                            colors: [
                                AppSessionPalette.alertSoft,
                                AppSessionPalette.alert
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .frame(width: innerDiameter - 12, height: innerDiameter - 12)

                    // Tactile Knob Thumb at arc tip
                    innerDialKnobThumb(innerDiameter: innerDiameter - 12, sweepDegrees: sweepDegrees)
                } else {
                    // Count-up idle: starting knob thumb rests at 12 o'clock (0 min)
                    innerDialKnobThumb(innerDiameter: innerDiameter - 12, sweepDegrees: 0)
                }
            }

            // 4. Center Platter Surface
            Circle()
                .fill(
                    isFocusActive
                        ? AppSessionPalette.nightPlatter
                        : AppSurfaceTheme.porcelainWhite
                )
                .frame(width: centerPlatterDiameter, height: centerPlatterDiameter)
                .overlay(
                    Circle()
                        .stroke(
                            isFocusActive
                                ? Color.white.opacity(0.08)
                                : AppSessionPalette.border.opacity(0.35),
                            lineWidth: 1
                        )
                )

            // 5. Center Readout & Controls
            if isFocusActive || isBreakPhase {
                runtimeDialCenter(dialDimension: centerPlatterDiameter + 56)
            } else {
                setupDialCenter(layout: layout, dialDimension: centerPlatterDiameter + 56)
            }
        }
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 3)
                .onChanged { gesture in
                    guard !isFocusActive, !isBreakPhase, viewModel.canConfigureSession, !viewModel.isCountUpMode else { return }
                    isDraggingInnerDial = true
                    handleInnerDialDrag(location: gesture.location, dialSize: innerDiameter)
                }
                .onEnded { _ in
                    isDraggingInnerDial = false
                }
        )
    }

    private func innerDialKnobThumb(innerDiameter: CGFloat, sweepDegrees: Double) -> some View {
        let knobRadius = innerDiameter / 2
        let rad = (sweepDegrees - 90.0) * .pi / 180.0
        let knobX = knobRadius * CGFloat(cos(rad))
        let knobY = knobRadius * CGFloat(sin(rad))

        return ZStack {
            Circle()
                .fill(AppSessionPalette.alertLight)
                .frame(width: 22, height: 22)
                .shadow(color: AppSessionPalette.alert.opacity(0.50), radius: 4, y: 2)

            Circle()
                .fill(AppSurfaceTheme.porcelainWhite)
                .frame(width: 8, height: 8)
        }
        .offset(x: knobX, y: knobY)
    }

    private func handleInnerDialDrag(location: CGPoint, dialSize: CGFloat) {
        let center = CGPoint(x: dialSize / 2, y: dialSize / 2)
        let dx = location.x - center.x
        let dy = location.y - center.y
        let angle = atan2(dx, -dy)
        let positiveAngle = angle < 0 ? angle + (2 * .pi) : angle
        let normalized = positiveAngle / (2 * .pi)

        let rawMinutes = normalized * 60.0
        let clampedMinutes = min(60, max(5, Int(round(rawMinutes))))

        if clampedMinutes != viewModel.durationMinutes {
            if abs(clampedMinutes - lastHapticMinute) >= 5 {
                ClockDialSoundPlayer.shared.playTick()
                lastHapticMinute = clampedMinutes
            }
            viewModel.updateDurationFromDial(normalizedValue: normalized)
        }
    }

    // MARK: - Quadrant Labels (0点在上面，12点在下面；四个时段：凌晨 00-06、早上 06-12、下午 12-18、晚上 18-24)

    private func quadrantLabelView(dialDimension: CGFloat) -> some View {
        let labelOffsetY = (dialDimension / 2) + 48
        let labelOffsetX = (dialDimension / 2) + 60
        let labelColor = isFocusActive ? lightSubtextColor.opacity(0.9) : AppSurfaceTheme.primaryText
        let labelSubColor = isFocusActive ? lightSubtextColor.opacity(0.65) : AppSurfaceTheme.secondaryText

        return ZStack {
            // Top: 00:00 凌晨 (0点在上面，0-6点为凌晨)
            VStack(spacing: 0) {
                Text("00:00")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(labelColor)
                Text("凌晨")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(labelSubColor)
            }
            .offset(y: -labelOffsetY)

            // Right: 06:00 早上 (6-12点为早上)
            VStack(spacing: 0) {
                Text("06:00")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(labelColor)
                Text("早上")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(labelSubColor)
            }
            .offset(x: labelOffsetX)

            // Bottom: 12:00 下午 (12点在下面，12-18点为下午)
            VStack(spacing: 0) {
                Text("12:00")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(labelColor)
                Text("下午")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(labelSubColor)
            }
            .offset(y: labelOffsetY)

            // Left: 18:00 晚上 (18-24点为晚上)
            VStack(spacing: 0) {
                Text("18:00")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(labelColor)
                Text("晚上")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(labelSubColor)
            }
            .offset(x: -labelOffsetX)
        }
    }

    // MARK: - Setup Dial Center Content (Item 3: 15、25、45、60 已删掉)

    private func setupDialCenter(layout: CurrentSessionLayoutMetrics, dialDimension: CGFloat) -> some View {
        VStack(spacing: 4) {
            Text("今日专注总时长")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.secondaryText)

            Text(totalFocusFormatted)
                .font(.system(size: dialDimension < 270 ? 28 : 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AppSurfaceTheme.primaryText)

            // Duration selector stepper or count-up pill
            if viewModel.isCountUpMode {
                HStack(spacing: 6) {
                    Image(systemName: "stopwatch.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AppSessionPalette.alertLight)
                    Text("正计时模式")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(Color.black.opacity(0.04))
                .clipShape(Capsule())
                .padding(.top, 4)
            } else {
                HStack(spacing: 12) {
                    Button {
                        let newM = max(5, viewModel.durationMinutes - 5)
                        viewModel.setDurationMinutes(newM)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)

                    Text("\(viewModel.durationMinutes) 分钟")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Button {
                        let newM = min(60, viewModel.durationMinutes + 5)
                        viewModel.setDurationMinutes(newM)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(Color.black.opacity(0.04))
                .clipShape(Capsule())
                .padding(.top, 4)
            }

            // Coral Start Session Button: [ 开始专注 ]
            Button {
                handleStartButton()
            } label: {
                Text(isResting ? "开始休息" : "开始专注")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(lightTextColor)
                    .frame(width: 136, height: 36)
                    .background(
                        LinearGradient(
                            colors: [
                                AppSessionPalette.alertLight,
                                AppSessionPalette.alert
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(Capsule())
                    .shadow(color: AppSessionPalette.alert.opacity(0.35), radius: 8, y: 4)
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
        }
        .frame(width: dialDimension - 56)
    }

    // MARK: - Runtime Dial Center Content

    private func runtimeDialCenter(dialDimension: CGFloat) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                if viewModel.sessionState.phase == .focusPaused {
                    Image(systemName: "pause.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AppSessionPalette.goldLight)
                    Text("已暂停")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSessionPalette.goldLight)
                } else {
                    Text(isBreakPhase ? "休息中" : "正在专注")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(lightTextColor)
                }
            }

            Text(viewModel.remainingTimeDisplay)
                .font(.system(size: dialDimension < 270 ? 36 : 44, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(lightTextColor)

            Text(viewModel.intention.isEmpty ? "保持专注" : viewModel.intention)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(lightSubtextColor.opacity(0.85))
                .lineLimit(1)
                .padding(.horizontal, 12)

            // Runtime Stepper or Count-up Indicator
            if viewModel.isCountUpMode {
                HStack(spacing: 6) {
                    Circle()
                        .fill(AppSessionPalette.alertLight)
                        .frame(width: 5, height: 5)
                    Text(runtimeTimeRangeText)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(lightSubtextColor)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.10))
                .clipShape(Capsule())
                .padding(.top, 2)
            } else {
                HStack(spacing: 8) {
                    Button {
                        viewModel.adjustRemainingMinutes(-1)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(lightTextColor)
                            .frame(width: 24, height: 24)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)

                    Text(runtimeTimeRangeText)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(lightSubtextColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.10))
                        .clipShape(Capsule())

                    Button {
                        viewModel.adjustRemainingMinutes(5)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(lightTextColor)
                            .frame(width: 24, height: 24)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 2)
            }

            // Play/Pause and Finish Controls
            HStack(spacing: 16) {
                Button {
                    preferencesStore.setBackgroundSoundEnabled(!preferencesStore.preferences.backgroundSoundEnabled)
                } label: {
                    Image(systemName: preferencesStore.preferences.backgroundSoundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(lightTextColor)
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help(preferencesStore.preferences.backgroundSoundEnabled ? "静音白噪音" : "开启白噪音")

                Button {
                    switch viewModel.sessionState.phase {
                    case .focusing:
                        viewModel.pauseSession()
                    case .focusPaused:
                        viewModel.resumeSession()
                    case .breakRunning:
                        viewModel.pauseSession()
                    case .breakPaused:
                        viewModel.resumeSession()
                    default:
                        break
                    }
                } label: {
                    Image(systemName: isRunning ? "pause.fill" : "play.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(lightTextColor)
                        .frame(width: 42, height: 42)
                        .background(Color.white.opacity(0.20))
                        .clipShape(Circle())
                        .shadow(color: Color.black.opacity(0.2), radius: 6, y: 3)
                }
                .buttonStyle(.plain)

                Button {
                    showMoreActions.toggle()
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(lightTextColor)
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showMoreActions, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            showMoreActions = false
                            viewModel.finishSession()
                        } label: {
                            HStack {
                                Image(systemName: "checkmark.circle")
                                Text("完成专注")
                            }
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                        }
                        .buttonStyle(.plain)

                        if isBreakPhase {
                            Button {
                                showMoreActions = false
                                viewModel.skipBreak()
                            } label: {
                                HStack {
                                    Image(systemName: "forward.fill")
                                    Text("跳过休息")
                                }
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                            }
                            .buttonStyle(.plain)
                        }

                        Divider()

                        Button {
                            showMoreActions = false
                            viewModel.abandonSession()
                        } label: {
                            HStack {
                                Image(systemName: "xmark.circle")
                                Text("放弃本次专注")
                            }
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(Color.red)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(14)
                    .frame(width: 170)
                }
            }
            .padding(.top, 4)
        }
        .frame(width: dialDimension - 56)
    }

    // MARK: - Time Track Display Bar (时间轨迹展示栏 - 一天视图)

    private func dayTimeTrackBarView(isCompact: Bool) -> some View {
        VStack(spacing: 8) {
            dayTimeTrackHeader
            dayTimeScaleLabels
            dayTimeRibbonGeometry
            dayTimePeriodMetricsGrid
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isFocusActive ? Color.white.opacity(0.04) : Color.white.opacity(0.35))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isFocusActive ? Color.white.opacity(0.08) : AppSessionPalette.border.opacity(0.35), lineWidth: 1)
        )
    }

    private var dayTimeTrackHeader: some View {
        HStack {
            HStack(spacing: 6) {
                Image(systemName: "chart.bar.xaxis")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AppSurfaceTheme.coralClay)
                Text("时间轨迹展示（一天视图）")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(isFocusActive ? lightTextColor : AppSurfaceTheme.primaryText)
            }

            Spacer()

            // Legend: 专注时间 / 休息时间 / 未专注
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(AppSessionPalette.info)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(AppSessionPalette.goldLight)
                                .frame(width: 4, height: 8),
                            alignment: .trailing
                        )
                        .frame(width: 12, height: 11)
                    Text("专注时间")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(isFocusActive ? lightSubtextColor : AppSurfaceTheme.secondaryText)
                }

                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(AppSessionPalette.gold.opacity(0.35))
                        .overlay(
                            DiagonalHatchPattern()
                                .stroke(AppSessionPalette.goldHatch.opacity(0.85), lineWidth: 1.0)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        )
                        .frame(width: 12, height: 11)
                    Text("休息/暂停")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(isFocusActive ? lightSubtextColor : AppSurfaceTheme.secondaryText)
                }

                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(isFocusActive ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(isFocusActive ? Color.white.opacity(0.12) : Color.black.opacity(0.08), lineWidth: 1)
                        )
                        .frame(width: 12, height: 11)
                    Text("未专注")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(isFocusActive ? lightSubtextColor : AppSurfaceTheme.secondaryText)
                }
            }
        }
    }

    private var dayTimeScaleLabels: some View {
        GeometryReader { geom in
            let totalWidth = geom.size.width
            let labelWidth: CGFloat = 56
            let halfWidth = labelWidth / 2
            let allLabels: [(minutes: Int, text: String, period: String, align: Alignment)] = [
                (0, "00:00", "凌晨", .leading),
                (6 * 60, "06:00", "早上", .center),
                (12 * 60, "12:00", "下午", .center),
                (18 * 60, "18:00", "晚上", .center),
                (24 * 60, "24:00", "", .trailing)
            ]
            let labelData = totalWidth < 380 ? allLabels.filter { $0.minutes != 6 * 60 && $0.minutes != 18 * 60 } : allLabels

            ZStack(alignment: .leading) {
                ForEach(labelData, id: \.minutes) { item in
                    let ratio = CGFloat(item.minutes) / 1440.0
                    let xPos: CGFloat = {
                        if item.minutes == 0 {
                            return 0
                        } else if item.minutes == 1440 {
                            return totalWidth - labelWidth
                        } else {
                            return (ratio * totalWidth) - halfWidth
                        }
                    }()

                    HStack(spacing: 2) {
                        Text(item.text)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                        if !item.period.isEmpty {
                            Text(item.period)
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                        }
                    }
                    .foregroundStyle(isFocusActive ? lightSubtextColor.opacity(0.85) : AppSurfaceTheme.secondaryText)
                    .frame(width: labelWidth, alignment: item.align)
                    .offset(x: xPos)
                }
            }
            .frame(width: totalWidth, height: geom.size.height, alignment: .leading)
        }
        .frame(height: 15)
    }

    private var dayTimeRibbonGeometry: some View {
        GeometryReader { geom in
            ribbonContent(totalWidth: geom.size.width)
        }
        .frame(height: 36)
    }

    private struct DayBreakInterval: Identifiable {
        let id: String
        let startMinute: Int
        let endMinute: Int
    }

    private struct SessionPauseInterval: Identifiable {
        let id: String
        let startedAt: Date
        let endedAt: Date
    }

    private var currentSessionPauseIntervals: [SessionPauseInterval] {
        var pauses: [SessionPauseInterval] = []
        let segments = viewModel.completedSegmentsInCurrentSession
        if segments.count >= 2 {
            for i in 0..<(segments.count - 1) {
                let pStart = segments[i].endedAt
                let pEnd = segments[i + 1].startedAt
                if pEnd > pStart {
                    pauses.append(SessionPauseInterval(id: "pause-\(i)", startedAt: pStart, endedAt: pEnd))
                }
            }
        }
        if let last = segments.last {
            if viewModel.sessionState.phase == .focusing, let activeStart = viewModel.activeSegmentStartedAt, activeStart > last.endedAt {
                pauses.append(SessionPauseInterval(id: "pause-before-active", startedAt: last.endedAt, endedAt: activeStart))
            }
        }
        if viewModel.sessionState.phase == .focusPaused, let pauseStart = viewModel.currentPauseStartedAt {
            pauses.append(SessionPauseInterval(id: "pause-active", startedAt: pauseStart, endedAt: now))
        }
        return pauses
    }

    private var dayBreakIntervals: [DayBreakInterval] {
        var intervals: [DayBreakInterval] = []
        let sortedSessions = daySessions.sorted { $0.startedAt < $1.startedAt }
        guard sortedSessions.count > 1 else { return intervals }

        for i in 0..<(sortedSessions.count - 1) {
            let s1 = sortedSessions[i]
            let s2 = sortedSessions[i + 1]
            if s2.startedAt > s1.endedAt {
                let gapSecs = s2.startedAt.timeIntervalSince(s1.endedAt)
                let gapMin = Int(gapSecs) / 60
                if gapMin >= 2 && gapMin <= 240 {
                    let startMin = minutesInDay(for: s1.endedAt)
                    let endMin = minutesInDay(for: s2.startedAt)
                    if endMin > startMin {
                        intervals.append(
                            DayBreakInterval(
                                id: "\(s1.id)-\(s2.id)",
                                startMinute: startMin,
                                endMinute: endMin
                            )
                        )
                    }
                }
            }
        }
        return intervals
    }

    private func ribbonContent(totalWidth: CGFloat) -> some View {
        ZStack(alignment: .bottomLeading) {
            // 1. Unfocused Neutral Base Track (未专注底轨 - 全天24小时中立凹槽，不预涂四时段颜色)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isFocusActive ? Color.white.opacity(0.06) : Color.black.opacity(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(
                            isFocusActive ? Color.white.opacity(0.09) : Color.black.opacity(0.06),
                            lineWidth: 1
                        )
                )
                .frame(height: 18)

            // 2. Historical Rest / Break Blocks (休息时间 - 斜线纹理缎带)
            ForEach(dayBreakIntervals) { brk in
                let startX = (CGFloat(brk.startMinute) / 1440.0) * totalWidth
                let blockWidth = max(4.0, (CGFloat(brk.endMinute - brk.startMinute) / 1440.0) * totalWidth)

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(AppSessionPalette.gold.opacity(isFocusActive ? 0.35 : 0.25))
                    .overlay(
                        DiagonalHatchPattern()
                            .stroke(
                                isFocusActive ? AppSessionPalette.goldPale.opacity(0.75) : AppSessionPalette.goldHatchDim.opacity(0.65),
                                lineWidth: 1.1
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    )
                    .frame(width: blockWidth, height: 18)
                    .offset(x: startX)
            }

            // 3. Active Break Block (if currently resting today in break phase)
            if calendar.isDateInToday(selectedDate) && isResting && !isFocusActive {
                let startMin = minutesInDay(for: viewModel.sessionState.snapshot?.startedAt ?? now)
                let currentMin = minutesInDay(for: now)
                let endMin = max(startMin + 2, currentMin)
                let startX = (CGFloat(startMin) / 1440.0) * totalWidth
                let blockWidth = max(5.0, (CGFloat(endMin - startMin) / 1440.0) * totalWidth)

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(AppSessionPalette.gold.opacity(0.40))
                    .overlay(
                        DiagonalHatchPattern()
                            .stroke(AppSessionPalette.goldPale.opacity(0.9), lineWidth: 1.2)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    )
                    .frame(width: blockWidth, height: 18)
                    .offset(x: startX)
            }

            // 4. Historical Focus Blocks (专注时间 - 高亮天际线波形块，按时段鲜明着色)
            ForEach(daySessions) { session in
                let startMin = minutesInDay(for: session.startedAt)
                let endMin = max(startMin + 3, minutesInDay(for: session.endedAt))
                let startX = (CGFloat(startMin) / 1440.0) * totalWidth
                let blockWidth = max(6.0, (CGFloat(endMin - startMin) / 1440.0) * totalWidth)
                let period = DayTimePeriod.period(for: startMin)

                FocusSkylineSessionBlock(
                    width: blockWidth,
                    periodColor: period.color
                )
                .offset(x: startX)
                .help("\(session.intention.isEmpty ? "专注" : session.intention) · \(formatSessionTimeRange(session))")
            }

            // 5. Current Session Pauses (暂停缎带 - 斜线纹理样式，符合用户图片)
            if calendar.isDateInToday(selectedDate) && isFocusActive {
                ForEach(currentSessionPauseIntervals) { pause in
                    let startMin = minutesInDay(for: pause.startedAt)
                    let endMin = max(startMin + 2, min(1440, minutesInDay(for: pause.endedAt)))
                    let startX = (CGFloat(startMin) / 1440.0) * totalWidth
                    let blockWidth = max(4.0, (CGFloat(endMin - startMin) / 1440.0) * totalWidth)

                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(AppSessionPalette.gold.opacity(0.40))
                        .overlay(
                            DiagonalHatchPattern()
                                .stroke(AppSessionPalette.goldPale.opacity(0.90), lineWidth: 1.2)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        )
                        .frame(width: blockWidth, height: 18)
                        .offset(x: startX)
                }

                // 6. Completed Segments in Current Session
                ForEach(viewModel.completedSegmentsInCurrentSession) { segment in
                    let startMin = minutesInDay(for: segment.startedAt)
                    let endMin = max(startMin + 3, minutesInDay(for: segment.endedAt))
                    let startX = (CGFloat(startMin) / 1440.0) * totalWidth
                    let blockWidth = max(6.0, (CGFloat(endMin - startMin) / 1440.0) * totalWidth)
                    let period = DayTimePeriod.period(for: startMin)

                    FocusSkylineSessionBlock(
                        width: blockWidth,
                        periodColor: period.color
                    )
                    .offset(x: startX)
                }

                // 7. Active Focus Segment (if currently focusing)
                if viewModel.sessionState.phase == .focusing {
                    let start = viewModel.activeSegmentStartedAt ?? viewModel.sessionState.snapshot?.startedAt ?? now
                    let startMin = minutesInDay(for: start)
                    let currentMin = minutesInDay(for: now)
                    let endMin = max(startMin + 2, currentMin)
                    let startX = (CGFloat(startMin) / 1440.0) * totalWidth
                    let blockWidth = max(6.0, (CGFloat(endMin - startMin) / 1440.0) * totalWidth)
                    let period = DayTimePeriod.period(for: startMin)

                    FocusSkylineSessionBlock(
                        width: blockWidth,
                        periodColor: period.color,
                        isPulse: true
                    )
                    .offset(x: startX)
                }
            }

            // 8. Real-time Vertical Line Pointer (Current time needle - 贯穿全高的红色指示针)
            if calendar.isDateInToday(selectedDate) {
                let currentMin = minutesInDay(for: now)
                let cursorX = (CGFloat(currentMin) / 1440.0) * totalWidth

                ZStack(alignment: .top) {
                    Rectangle()
                        .fill(AppSessionPalette.alert)
                        .frame(width: 2, height: 36)

                    Circle()
                        .fill(AppSessionPalette.alert)
                        .frame(width: 5, height: 5)
                        .offset(y: -1)
                }
                .offset(x: cursorX - 1)
                .shadow(color: Color.red.opacity(0.7), radius: 3)
            }
        }
    }

    private func formatSessionTimeRange(_ session: FocusSessionRecord) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = AppTimeConfiguration.beijingTimeZone
        formatter.dateFormat = "HH:mm"
        let startStr = formatter.string(from: session.startedAt)
        let endStr = formatter.string(from: session.endedAt)
        let mins = max(1, session.durationSeconds / 60)
        return "\(startStr) - \(endStr) (\(mins)分钟)"
    }

    private var dayTimePeriodMetricsGrid: some View {
        HStack(spacing: 8) {
            ForEach(DayTimePeriod.allCases) { period in
                periodMetricItem(period: period)
            }
        }
    }

    private func periodMetricItem(period: DayTimePeriod) -> some View {
        let durationSecs = focusSeconds(in: period, on: selectedDate)
        let formatted = formatPeriodHM(seconds: durationSecs)

        return HStack(spacing: 4) {
            Circle()
                .fill(period.color)
                .frame(width: 6, height: 6)
            Text("\(period.rawValue) \(period.timeRangeLabel)")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(isFocusActive ? lightSubtextColor : AppSurfaceTheme.secondaryText)
            Text(formatted)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(isFocusActive ? lightTextColor : AppSurfaceTheme.primaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isFocusActive ? Color.white.opacity(0.06) : Color.white.opacity(0.40))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isFocusActive ? Color.white.opacity(0.08) : Color.black.opacity(0.04), lineWidth: 1)
        )
    }

    // MARK: - Bottom 4 Stats Grid (⏱ 专注总时长, 🎯 专注时段, 🔥 专注效率, 📈 最长时段)

    private func bottomFocusStatsGrid(isCompact: Bool) -> some View {
        HStack(spacing: 8) {
            statItemCard(
                icon: "timer",
                iconColor: AppSessionPalette.info,
                title: "专注总时长",
                value: totalFocusFormatted,
                isCompact: isCompact
            )

            statItemCard(
                icon: "target",
                iconColor: AppSessionPalette.alertLight,
                title: "专注时段",
                value: "\(daySessions.count) 次",
                isCompact: isCompact
            )

            statItemCard(
                icon: "flame.fill",
                iconColor: AppSessionPalette.statEmber,
                title: "专注效率",
                value: "\(focusEfficiencyPercentage)%",
                isCompact: isCompact
            )

            statItemCard(
                icon: "chart.line.uptrend.xyaxis",
                iconColor: AppSessionPalette.statGreen,
                title: "最长时段",
                value: "\(longestSessionMinutes) 分钟",
                isCompact: isCompact
            )
        }
    }

    private func statItemCard(
        icon: String,
        iconColor: Color,
        title: String,
        value: String,
        isCompact: Bool
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: isCompact ? 14 : 16, weight: .semibold))
                .foregroundStyle(iconColor)
                .frame(width: isCompact ? 28 : 32, height: isCompact ? 28 : 32)
                .background(iconColor.opacity(0.12))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(isFocusActive ? lightSubtextColor.opacity(0.85) : AppSurfaceTheme.secondaryText)
                Text(value)
                    .font(.system(size: isCompact ? 13 : 14.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isFocusActive ? lightTextColor : AppSurfaceTheme.primaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, isCompact ? 8 : 10)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isFocusActive ? Color.white.opacity(0.06) : Color.white.opacity(0.45))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(isFocusActive ? Color.white.opacity(0.08) : AppSessionPalette.border.opacity(0.30), lineWidth: 1)
        )
    }

    // MARK: - Task Selector (Integrated in Header)

    private func taskSelector(layout: CurrentSessionLayoutMetrics) -> some View {
        let selectorTitle = viewModel.selectedTaskTitle
            ?? (viewModel.availableTaskSelections.isEmpty
                ? "请先在“今日”里创建任务"
                : "请选择一个“今日”任务")
        let selectorOptions = viewModel.availableTaskSelections.map { selection in
            AppDropdownOption(
                value: selection,
                title: selection.selectorTitle,
                subtitle: selection.isCountUp ? "正计时" : "\(selection.estimatedMinutes) min"
            )
        }

        return HStack(spacing: 6) {
            AppDropdownField(
                selection: viewModel.selectedTaskSelection,
                selectedTitle: selectorTitle,
                options: selectorOptions,
                isInteractive: viewModel.canConfigureSession && !viewModel.availableTaskSelections.isEmpty,
                height: 36,
                cornerRadius: 12,
                fillColor: Color.white.opacity(0.65),
                strokeColor: AppSurfaceTheme.taskSelectorWarmBorder.opacity(0.50),
                textColor: viewModel.canConfigureSession && !viewModel.availableTaskSelections.isEmpty
                    ? AppSurfaceTheme.primaryText
                    : AppSurfaceTheme.taskSelectorWarmText,
                glyphColor: viewModel.canConfigureSession && !viewModel.availableTaskSelections.isEmpty
                    ? AppSurfaceTheme.taskSelectorWarmGlyph
                    : AppSurfaceTheme.taskSelectorWarmText.opacity(0.82),
                subtitleColor: AppSurfaceTheme.secondaryText,
                popoverTint: AppSurfacePalette.warmTintDeep
            ) { selection in
                viewModel.selectTask(selection)
                viewModel.intention = selection.activeTitle
                if !selection.isCountUp && selection.estimatedMinutes > 0 {
                    viewModel.setDurationMinutes(selection.estimatedMinutes)
                }
            }

            // Quick add task button
            Button {
                showCreateTaskSheet = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AppSessionPalette.alert)
                    .frame(width: 28, height: 28)
                    .background(AppSessionPalette.alert.opacity(0.12))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .help("新建今日任务")
            .popover(isPresented: $showCreateTaskSheet, arrowEdge: .bottom) {
                quickCreateTaskPopover
            }
        }
    }

    private var quickCreateTaskPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("新建今日任务")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            AppPromptedTextEditor(
                prompt: "输入任务名称...",
                text: $newQuickTaskTitle,
                fontSize: 14,
                cornerRadius: 12,
                horizontalInset: 12,
                verticalInset: 10
            )
            .frame(height: 70)

            HStack {
                Text("预估时长:")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                Button("15分") { newQuickTaskMinutes = 15; newQuickTaskIsCountUp = false }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(newQuickTaskMinutes == 15 && !newQuickTaskIsCountUp ? AppSessionPalette.alert.opacity(0.15) : Color.black.opacity(0.04))
                    .clipShape(Capsule())

                Button("25分") { newQuickTaskMinutes = 25; newQuickTaskIsCountUp = false }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(newQuickTaskMinutes == 25 && !newQuickTaskIsCountUp ? AppSessionPalette.alert.opacity(0.15) : Color.black.opacity(0.04))
                    .clipShape(Capsule())

                Button("45分") { newQuickTaskMinutes = 45; newQuickTaskIsCountUp = false }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(newQuickTaskMinutes == 45 && !newQuickTaskIsCountUp ? AppSessionPalette.alert.opacity(0.15) : Color.black.opacity(0.04))
                    .clipShape(Capsule())

                Button("正计时") { newQuickTaskIsCountUp = true }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(newQuickTaskIsCountUp ? AppSessionPalette.alert.opacity(0.15) : Color.black.opacity(0.04))
                    .clipShape(Capsule())
            }

            HStack {
                Button("取消") {
                    showCreateTaskSheet = false
                    newQuickTaskTitle = ""
                    newQuickTaskIsCountUp = false
                }
                .buttonStyle(.plain)
                .foregroundStyle(AppSurfaceTheme.secondaryText)

                Spacer()

                Button("添加并专注") {
                    viewModel.createAndSelectQuickTodayTask(
                        title: newQuickTaskTitle,
                        estimatedMinutes: newQuickTaskMinutes,
                        isCountUp: newQuickTaskIsCountUp
                    )
                    showCreateTaskSheet = false
                    newQuickTaskTitle = ""
                    newQuickTaskIsCountUp = false
                }
                .buttonStyle(.plain)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(lightTextColor)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(AppSessionPalette.alert)
                .clipShape(Capsule())
                .disabled(newQuickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(newQuickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
            }
        }
        .padding(16)
        .frame(width: 260)
    }

    // MARK: - Reflection Composer Overlay

    private func reflectionComposerOverlay(
        layout: CurrentSessionLayoutMetrics,
        availableWidth: CGFloat
    ) -> some View {
        let cardWidth: CGFloat = min(availableWidth - 48, 330)

        return ZStack {
            Color.black.opacity(0.22)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                Text("🥳")
                    .font(.system(size: 34))

                HStack(spacing: 8) {
                    reflectionMoodButton(
                        emoji: "🤩",
                        title: AppText.tr("Focused"),
                        mood: .focused
                    )
                    reflectionMoodButton(
                        emoji: "😐",
                        title: AppText.tr("Neutral"),
                        mood: .neutral
                    )
                    reflectionMoodButton(
                        emoji: "😞",
                        title: AppText.tr("Distracted"),
                        mood: .distracted
                    )
                }

                #if os(macOS)
                let capturedSummary = SystemAppPerceptionEngine.shared.activitiesSummaryForInterval(
                    from: viewModel.sessionOriginalStartedAt ?? Date().addingTimeInterval(-1800)
                )
                if !capturedSummary.isEmpty {
                    Button {
                        withAnimation {
                            if viewModel.sessionNotes.isEmpty {
                                viewModel.sessionNotes = capturedSummary
                            } else {
                                viewModel.sessionNotes += "\n\n" + capturedSummary
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10))
                                .foregroundStyle(AppSurfaceTheme.coralClay)
                            Text("填入跨 App 捕获的研读轨迹")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.coralClay)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(AppSurfaceTheme.coralClay.opacity(0.12))
                                .overlay(Capsule().stroke(AppSurfaceTheme.coralClay.opacity(0.25), lineWidth: 0.6))
                        )
                    }
                    .buttonStyle(.plain)
                }
                #endif

                AppPromptedTextEditor(
                    prompt: "可选地写下这次专注的感受。",
                    text: $viewModel.sessionNotes,
                    fontSize: 12,
                    cornerRadius: 12,
                    horizontalInset: 12,
                    verticalInset: 10
                )
                .frame(maxWidth: .infinity)
                .frame(height: 72)

                HStack(spacing: 8) {
                    Button("取消") {
                        viewModel.submitReflection()
                    }
                    .buttonStyle(
                        AppGlassButtonStyle(
                            cornerRadius: 12,
                            tint: AppSurfacePalette.warmTint,
                            horizontalPadding: 12,
                            verticalPadding: 7
                        )
                    )
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .frame(maxWidth: .infinity)

                    Button("再来一局") {
                        viewModel.submitReflectionAndContinueEpisode()
                    }
                    .buttonStyle(AppAccentButtonStyle(cornerRadius: 12))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(18)
            .frame(width: cardWidth)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(AppSurfaceTheme.porcelainWhite)

                    AppCardSurface(style: .elevated, cornerRadius: 22)
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(AppSurfaceTheme.outline.opacity(0.88), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.12), radius: 16, y: 6)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }

    private func reflectionMoodButton(
        emoji: String,
        title: String,
        mood: SessionReflectionMood
    ) -> some View {
        let isSelected = viewModel.selectedReflectionMood == mood

        return Button {
            viewModel.selectReflectionMood(mood)
        } label: {
            VStack(spacing: 4) {
                Text(emoji)
                    .font(.system(size: 20))

                Text(title)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        isSelected
                            ? AppSessionPalette.coralLight.opacity(0.18)
                            : Color.white.opacity(0.68)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(
                        isSelected
                            ? AppSessionPalette.alertSoft
                            : AppSurfaceTheme.outline.opacity(0.72),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Mathematical & Time Helpers (Item 1: 0点在上面 = -90°，12点在下面 = 90°)

    private func angle(forMinute minute: Int) -> Angle {
        // 00:00 (min 0) = -90° (Top)
        // 06:00 (min 360) = 0° (Right)
        // 12:00 (min 720) = 90° (Bottom)
        // 18:00 (min 1080) = 180° (Left)
        // 24:00 (min 1440) = 270° (Top)
        let deg = (Double(minute) / 1440.0) * 360.0 - 90.0
        return .degrees(deg)
    }

    private func minutesInDay(for date: Date) -> Int {
        let h = calendar.component(.hour, from: date)
        let m = calendar.component(.minute, from: date)
        return h * 60 + m
    }

    private var daySessions: [FocusSessionRecord] {
        viewModel.sessions(for: selectedDate).filter(\.wasCompleted)
    }

    private var totalFocusSeconds: Int {
        let completed = daySessions.reduce(0) { $0 + $1.durationSeconds }
        if calendar.isDateInToday(selectedDate) && isFocusActive {
            return completed + max(0, viewModel.totalElapsedFocusSeconds(at: now))
        }
        return completed
    }

    private var totalFocusFormatted: String {
        let secs = totalFocusSeconds
        let h = secs / 3600
        let m = (secs % 3600) / 60
        let s = secs % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }

    private var focusEfficiencyPercentage: Int {
        guard !daySessions.isEmpty else { return 100 }
        let completed = daySessions.filter(\.wasCompleted).count
        return max(0, min(100, Int(Double(completed) / Double(daySessions.count) * 100.0)))
    }

    private var longestSessionMinutes: Int {
        let maxSecs = daySessions.map(\.durationSeconds).max() ?? 0
        return max(0, maxSecs / 60)
    }

    private func focusSeconds(in period: DayTimePeriod, on date: Date) -> Int {
        var total = 0
        for s in viewModel.sessions(for: date).filter(\.wasCompleted) {
            let sMin = minutesInDay(for: s.startedAt)
            let eMin = minutesInDay(for: s.endedAt)
            let clampedStart = max(sMin, period.startMinute)
            let clampedEnd = min(eMin, period.endMinute)
            if clampedEnd > clampedStart {
                total += (clampedEnd - clampedStart) * 60
            }
        }
        return total
    }

    private func formatPeriodHM(seconds: Int) -> String {
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        return String(format: "%02d:%02d", h, m)
    }

    private func formatDatePill(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = AppTimeConfiguration.beijingTimeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private func handleStartButton() {
        if viewModel.selectedTaskSelection == nil {
            let trimmed = viewModel.intention.trimmingCharacters(in: .whitespacesAndNewlines)
            if let match = viewModel.availableTaskSelections.first(where: { $0.activeTitle.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }) {
                viewModel.selectTask(match)
            } else if let first = viewModel.availableTaskSelections.first {
                viewModel.selectTask(first)
            }
        }
        viewModel.startSession()
    }

    private var runtimeTimeRangeText: String {
        let formatter = DateFormatter()
        formatter.timeZone = AppTimeConfiguration.beijingTimeZone
        formatter.dateFormat = "HH:mm"
        let now = Date()
        let start: String
        let end: String
        if let snapshot = viewModel.sessionState.snapshot {
            start = formatter.string(from: snapshot.startedAt)
            if viewModel.isCountUpMode {
                return "\(start) ➔ 正计时进行中"
            }
            end = formatter.string(from: snapshot.startedAt.addingTimeInterval(TimeInterval(snapshot.plannedDurationSeconds)))
        } else {
            start = formatter.string(from: now)
            if viewModel.isCountUpMode {
                return "\(start) ➔ 正计时进行中"
            }
            end = formatter.string(from: now.addingTimeInterval(TimeInterval(viewModel.durationMinutes * 60)))
        }
        return "\(start) ➔ \(end)"
    }

    private var isBreakPhase: Bool {
        viewModel.sessionState.phase == .breakRunning || viewModel.sessionState.phase == .breakPaused
    }

    private var isResting: Bool {
        viewModel.intention == "休息" || isBreakPhase
    }

    private var isFocusActive: Bool {
        (viewModel.sessionState.phase == .focusing || viewModel.sessionState.phase == .focusPaused) && !isResting
    }

    private var isRunning: Bool {
        viewModel.sessionState.phase == .focusing || viewModel.sessionState.phase == .breakRunning
    }

    // MARK: - White Noise Controls

    private struct WhiteNoiseTrackItem: Identifiable, Hashable {
        let id: String
        let title: String
        let icon: String
    }

    private var whiteNoiseTracks: [WhiteNoiseTrackItem] {
        [
            WhiteNoiseTrackItem(id: "Light Rain Falling on Forest Floor.mp3", title: "林间小雨", icon: "cloud.rain.fill"),
            WhiteNoiseTrackItem(id: "Ocean Waves.mp3", title: "海浪", icon: "water.waves"),
            WhiteNoiseTrackItem(id: "Clock Ticking.wav", title: "时钟滴答", icon: "clock.fill"),
            WhiteNoiseTrackItem(id: "Peaceful Wind Atop a Hill.mp3", title: "山顶微风", icon: "wind"),
            WhiteNoiseTrackItem(id: "Thunder in the Woods.mp3", title: "林中雷声", icon: "cloud.bolt.rain.fill"),
            WhiteNoiseTrackItem(id: "Duskfall on a River.mp3", title: "河畔黄昏", icon: "sun.horizon.fill"),
            WhiteNoiseTrackItem(id: "Mountain Atmosphere.mp3", title: "山间氛围", icon: "mountain.2.fill"),
            WhiteNoiseTrackItem(id: "Kitchen Timer.wav", title: "厨房计时器", icon: "timer"),
            WhiteNoiseTrackItem(id: "Gong.mp3", title: "铜锣", icon: "bell.fill"),
        ]
    }

    private var currentWhiteNoiseTitle: String {
        guard preferencesStore.preferences.backgroundSoundEnabled else {
            return "已静音"
        }
        let activeName = isBreakPhase ? preferencesStore.preferences.breakSoundName : preferencesStore.preferences.sessionSoundName
        if let track = whiteNoiseTracks.first(where: { $0.id == activeName }) {
            return track.title
        }
        let baseName = URL(fileURLWithPath: activeName).deletingPathExtension().lastPathComponent
        return baseName.replacingOccurrences(of: "_", with: " ")
    }

    @ViewBuilder
    private var whiteNoisePopoverContent: some View {
        let activeSoundName = isBreakPhase ? preferencesStore.preferences.breakSoundName : preferencesStore.preferences.sessionSoundName
        let currentVolume = isBreakPhase ? preferencesStore.preferences.breakSoundVolume : preferencesStore.preferences.sessionSoundVolume
        let isEnabled = preferencesStore.preferences.backgroundSoundEnabled

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                HStack(spacing: 6) {
                    Image(systemName: "waveform")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AppSurfaceTheme.coralClay)
                    Text("白噪音氛围")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.primary)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { preferencesStore.preferences.backgroundSoundEnabled },
                    set: { preferencesStore.setBackgroundSoundEnabled($0) }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("音量")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.secondary)
                    Spacer()
                    Text("\(Int(currentVolume * 100))%")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.secondary)
                }

                HStack(spacing: 8) {
                    Image(systemName: "speaker.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.secondary.opacity(0.7))

                    Slider(
                        value: Binding(
                            get: { currentVolume },
                            set: { val in
                                if isBreakPhase {
                                    preferencesStore.updateBreakSoundVolume(val)
                                } else {
                                    preferencesStore.updateSessionSoundVolume(val)
                                }
                            }
                        ),
                        in: 0...1
                    )
                    .disabled(!isEnabled)

                    Image(systemName: "speaker.wave.3.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(isEnabled ? Color.primary : Color.secondary.opacity(0.5))
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
            )

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("环境声音")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.secondary)

                VStack(spacing: 2) {
                    ForEach(whiteNoiseTracks) { track in
                        let isSelected = track.id == activeSoundName
                        Button {
                            if !isEnabled {
                                preferencesStore.setBackgroundSoundEnabled(true)
                            }
                            if isBreakPhase {
                                preferencesStore.updateBreakSoundName(track.id)
                            } else {
                                preferencesStore.updateSessionSoundName(track.id)
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: track.icon)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(isSelected && isEnabled ? AppSurfaceTheme.coralClay : Color.secondary)
                                    .frame(width: 18)

                                Text(track.title)
                                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular, design: .rounded))
                                    .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.85))

                                Spacer()

                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(isEnabled ? AppSurfaceTheme.coralClay : Color.secondary)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isSelected ? AppSurfaceTheme.coralClay.opacity(0.20) : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 250)
    }
}

// MARK: - Diagonal Hatch Pattern

private struct DiagonalHatchPattern: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let step: CGFloat = 6
        let total = rect.width + rect.height
        var x: CGFloat = -rect.height
        while x < total {
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.maxY))
            x += step
        }
        return path
    }
}

// MARK: - Focus Skyline Session Block (Activity Peak Shape matching reference)

struct FocusSkylineSessionBlock: View {
    let width: CGFloat
    let periodColor: Color
    var isPulse: Bool = false

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // 1. Solid Base Body (fills the 18pt track height at bottom)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(periodColor)
                .frame(width: width, height: 18)

            // 2. Protruding Activity Pill Peaks (rising up to 28-34pt)
            if width < 12 {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(periodColor)
                    .frame(width: width, height: 26)
            } else {
                let numPeaks = max(2, min(8, Int(width / 11.0)))
                let peakSpacing: CGFloat = 1.8
                let totalSpacing = CGFloat(numPeaks - 1) * peakSpacing
                let peakW = max(4.5, (width - totalSpacing) / CGFloat(numPeaks))

                HStack(alignment: .bottom, spacing: peakSpacing) {
                    ForEach(0..<numPeaks, id: \.self) { k in
                        let heights: [CGFloat] = [29, 33, 28, 32, 30, 34]
                        let h = heights[k % heights.count]
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(periodColor)
                            .frame(width: peakW, height: h)
                    }
                }
            }
        }
        .frame(width: width, height: 34, alignment: .bottom)
        .shadow(color: periodColor.opacity(0.38), radius: isPulse ? 3.5 : 2.0, y: 1.0)
    }
}
