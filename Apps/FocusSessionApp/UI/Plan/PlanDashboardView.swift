import Charts
import SwiftUI
#if os(macOS)
import AppKit
#endif

struct PlanDashboardView: View {
    @ObservedObject private var viewModel: PlanViewModel
    @ObservedObject private var tasksViewModel: TasksViewModel
    @ObservedObject private var preferencesStore: AppPreferencesStore
    @State private var expandedGoalIDs: Set<UUID> = []
    @State private var isNoMansLandExpanded = false
    @State private var draggedGoalID: UUID?
    @State private var draggedGoalTranslation: CGFloat = 0
    @State private var draggedSubtaskID: UUID?
    @State private var draggedSubtaskTranslation: CGFloat = 0
    @State private var goalRowFrames: [UUID: CGRect] = [:]
    @State private var dragStartFrames: [UUID: CGRect] = [:]
    @State private var subtaskCardFrames: [UUID: CGRect] = [:]
    @State private var subtaskDragStartFrames: [UUID: CGRect] = [:]
    @State private var isMilestonesPopoverPresented = false
    @State private var newMilestoneTitle = ""
    @State private var newMilestoneDate = Date()
    @State private var goalRowCenters: [String: CGFloat] = [:]
    private let leftColumnWidth: CGFloat = 110
    private let goalListCoordinateSpace = "plan-goal-list"

    init(
        viewModel: PlanViewModel = PlanViewModel(defaultMonthSpan: 12),
        tasksViewModel: TasksViewModel = TasksViewModel(),
        preferencesStore: AppPreferencesStore = AppPreferencesStore()
    ) {
        _viewModel = ObservedObject(wrappedValue: viewModel)
        _tasksViewModel = ObservedObject(wrappedValue: tasksViewModel)
        _preferencesStore = ObservedObject(wrappedValue: preferencesStore)
    }

    var body: some View {
        ZStack {
            AppCanvasBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    headerRow
                    timelineSection
                    goalsSection
                }
                .padding(.horizontal, 32)
                .padding(.top, 28)
                .padding(.bottom, 36)
            }
            .scrollDisabled(draggedGoalID != nil || draggedSubtaskID != nil)
            .coordinateSpace(name: goalListCoordinateSpace)
            .onPreferenceChange(GoalRowFramePreferenceKey.self) { updatedFrames in
                guard draggedGoalID == nil else { return }
                goalRowFrames = updatedFrames
            }
            .onPreferenceChange(SubtaskCardFramePreferenceKey.self) { updatedFrames in
                guard draggedSubtaskID == nil else { return }
                subtaskCardFrames = updatedFrames
            }
            .onAppear {
                viewModel.load()
                applyGoalSubtaskLaunchPreference()
            }
        }
        .sheet(isPresented: goalSheetBinding) {
            goalComposerSheet
        }
        .sheet(isPresented: subtaskSheetBinding) {
            subtaskComposerSheet
        }
    }

    private var goalSheetBinding: Binding<Bool> {
        Binding(
            get: { viewModel.isPresentingGoalSheet },
            set: { isPresented in
                if !isPresented {
                    viewModel.dismissGoalSheet()
                }
            }
        )
    }

    private var subtaskSheetBinding: Binding<Bool> {
        Binding(
            get: { viewModel.isPresentingSubtaskSheet },
            set: { isPresented in
                if !isPresented {
                    viewModel.dismissSubtaskSheet()
                }
            }
        )
    }

    private var goalSubtaskGridColumns: [GridItem] {
        [
            GridItem(.adaptive(minimum: 112, maximum: 132), spacing: 6, alignment: .top)
        ]
    }

    private var goalStatusColumns: [GridItem] {
        [
            GridItem(.adaptive(minimum: 118, maximum: 148), spacing: 8, alignment: .top)
        ]
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 16) {
            Text("Plan")
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            Spacer(minLength: 20)

            Button("Create") {
                viewModel.presentCreateSheet()
            }
            .buttonStyle(AppAccentButtonStyle())
        }
    }

    private var timelineSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                timelineHeaderPrimaryRow
                timelineHeaderCompactRow
            }

            #if os(iOS)
            timelineScaleControl
            #endif

            chartCard
        }
    }

    private var timelineHeaderPrimaryRow: some View {
        HStack(alignment: .center, spacing: 12) {
            timelineHeaderTitle

            Spacer(minLength: 20)

            timelineHeaderControls
        }
    }

    private var timelineHeaderCompactRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            timelineHeaderTitle
            timelineHeaderControls
        }
    }

    private var timelineHeaderTitle: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("Timeline")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)
                .fixedSize(horizontal: true, vertical: false)

            milestoneHeaderButton
        }
    }

    private var timelineHeaderControls: some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                viewModel.shiftTimeline(by: -1)
            } label: {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(AppGlassButtonStyle())

            Text(periodTitle)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.9)
                .frame(maxWidth: .infinity)

            Button {
                viewModel.shiftTimeline(by: 1)
            } label: {
                Image(systemName: "chevron.right")
            }
            .buttonStyle(AppGlassButtonStyle())

            timelineViewModePicker

            Button("Today") {
                viewModel.jumpToToday()
            }
            .buttonStyle(AppGlassButtonStyle())
        }
    }

    private var timelineViewModePicker: some View {
        HStack(spacing: 2) {
            ForEach(PlanTimelineViewMode.allCases) { mode in
                let isSelected = viewModel.timelineViewMode == mode
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.setTimelineViewMode(mode)
                    }
                } label: {
                    Text(mode.rawValue)
                        .font(.system(size: 13, weight: isSelected ? .bold : .medium, design: .rounded))
                        .foregroundStyle(isSelected ? AppSurfaceTheme.primaryText : AppSurfaceTheme.secondaryText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? Color.white.opacity(0.86) : Color.clear)
                                .shadow(
                                    color: isSelected ? Color.black.opacity(0.08) : Color.clear,
                                    radius: 2,
                                    y: 1
                                )
                        )
                }
                .buttonStyle(.plain)
                .help("切换至\(mode.rawValue)视图")
            }
        }
        .padding(3)
        .background(
            AppGlassRoundedSurface(
                cornerRadius: 16,
                tint: AppSurfacePalette.warmTint
            )
        )
    }

    #if os(iOS)
    private var timelineScaleControl: some View {
        HStack(spacing: 8) {
            ForEach([1, 3, 6, 12], id: \.self) { monthSpan in
                let isSelected = viewModel.visibleMonthSpanForPresentation == monthSpan

                Button {
                    viewModel.setTimelineMonthSpan(monthSpan)
                } label: {
                    Text(AppText.format("%dM", monthSpan))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(
                            isSelected
                                ? AppSurfaceTheme.primaryText
                                : AppSurfaceTheme.secondaryText
                        )
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            Group {
                                if isSelected {
                                    AppGlassRoundedSurface(
                                        cornerRadius: 16,
                                        tint: AppControlPalette.segmentSelected
                                    )
                                } else {
                                    AppCardSurface(style: .soft, cornerRadius: 16)
                                }
                            }
                        )
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)
        }
    }
    #endif

    private var chartCard: some View {
        GeometryReader { geometry in
            let chartViewportWidth = max(geometry.size.width - leftColumnWidth - 32, 1)

            HStack(alignment: .top, spacing: 0) {
                timelineTaskColumn
                    .frame(width: leftColumnWidth, height: chartCardHeight, alignment: .topLeading)

                Rectangle()
                    .fill(AppSurfaceTheme.outline.opacity(0.35))
                    .frame(width: 1, height: chartCardHeight)

                TimelineHorizontalScrollContainer {
                    let contentW = chartContentWidth(forVisibleWidth: chartViewportWidth)

                    VStack(alignment: .leading, spacing: 0) {
                        milestoneTimelineRuler(width: contentW)

                        Chart {
                            goalBars
                            todayRule
                            milestoneRules
                        }
                        .chartOverlay { proxy in
                            GeometryReader { plotGeometry in
                                chartInteractionOverlay(proxy: proxy, geometry: plotGeometry)
                            }
                        }
                        .onPreferenceChange(GoalRowCentersPreferenceKey.self) { centers in
                            DispatchQueue.main.async {
                                viewModel.updateTimelineGoalRowCenters(centers)
                            }
                        }
                        .chartPlotStyle { plotContent in
                            plotContent
                                .padding(.top, 24)
                                .padding(.bottom, 14)
                        }
                        .chartXAxis { chartXAxis }
                        .chartYAxis(.hidden)
                        .chartYScale(domain: viewModel.timelineGoals.map(\.timelineRowID))
                        .chartYScale(range: .plotDimension(startPadding: 20, endPadding: 64))
                        .chartXScale(domain: viewModel.visibleWindow.start ... viewModel.visibleWindow.end)
                        .frame(
                            width: contentW,
                            height: chartHeight
                        )
                        .padding(.horizontal, 16)
                        .padding(.top, PlanTimelinePresentation.timelineCardTopPadding)
                        .padding(.bottom, PlanTimelinePresentation.timelineCardBottomPadding)
                    }
                }
            }
        }
        .frame(height: chartCardHeight)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    @ViewBuilder
    private var timelineTaskColumn: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(viewModel.timelineGoals.enumerated()), id: \.element.id) { index, goal in
                let rowCenterY = viewModel.timelineGoalRowCenters[goal.timelineRowID] ?? defaultRowCenter(forIndex: index)

                Text(goal.title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 18)
                    .position(x: leftColumnWidth / 2, y: rowCenterY)
            }
        }
        .frame(width: leftColumnWidth)
    }

    private func defaultRowCenter(forIndex index: Int) -> CGFloat {
        let count = max(viewModel.timelineGoals.count, 1)
        let topBase = rulerHeight + 12 + PlanTimelinePresentation.timelineCardTopPadding + 24 + 20
        let availableH = max(chartHeight - 38 - 84, 40)
        let step = availableH / CGFloat(count)
        return topBase + (CGFloat(index) + 0.5) * step
    }

    @AxisContentBuilder
    private var chartXAxis: some AxisContent {
        if chartAxisDetailLevel == .monthsAndWeeks || chartAxisDetailLevel == .monthsWeeksAndDays {
            AxisMarks(position: .top, values: .stride(by: .weekOfYear)) { _ in
                AxisGridLine(
                    stroke: StrokeStyle(lineWidth: 0.8, dash: [4, 4])
                )
                .foregroundStyle(AppPlanPalette.gridLine.opacity(0.34))
            }
        }

        if chartAxisDetailLevel == .monthsWeeksAndDays {
            AxisMarks(position: .top, values: .stride(by: .day, count: 3)) { _ in
                AxisGridLine(
                    stroke: StrokeStyle(lineWidth: 0.6, dash: [2, 5])
                )
                .foregroundStyle(AppPlanPalette.gridLine.opacity(0.22))
            }
        }

        AxisMarks(position: .top, values: .stride(by: .month)) { value in
            AxisGridLine(
                stroke: StrokeStyle(lineWidth: 1)
            )
            .foregroundStyle(AppPlanPalette.gridLine.opacity(0.78))
            AxisTick()
            AxisValueLabel {
                if let date = value.as(Date.self) {
                    Text(PlanTimelinePresentation.monthAxisLabel(for: date))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.clear)
                        .frame(height: 0)
                        .padding(.top, PlanTimelinePresentation.monthAxisLabelTopPadding)
                }
            }
        }
    }

    @ChartContentBuilder
    private var goalBars: some ChartContent {
        ForEach(viewModel.timelineGoals) { goal in
            let placement = PlanTimelinePresentation.labelPlacement(
                for: goal,
                within: viewModel.visibleWindow
            )
            RectangleMark(
                xStart: .value("Start", goal.startAt),
                xEnd: .value("End", goal.endAt),
                y: .value("Goal", goal.timelineRowID)
            )
            .clipShape(Capsule())
            .foregroundStyle(statusColor(for: goal.status).opacity(0.18))
            .annotation(
                position: annotationPosition(for: placement),
                alignment: annotationAlignment(for: placement),
                spacing: 8
            ) {
                goalBarLabel(goal, placement: placement)
            }

            if let fillEnd = goalProgressFillEnd(for: goal) {
                RectangleMark(
                    xStart: .value("Start", goal.startAt),
                    xEnd: .value("End", fillEnd),
                    y: .value("Goal", goal.timelineRowID)
                )
                .clipShape(Capsule())
                .foregroundStyle(statusColor(for: goal.status).opacity(0.52))
            }

            goalTimelineStatusMarker(for: goal)
        }
    }

    private func timelineRuleAlignment(for date: Date) -> Alignment {
        let start = viewModel.visibleWindow.start.timeIntervalSinceReferenceDate
        let end = viewModel.visibleWindow.end.timeIntervalSinceReferenceDate
        let current = date.timeIntervalSinceReferenceDate
        guard end > start else { return .center }
        let progress = (current - start) / (end - start)
        if progress > 0.88 {
            return .trailing
        } else if progress < 0.12 {
            return .leading
        } else {
            return .center
        }
    }

    @ChartContentBuilder
    private var todayRule: some ChartContent {
        if viewModel.referenceDate >= viewModel.visibleWindow.start && viewModel.referenceDate <= viewModel.visibleWindow.end {
            RuleMark(x: .value("Today", viewModel.referenceDate))
                .foregroundStyle(AppPlanPalette.today)
                .lineStyle(StrokeStyle(lineWidth: 2.5))
        }
    }

    // MARK: - Milestone Anti-Collision Lane Allocation

    private var milestoneLanes: [UUID: Int] {
        let visible = viewModel.milestones.filter {
            $0.isEnabled &&
            $0.date >= viewModel.visibleWindow.start &&
            $0.date <= viewModel.visibleWindow.end
        }.sorted { $0.date < $1.date }
        guard !visible.isEmpty else { return [:] }

        let windowStart = viewModel.visibleWindow.start
        let windowEnd = viewModel.visibleWindow.end
        let windowDuration = max(86400.0 * 30.0, windowEnd.timeIntervalSince(windowStart))
        let estimatedWidth: CGFloat = 800.0
        let minCollisionSeconds = Double(165.0 / estimatedWidth) * windowDuration

        var lanes: [UUID: Int] = [:]
        var laneLastDates: [Date] = []
        let today = viewModel.referenceDate
        let isTodayVisible = today >= windowStart && today <= windowEnd

        for milestone in visible {
            var assignedLane: Int? = nil

            for laneIdx in 0..<laneLastDates.count {
                let lastDate = laneLastDates[laneIdx]
                guard milestone.date.timeIntervalSince(lastDate) >= minCollisionSeconds else {
                    continue
                }
                if laneIdx == 0 && isTodayVisible && abs(milestone.date.timeIntervalSince(today)) < minCollisionSeconds {
                    continue
                }
                assignedLane = laneIdx
                laneLastDates[laneIdx] = milestone.date
                break
            }

            if let lane = assignedLane {
                lanes[milestone.id] = lane
            } else {
                if laneLastDates.isEmpty && isTodayVisible && abs(milestone.date.timeIntervalSince(today)) < minCollisionSeconds {
                    laneLastDates.append(today)
                    lanes[milestone.id] = 1
                    laneLastDates.append(milestone.date)
                } else {
                    let newLane = laneLastDates.count
                    lanes[milestone.id] = newLane
                    laneLastDates.append(milestone.date)
                }
            }
        }

        return lanes
    }

    private var maxMilestoneLane: Int {
        let visibleMilestones = viewModel.milestones.filter { milestone in
            milestone.isEnabled &&
            milestone.date >= viewModel.visibleWindow.start &&
            milestone.date <= viewModel.visibleWindow.end
        }
        let lanes = milestoneLanes
        return visibleMilestones.compactMap { lanes[$0.id] }.max() ?? 0
    }

    @ChartContentBuilder
    private var milestoneRules: some ChartContent {
        let visibleMilestones = viewModel.milestones.filter { milestone in
            milestone.isEnabled &&
            milestone.date >= viewModel.visibleWindow.start &&
            milestone.date <= viewModel.visibleWindow.end
        }
        ForEach(visibleMilestones) { milestone in
            RuleMark(x: .value("Milestone", milestone.date))
                .foregroundStyle(AppPlanPalette.milestone)
                .lineStyle(StrokeStyle(lineWidth: 1.8, dash: [5, 4]))
        }
    }

    // MARK: - Milestone Timeline Ruler Above Gantt Chart

    private var rulerHeight: CGFloat {
        let hasMilestones = viewModel.milestones.contains {
            $0.isEnabled && $0.date >= viewModel.visibleWindow.start && $0.date <= viewModel.visibleWindow.end
        }
        return hasMilestones ? 74 : 38
    }

    @ViewBuilder
    private func milestoneTimelineRuler(width: CGFloat) -> some View {
        let visibleMilestones = viewModel.milestones.filter {
            $0.isEnabled &&
            $0.date >= viewModel.visibleWindow.start &&
            $0.date <= viewModel.visibleWindow.end
        }.sorted { $0.date < $1.date }

        let hasMilestones = !visibleMilestones.isEmpty
        let axisY: CGFloat = hasMilestones ? 52 : 18
        let notchY: CGFloat = 32
        let cardCenters = calculateMilestoneCardCenters(
            milestones: visibleMilestones,
            plotLeading: 0,
            plotWidth: width
        )

        ZStack(alignment: .topLeading) {
            // 1. Connector lines from notch tip to glowing dots
            if hasMilestones {
                ForEach(visibleMilestones) { milestone in
                    if let cardCenterX = cardCenters[milestone.id] {
                        let dotX = timelineXPosition(
                            for: milestone.date,
                            plotLeading: 0,
                            plotWidth: width
                        )
                        milestoneConnectorPath(
                            from: cardCenterX,
                            notchY: notchY,
                            to: dotX,
                            dotY: axisY
                        )
                        .stroke(
                            AppPlanPalette.milestoneDeep.opacity(0.70),
                            style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round)
                        )
                    }
                }
            }

            // 2. Horizontal timeline axis line
            Path { p in
                p.move(to: CGPoint(x: 0, y: axisY))
                p.addLine(to: CGPoint(x: width, y: axisY))
            }
            .stroke(
                AppPlanPalette.gridLine.opacity(0.78),
                lineWidth: 1.2
            )

            // 3. Month / day tick dots & labels
            if viewModel.isMonthView {
                ForEach(visibleDaysInMonth, id: \.self) { dayDate in
                    let dayX = timelineXPosition(
                        for: dayDate,
                        plotLeading: 0,
                        plotWidth: width
                    )

                    Circle()
                        .fill(AppPlanPalette.gridLine)
                        .frame(width: 4, height: 4)
                        .position(x: dayX, y: axisY)

                    let dayNum = Calendar.autoupdatingCurrent.component(.day, from: dayDate)
                    Text("\(dayNum)日")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .position(x: dayX, y: axisY + 14)
                }
            } else {
                ForEach(visibleMonths, id: \.self) { monthDate in
                    let monthX = timelineXPosition(
                        for: monthDate,
                        plotLeading: 0,
                        plotWidth: width
                    )

                    Circle()
                        .fill(AppPlanPalette.gridLine)
                        .frame(width: 4, height: 4)
                        .position(x: monthX, y: axisY)

                    let monthNum = Calendar.autoupdatingCurrent.component(.month, from: monthDate)
                    Text("\(monthNum)月")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .position(x: monthX, y: axisY + 14)
                }
            }

            // 4. Milestone glowing dots on axis
            ForEach(visibleMilestones) { milestone in
                let dotX = timelineXPosition(
                    for: milestone.date,
                    plotLeading: 0,
                    plotWidth: width
                )

                Circle()
                    .fill(AppPlanPalette.milestoneLight.opacity(0.32))
                    .frame(width: 14, height: 14)
                    .position(x: dotX, y: axisY)

                Circle()
                    .fill(AppPlanPalette.milestoneDeep)
                    .frame(width: 6, height: 6)
                    .position(x: dotX, y: axisY)
            }

            // 5. Milestone cards & notch triangles
            if hasMilestones {
                ForEach(visibleMilestones) { milestone in
                    if let cardCenterX = cardCenters[milestone.id] {
                        VStack(spacing: 0) {
                            milestoneRulerCard(for: milestone)

                            DownwardPointerTriangle()
                                .fill(AppPlanPalette.milestoneDeep)
                                .frame(width: 8, height: 4)
                        }
                        .position(x: cardCenterX, y: 16)
                        .onTapGesture {
                            isMilestonesPopoverPresented = true
                        }
                    }
                }
            }
        }
        .frame(width: width, height: rulerHeight)
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }

    private func milestoneRulerCard(for milestone: PlanMilestone) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(milestone.title)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.invertedText)
                .lineLimit(1)

            Text(milestoneRulerSubtitle(for: milestone))
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.invertedText.opacity(0.88))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AppPlanPalette.milestoneLight,
                            AppPlanPalette.milestoneDeep
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(AppSurfaceTheme.invertedText.opacity(0.28), lineWidth: 0.8)
        )
        .shadow(color: AppPlanPalette.milestoneDeep.opacity(0.35), radius: 3, x: 0, y: 1.5)
    }

    private func milestoneRulerSubtitle(for milestone: PlanMilestone) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM.dd"
        let dateStr = formatter.string(from: milestone.date)
        let days = viewModel.daysRemaining(to: milestone.date)
        let countStr: String = {
            if days > 0 {
                return "\(days)天后"
            } else if days == 0 {
                return "今天"
            } else {
                return "逾期\(abs(days))天"
            }
        }()
        return "\(dateStr) · \(countStr)"
    }

    private var visibleDaysInMonth: [Date] {
        let calendar = Calendar.autoupdatingCurrent
        var days: [Date] = []
        var current = viewModel.visibleWindow.start
        while current <= viewModel.visibleWindow.end {
            let dayNum = calendar.component(.day, from: current)
            if dayNum == 1 || dayNum % 5 == 0 {
                days.append(current)
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: current) else { break }
            current = next
        }
        return days
    }

    private var visibleMonths: [Date] {
        let calendar = Calendar.autoupdatingCurrent
        var months: [Date] = []
        var current = viewModel.visibleWindow.start
        while current <= viewModel.visibleWindow.end {
            let comps = calendar.dateComponents([.year, .month], from: current)
            if let monthStart = calendar.date(from: comps), !months.contains(monthStart) {
                months.append(monthStart)
            }
            guard let next = calendar.date(byAdding: .month, value: 1, to: current) else { break }
            current = next
        }
        return months
    }

    private func timelineXPosition(for date: Date, plotLeading: CGFloat, plotWidth: CGFloat) -> CGFloat {
        let start = viewModel.visibleWindow.start.timeIntervalSinceReferenceDate
        let end = viewModel.visibleWindow.end.timeIntervalSinceReferenceDate
        let current = date.timeIntervalSinceReferenceDate
        guard end > start else { return plotLeading }
        let fraction = (current - start) / (end - start)
        return plotLeading + CGFloat(max(0, min(1, fraction))) * plotWidth
    }

    private func calculateMilestoneCardCenters(
        milestones: [PlanMilestone],
        plotLeading: CGFloat,
        plotWidth: CGFloat
    ) -> [UUID: CGFloat] {
        guard !milestones.isEmpty else { return [:] }
        let minSpacing: CGFloat = 136
        let minX = plotLeading + 60
        let maxX = plotLeading + plotWidth - 60

        var centers: [(id: UUID, x: CGFloat)] = milestones.map {
            ($0.id, min(maxX, max(minX, timelineXPosition(for: $0.date, plotLeading: plotLeading, plotWidth: plotWidth))))
        }

        if centers.count > 1 {
            for _ in 0..<6 {
                for i in 1..<centers.count {
                    let diff = centers[i].x - centers[i-1].x
                    if diff < minSpacing {
                        let push = (minSpacing - diff) / 2
                        centers[i-1].x = max(minX, centers[i-1].x - push)
                        centers[i].x = min(maxX, centers[i].x + push)
                    }
                }
            }
        }

        var result: [UUID: CGFloat] = [:]
        for item in centers {
            result[item.id] = item.x
        }
        return result
    }

    private func milestoneConnectorPath(from notchX: CGFloat, notchY: CGFloat, to dotX: CGFloat, dotY: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: notchX, y: notchY))
            if abs(notchX - dotX) < 4 {
                p.addLine(to: CGPoint(x: dotX, y: dotY))
            } else {
                let midY = notchY + (dotY - notchY) * 0.5
                let cornerRadius: CGFloat = 6
                let isMovingRight = dotX > notchX
                let r = min(cornerRadius, abs(dotX - notchX) / 2, (dotY - notchY) / 4)

                p.addLine(to: CGPoint(x: notchX, y: midY - r))
                p.addQuadCurve(
                    to: CGPoint(x: isMovingRight ? notchX + r : notchX - r, y: midY),
                    control: CGPoint(x: notchX, y: midY)
                )
                p.addLine(to: CGPoint(x: isMovingRight ? dotX - r : dotX + r, y: midY))
                p.addQuadCurve(
                    to: CGPoint(x: dotX, y: midY + r),
                    control: CGPoint(x: dotX, y: midY)
                )
                p.addLine(to: CGPoint(x: dotX, y: dotY))
            }
        }
    }

    private var milestoneHeaderButton: some View {
        Button {
            isMilestonesPopoverPresented.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "flag.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(
                        viewModel.milestones.isEmpty
                            ? AppSurfaceTheme.secondaryText
                            : AppPlanPalette.milestone
                    )

                if !viewModel.milestones.isEmpty {
                    Text("\(viewModel.milestones.filter(\.isEnabled).count)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(AppPlanPalette.milestoneText)
                }
            }
            .padding(.horizontal, viewModel.milestones.isEmpty ? 8 : 9)
            .padding(.vertical, 5)
            .background(
                AppGlassCapsuleSurface(
                    tint: viewModel.milestones.isEmpty
                        ? nil
                        : AppPlanPalette.milestone.opacity(0.12)
                )
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        viewModel.milestones.isEmpty
                            ? AppSurfaceTheme.sandBorder
                            : AppPlanPalette.milestone.opacity(0.35),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.06), radius: 3, x: 0, y: 1)
        }
        .buttonStyle(.plain)
        .help("关键时间节点")
        .popover(isPresented: $isMilestonesPopoverPresented, arrowEdge: .bottom) {
            milestonesPopoverView
        }
    }

    private var milestoneFloatingButton: some View {
        milestoneHeaderButton
    }

    private var milestonesPopoverView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "flag.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AppPlanPalette.milestone)
                Text("关键时间节点")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                Spacer()
                if !viewModel.milestones.isEmpty {
                    Text("\(viewModel.milestones.count) 个节点")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(AppGlassCapsuleSurface())
                }
            }

            Text("在甘特图中以红色虚线标出关键节点，清晰把控冲刺节奏。")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.secondaryText)

            Divider()

            if viewModel.milestones.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "flag.badge.ellipsis")
                        .font(.system(size: 24))
                        .foregroundStyle(AppPlanPalette.milestone.opacity(0.6))
                        .padding(.top, 4)
                    Text("暂无标记的关键节点")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                    Text("可添加如「国考」「考研」「毕业答辩」等关键日期")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 8) {
                        ForEach(viewModel.milestones) { milestone in
                            milestoneRow(milestone)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 180)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("添加新节点")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                HStack(spacing: 6) {
                    presetChip(title: "国考", month: 11, day: 28)
                    presetChip(title: "考研", month: 12, day: 26)
                    presetChip(title: "期末考", month: 1, day: 15)
                }

                HStack(spacing: 8) {
                    TextField("节点名称", text: $newMilestoneTitle)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .onSubmit {
                            commitAddMilestone()
                        }

                    DatePicker("", selection: $newMilestoneDate, displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                }

                Button {
                    commitAddMilestone()
                } label: {
                    HStack {
                        Spacer()
                        Image(systemName: "plus")
                        Text("标记到甘特图")
                        Spacer()
                    }
                }
                .buttonStyle(AppAccentButtonStyle())
                .disabled(newMilestoneTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .frame(width: 330)
        .onAppear {
            if newMilestoneTitle.isEmpty {
                newMilestoneDate = defaultMilestoneDate()
            }
        }
    }

    private func milestoneRow(_ milestone: PlanMilestone) -> some View {
        HStack(spacing: 8) {
            Button {
                viewModel.toggleMilestone(id: milestone.id)
            } label: {
                Image(systemName: milestone.isEnabled ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13))
                    .foregroundStyle(
                        milestone.isEnabled
                            ? AppPlanPalette.milestone
                            : AppSurfaceTheme.tertiaryText
                    )
            }
            .buttonStyle(.plain)
            .help(milestone.isEnabled ? "在甘特图中隐藏" : "在甘特图中显示")

            VStack(alignment: .leading, spacing: 2) {
                Text(milestone.title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(milestone.isEnabled ? AppSurfaceTheme.primaryText : AppSurfaceTheme.tertiaryText)
                Text(viewModel.formattedFullDate(for: milestone.date))
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }

            Spacer(minLength: 4)

            let days = viewModel.daysRemaining(to: milestone.date)
            let countdownText = viewModel.formattedCountdown(for: milestone)
            Text(countdownText)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(
                    days >= 0
                        ? AppPlanPalette.milestoneText
                        : AppSurfaceTheme.secondaryText
                )
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(
                            days >= 0
                                ? AppPlanPalette.milestone.opacity(0.12)
                                : Color.gray.opacity(0.12)
                        )
                )

            Button {
                viewModel.jumpToDate(milestone.date)
            } label: {
                Image(systemName: "scope")
                    .font(.system(size: 11))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }
            .buttonStyle(.plain)
            .help("在甘特图中聚焦")

            Button {
                viewModel.deleteMilestone(id: milestone.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
            }
            .buttonStyle(.plain)
            .help("删除节点")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(AppCardSurface(style: .soft, cornerRadius: 8))
    }

    private func presetChip(title: String, month: Int, day: Int) -> some View {
        Button {
            newMilestoneTitle = title
            let cal = Calendar.autoupdatingCurrent
            let currentYear = cal.component(.year, from: Date())
            var components = DateComponents()
            components.year = currentYear
            components.month = month
            components.day = day
            components.hour = 9
            if let date = cal.date(from: components) {
                newMilestoneDate = date
            }
        } label: {
            HStack(spacing: 2) {
                Image(systemName: "flag.fill")
                    .font(.system(size: 8))
                Text("\(title) (\(month)/\(day))")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(AppPlanPalette.milestone.opacity(0.12))
            )
            .foregroundStyle(AppPlanPalette.milestoneText)
        }
        .buttonStyle(.plain)
    }

    private func defaultMilestoneDate() -> Date {
        let cal = Calendar.autoupdatingCurrent
        let year = cal.component(.year, from: Date())
        var components = DateComponents()
        components.year = year
        components.month = 11
        components.day = 28
        components.hour = 9
        return cal.date(from: components) ?? Date().addingTimeInterval(86400 * 60)
    }

    private func commitAddMilestone() {
        let trimmed = newMilestoneTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        viewModel.addMilestone(title: trimmed, date: newMilestoneDate)
        newMilestoneTitle = ""
    }

    private var goalsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Goals")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            if viewModel.activeGoals.isEmpty {
                Text("No active goals right now.")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(viewModel.activeGoals.enumerated()), id: \.element.id) { index, goal in
                        goalRow(goal, readOnly: false)

                        if index < viewModel.activeGoals.count - 1 {
                            Divider()
                                .padding(.leading, 18)
                        }
                    }
                }
                .background(AppCardSurface(style: .standard, cornerRadius: 22))
            }

            VStack(alignment: .leading, spacing: 12) {
                Button {
                    toggleNoMansLand()
                } label: {
                    HStack(alignment: .center, spacing: 12) {
                        Text("No Man's Land")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)

                        if !viewModel.noMansLandGoals.isEmpty {
                            Text("\(viewModel.noMansLandGoals.count)")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(AppGlassCapsuleSurface())
                        }

                        Spacer(minLength: 0)

                        Image(systemName: isNoMansLandExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if isNoMansLandExpanded {
                    if viewModel.noMansLandGoals.isEmpty {
                        Text("No completed or unfinished goals drifting here yet.")
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.tertiaryText)
                            .padding(.vertical, 4)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(viewModel.noMansLandGoals.enumerated()), id: \.element.id) { index, goal in
                                goalRow(goal, readOnly: true)

                                if index < viewModel.noMansLandGoals.count - 1 {
                                    Divider()
                                        .padding(.leading, 18)
                                }
                            }
                        }
                        .background(AppCardSurface(style: .standard, cornerRadius: 22))
                    }
                }
            }
        }
    }

    private func goalRow(_ goal: PlanGoal, readOnly: Bool) -> some View {
        return HStack(alignment: .top, spacing: 16) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(statusColor(for: goal.status))
                .frame(width: 6)
                .frame(maxHeight: .infinity)
                .opacity(goal.status == .completed ? 0.56 : 0.88)

            VStack(alignment: .leading, spacing: 12) {
                goalRowHeader(for: goal, readOnly: readOnly)
                goalProgressSummary(for: goal, readOnly: readOnly)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .id(goal.id)
        .background(goalRowFrameReader(for: goal))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .highPriorityGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named(goalListCoordinateSpace))
                .onChanged { value in
                    handleGoalDragChanged(for: goal, translation: value.translation.height, readOnly: readOnly)
                }
                .onEnded { _ in
                    handleGoalDragEnded(for: goal, readOnly: readOnly)
                }
        )
        .transaction { transaction in
            if draggedGoalID == goal.id {
                transaction.animation = nil
            }
        }
        .offset(y: dragOffset(for: goal))
        .zIndex(draggedGoalID == goal.id && !readOnly ? 1 : 0)
        .opacity(draggedGoalID == goal.id && !readOnly ? 0.92 : 1)
        .shadow(
            color: draggedGoalID == goal.id && !readOnly
                ? AppSurfaceTheme.glassShadow.opacity(0.78)
                : .clear,
            radius: draggedGoalID == goal.id && !readOnly ? 16 : 0,
            x: 0,
            y: draggedGoalID == goal.id && !readOnly ? 10 : 0
        )
    }

    private func goalRowHeader(for goal: PlanGoal, readOnly: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 16) {
                goalPrimaryDetails(for: goal)

                Spacer(minLength: 20)

                goalActionCluster(for: goal, readOnly: readOnly)
            }

            VStack(alignment: .leading, spacing: 12) {
                goalPrimaryDetails(for: goal)

                goalActionCluster(for: goal, readOnly: readOnly)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func goalActionCluster(for goal: PlanGoal, readOnly: Bool) -> some View {
        HStack(spacing: 8) {
            goalStatusCapsule(for: goal)

            if !readOnly {
                Button("Edit") {
                    viewModel.presentEditSheet(for: goal)
                }
                .buttonStyle(AppGlassButtonStyle())

                Button("Delete") {
                    viewModel.deleteGoal(goal)
                }
                .buttonStyle(
                    AppGlassButtonStyle(
                        tint: AppDangerPalette.soft,
                        foregroundColor: AppDangerPalette.text
                    )
                )
            }
        }
    }

    private func goalStatusCapsule(for goal: PlanGoal) -> some View {
        Text(goal.status.title)
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(AppSurfaceTheme.primaryText)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AppGlassCapsuleSurface(tint: statusColor(for: goal.status)))
    }

    private var goalStatusFlowPicker: some View {
        LazyVGrid(columns: goalStatusColumns, alignment: .leading, spacing: 8) {
            ForEach(PlanGoalStatus.allCases, id: \.self) { status in
                goalStatusChip(for: status)
            }
        }
        .padding(6)
        .background(AppInputSurface(cornerRadius: 16))
    }

    private func goalStatusChip(for status: PlanGoalStatus) -> some View {
        let isSelected = status == viewModel.newGoalStatus

        return Button {
            viewModel.newGoalStatus = status
        } label: {
            Text(status.title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(isSelected ? AppSurfaceTheme.primaryText : AppSurfaceTheme.secondaryText)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
                .minimumScaleFactor(0.82)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    Group {
                        if isSelected {
                            AppGlassRoundedSurface(
                                cornerRadius: 12,
                                tint: statusColor(for: status)
                            )
                        } else {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.clear)
                        }
                    }
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(
                            isSelected ? Color.clear : AppSurfaceTheme.outline.opacity(0.9),
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(.plain)
    }

    private func goalPrimaryDetails(for goal: PlanGoal) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(goal.title)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            Text(goalDateText(goal))
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.tertiaryText)

            if let notes = goal.notes, !notes.isEmpty {
                Text(notes)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                    .lineLimit(2)
            }
        }
    }

    private var goalComposerSheet: some View {
        ZStack {
            AppCanvasBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(AppText.tr(viewModel.isEditingGoal ? "Edit Goal" : "Create Goal"))
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)

                        Text(
                            AppText.tr(
                                viewModel.isEditingGoal
                                    ? "Update the goal details here. Allocation Across Subtasks is edited below for this goal."
                                    : "Set the long-term goal title, notes, date range, and status. Subtasks can be added from the expanded goal list after saving."
                            )
                        )
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    }

                    AppPromptedTextField("Goal title", text: $viewModel.newGoalTitle)

                    AppPromptedTextField(
                        "Notes (optional)",
                        text: $viewModel.newGoalNotes,
                        axis: .vertical,
                        verticalPadding: 14
                    )

                    if viewModel.isEditingGoal {
                        goalComposerAllocationSection
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Status")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)

                        goalStatusFlowPicker
                    }

                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Start time")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)

                            DatePicker(
                                "",
                                selection: $viewModel.newGoalStartAt,
                                displayedComponents: [.date, .hourAndMinute]
                            )
                            .datePickerStyle(.compact)
                            .labelsHidden()
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(AppInputSurface(cornerRadius: 16))
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("End time")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)

                            DatePicker(
                                "",
                                selection: $viewModel.newGoalEndAt,
                                displayedComponents: [.date, .hourAndMinute]
                            )
                            .datePickerStyle(.compact)
                            .labelsHidden()
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(AppInputSurface(cornerRadius: 16))
                        }
                    }

                    if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .font(.callout)
                            .foregroundStyle(.red)
                    }

                    HStack(spacing: 12) {
                        Spacer(minLength: 0)

                        Button(AppText.tr("Cancel")) {
                            viewModel.dismissGoalSheet()
                        }
                        .buttonStyle(AppGlassButtonStyle())

                        Button(AppText.tr(viewModel.isEditingGoal ? "Save" : "Create")) {
                            _ = viewModel.saveGoal()
                        }
                        .buttonStyle(AppAccentButtonStyle())
                    }
                }
                .padding(28)
                .frame(maxWidth: 560, alignment: .leading)
            }
        }
    }

    private var goalComposerAllocationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                Text("Allocation Across Subtasks")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                Spacer(minLength: 12)

                Text(
                    "Allocated \(PlanViewModel.formatMetricValue(viewModel.goalComposerAllocatedGoalSharePercent))% · Remaining \(PlanViewModel.formatMetricValue(viewModel.goalComposerRemainingGoalSharePercent))%"
                )
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.tertiaryText)
            }

            if viewModel.goalComposerSubtaskShareRows.isEmpty {
                Text("This goal does not have subtasks yet. Add subtasks from the expanded goal list, then return here to rebalance allocation.")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(viewModel.goalComposerSubtaskShareRows) { row in
                        HStack(alignment: .center, spacing: 12) {
                            Text(row.title)
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)

                            Spacer(minLength: 12)

                            AppPromptedTextField(
                                "Goal Share %",
                                text: goalComposerSubtaskShareBinding(for: row)
                            )
                            .frame(width: 150)
                        }
                    }
                }
            }
        }
        .padding(18)
        .background(AppInputSurface(cornerRadius: 22))
    }

    private var chartHeight: CGFloat {
        PlanTimelinePresentation.chartHeight(forGoalCount: viewModel.timelineGoals.count)
    }

    private var chartCardHeight: CGFloat {
        chartHeight
            + rulerHeight
            + 12
            + PlanTimelinePresentation.timelineCardTopPadding
            + PlanTimelinePresentation.timelineCardBottomPadding
            + timelineScrollerAllowance
    }

    private var timelineScrollerAllowance: CGFloat {
#if os(macOS)
        NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy)
#else
        12
#endif
    }

    private var chartAxisDetailLevel: PlanTimelineAxisDetailLevel {
        PlanTimelinePresentation.axisDetailLevel(forVisibleMonthSpan: viewModel.visibleMonthSpanForPresentation)
    }

    private func chartContentWidth(forVisibleWidth visibleWidth: CGFloat) -> CGFloat {
        let multiplier = PlanTimelinePresentation.chartContentWidthMultiplier(forVisibleMonthSpan: viewModel.visibleMonthSpanForPresentation)
        return max(visibleWidth * multiplier, visibleWidth)
    }

    private var periodTitle: String {
        let startFormatter = DateFormatter()
        startFormatter.locale = Locale(identifier: "zh_CN")
        startFormatter.dateFormat = "yyyy年M月"

        let endFormatter = DateFormatter()
        endFormatter.locale = Locale(identifier: "zh_CN")
        endFormatter.dateFormat = "M月"

        let endDate = Calendar.autoupdatingCurrent.date(
            byAdding: .day,
            value: -1,
            to: viewModel.visibleWindow.end
        ) ?? viewModel.visibleWindow.end

        let startMonth = Calendar.autoupdatingCurrent.component(.month, from: viewModel.visibleWindow.start)
        let endMonth = Calendar.autoupdatingCurrent.component(.month, from: endDate)

        if Calendar.autoupdatingCurrent.isDate(
            viewModel.visibleWindow.start,
            equalTo: endDate,
            toGranularity: .year
        ) {
            if startMonth == endMonth {
                return startFormatter.string(from: viewModel.visibleWindow.start)
            }
            return "\(startFormatter.string(from: viewModel.visibleWindow.start)) - \(endFormatter.string(from: endDate))"
        }

        return "\(startFormatter.string(from: viewModel.visibleWindow.start)) - \(startFormatter.string(from: endDate))"
    }

    private func goalDateText(_ goal: PlanGoal) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return "\(formatter.string(from: goal.startAt)) - \(formatter.string(from: goal.endAt))"
    }

    @ViewBuilder
    private func goalProgressSummary(for goal: PlanGoal, readOnly: Bool) -> some View {
        let isExpanded = expandedGoalIDs.contains(goal.id)
        let progressTint = statusColor(for: goal.status)
        let progressPercent = viewModel.progressPercent(for: goal)

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Overall Progress")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                Spacer(minLength: 12)

                if let progressPercent {
                    Text("\(progressPercent)%")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                } else {
                    Text("No subtasks")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
                }
            }

            if let progressPercent {
                GoalProgressBar(
                    progress: Double(progressPercent) / 100,
                    tint: progressTint
                )
                .frame(height: 10)

                HStack(alignment: .center, spacing: 12) {
                    Text(AppText.format("%d / %d subtasks complete", viewModel.completedSubtaskCount(for: goal), goal.subtasks.count))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)

                    Spacer(minLength: 12)

                    if goal.hasSubtasks && !readOnly {
                        Button {
                            toggleGoalSubtasks(for: goal)
                        } label: {
                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                                .frame(width: 20, height: 20)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(isExpanded ? "Hide Subtasks" : "Show Subtasks")
                    }
                }

                if isExpanded && !readOnly {
                    goalSubtasksExpansionPanel(for: goal)
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    Text(readOnly ? "This completed goal has no recorded subtasks." : "Create the first subtask to start tracking milestone progress.")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)

                    Spacer(minLength: 12)

                    if !readOnly {
                        goalAddSubtaskButton(for: goal)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
    }

    private func goalSubtasksExpansionPanel(for goal: PlanGoal) -> some View {
        LazyVGrid(columns: goalSubtaskGridColumns, alignment: .leading, spacing: 6) {
            ForEach(goal.subtasks, id: \.id) { subtask in
                goalSubtaskCard(for: goal, subtask: subtask)
            }

            VStack(spacing: 0) {
                Spacer(minLength: 0)
                goalAddSubtaskButton(for: goal)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .frame(minHeight: 40)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(
            .opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing))
        )
    }

    private func goalSubtaskCard(for goal: PlanGoal, subtask: PlanGoalSubtask) -> some View {
        let progressPercent = viewModel.progressPercent(for: subtask)
        let linkedTaskCount = viewModel.linkedTaskCount(for: subtask)
        let tint = statusColor(for: goal.status)

        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 6) {
                Text(subtask.title)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                    .lineLimit(1)

                Spacer(minLength: 6)

                Text("\(progressPercent)%")
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .foregroundStyle(tint.opacity(0.86))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        Capsule(style: .continuous)
                            .fill(tint.opacity(0.08))
                    )
            }

            HStack(alignment: .center, spacing: 6) {
                ZStack {
                    Circle()
                        .fill(tint.opacity(0.10))
                        .frame(width: 16, height: 16)

                    Image(systemName: progressPercent >= 100 ? "star.fill" : "sparkles")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(
                            progressPercent >= 100
                                ? AppPlanPalette.todayLight
                                : tint.opacity(0.88)
                        )
                }

                VStack(alignment: .leading, spacing: 2) {
                    goalSubtaskMetricBlock(for: subtask)

                    goalSubtaskSecondaryBlock(for: subtask, linkedTaskCount: linkedTaskCount)
                }

                Spacer(minLength: 6)

                Button {
                    if subtask.trackingMode == .quantified {
                        viewModel.incrementSubtaskValue(for: goal, subtask: subtask)
                    } else {
                        viewModel.presentEditSubtaskSheet(for: goal, subtask: subtask)
                    }
                } label: {
                    opticallyCenteredPlusIcon(size: 8, tint: tint)
                        .frame(width: 18, height: 18)
                        .background(
                            Circle()
                                .fill(tint.opacity(0.10))
                        )
                        .overlay(
                            Circle()
                                .stroke(tint.opacity(0.16), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .help(subtask.trackingMode == .quantified ? "Add 1 to current value" : "Edit subtask and manage linked tasks")
            }
        }
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
        .padding(5)
        .background(
            subtaskCardProgressSurface(progress: Double(progressPercent) / 100, tint: tint)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(tint.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: tint.opacity(0.08), radius: 4, x: 0, y: 2)
        .background(subtaskCardFrameReader(for: subtask))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture {
            viewModel.presentEditSubtaskSheet(for: goal, subtask: subtask)
        }
        .contextMenu {
            Button("Edit") {
                viewModel.presentEditSubtaskSheet(for: goal, subtask: subtask)
            }

            if canMoveSubtaskLeft(subtask, in: goal) {
                Button("Move Left") {
                    animatedSubtaskReorder {
                        viewModel.moveSubtaskLeft(subtask.id, in: goal.id)
                    }
                }
            }

            if canMoveSubtaskRight(subtask, in: goal) {
                Button("Move Right") {
                    animatedSubtaskReorder {
                        viewModel.moveSubtaskRight(subtask.id, in: goal.id)
                    }
                }
            }

            Button("Delete", role: .destructive) {
                viewModel.deleteSubtask(subtask, from: goal)
            }
        }
        .highPriorityGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named(goalListCoordinateSpace))
                .onChanged { value in
                    handleSubtaskDragChanged(
                        for: goal,
                        subtask: subtask,
                        translation: value.translation.width
                    )
                }
                .onEnded { _ in
                    handleSubtaskDragEnded(for: goal, subtask: subtask)
                }
        )
        .transaction { transaction in
            if draggedSubtaskID == subtask.id {
                transaction.animation = nil
            }
        }
        .offset(subtaskDragOffset(for: subtask))
        .zIndex(draggedSubtaskID == subtask.id ? 2 : 0)
        .opacity(draggedSubtaskID == subtask.id ? 0.94 : 1)
    }

    private func goalSubtaskMetricBlock(for subtask: PlanGoalSubtask) -> some View {
        Text(goalSubtaskMetricText(for: subtask))
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(AppSurfaceTheme.primaryText)
            .lineLimit(2)
            .frame(maxWidth: .infinity, minHeight: 24, maxHeight: 24, alignment: .topLeading)
    }

    private func goalSubtaskSecondaryBlock(for subtask: PlanGoalSubtask, linkedTaskCount: Int) -> some View {
        Text(goalSubtaskSecondaryText(for: subtask, linkedTaskCount: linkedTaskCount))
            .font(.system(size: 6, weight: .semibold, design: .rounded))
            .foregroundStyle(AppSurfaceTheme.tertiaryText)
            .lineLimit(2)
            .frame(maxWidth: .infinity, minHeight: 16, maxHeight: 16, alignment: .topLeading)
    }

    private func goalAddSubtaskButton(for goal: PlanGoal) -> some View {
        let tint = statusColor(for: goal.status)

        return Button {
            expandGoalSubtasks(for: goal)
            viewModel.presentCreateSubtaskSheet(for: goal)
        } label: {
            opticallyCenteredPlusIcon(size: 13, tint: tint)
                .frame(width: 30, height: 30)
                .background(
                    Circle()
                        .fill(Color.white.opacity(0.72))
                )
                .overlay(
                    Circle()
                        .stroke(tint.opacity(0.22), lineWidth: 1)
                )
                .shadow(color: tint.opacity(0.10), radius: 4, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .contentShape(Circle())
        .help("Create a new subtask")
        .accessibilityLabel("Create a new subtask")
    }

    private func opticallyCenteredPlusIcon(size: CGFloat, tint: Color) -> some View {
        Image(systemName: "plus")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(tint.opacity(0.92))
            .offset(y: 0.5)
    }

    var subtaskComposerSheet: some View {
        ZStack {
            AppCanvasBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(AppText.tr(viewModel.isEditingSubtask ? "Edit Subtask" : "Create Subtask"))
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)

                        Text("Choose Estimated when you only know the rough share of the goal, then switch to Quantified once the metric becomes clear.")
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    }

                    AppPromptedTextField("Subtask title", text: $viewModel.subtaskDraftTitle)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Tracking Mode")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)

                        AppSegmentedControl(
                            options: PlanGoalSubtaskTrackingMode.allCases,
                            selection: Binding(
                                get: { viewModel.subtaskDraftTrackingMode },
                                set: { viewModel.setSubtaskDraftTrackingMode($0) }
                            ),
                            tint: statusColor(for: .inProgress)
                        ) { mode in
                            mode.title
                        }
                    }

                    if viewModel.subtaskDraftTrackingMode == .quantified {
                        HStack(alignment: .top, spacing: 12) {
                            AppPromptedTextField(
                                "Current value",
                                text: Binding(
                                    get: { viewModel.subtaskDraftBaselineValue },
                                    set: { viewModel.setSubtaskDraftBaselineValue($0) }
                                )
                            )

                            AppPromptedTextField(
                                "Target value",
                                text: Binding(
                                    get: { viewModel.subtaskDraftTargetValue },
                                    set: { viewModel.setSubtaskDraftTargetValue($0) }
                                )
                            )
                        }

                        AppPromptedTextField(
                            "Unit label (optional)",
                            text: $viewModel.subtaskDraftUnitLabel
                        )
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Automatic Preview")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)

                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(subtaskPreviewMetricText)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)

                            Spacer(minLength: 12)

                            Text("\(viewModel.currentSubtaskPreviewProgressPercent ?? 0)%")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                        }

                        if viewModel.subtaskDraftTrackingMode == .estimated {
                            DraggableGoalProgressBar(
                                progress: Double(viewModel.currentSubtaskPreviewProgressPercent ?? 0) / 100,
                                tint: AppPlanPalette.progressClay,
                                onProgressChange: { progress in
                                    viewModel.setSubtaskDraftEstimatedPreviewProgress(progress * 100)
                                }
                            )
                            .frame(height: 20)
                        } else {
                            GoalProgressBar(
                                progress: Double(viewModel.currentSubtaskPreviewProgressPercent ?? 0) / 100,
                                tint: AppPlanPalette.progressClay
                            )
                            .frame(height: 10)
                        }
                    }
                    .padding(18)
                    .background(AppGlassRoundedSurface(cornerRadius: 22, tint: AppSurfacePalette.warmTintDeep))

                    if viewModel.subtaskDraftTrackingMode == .quantified {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .center, spacing: 12) {
                                Text("Linked Today Tasks")
                                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                                Spacer(minLength: 12)

                                Button {
                                    presentNewTodayTaskFromSubtaskSheet()
                                } label: {
                                    linkedTaskActionButtonLabel(
                                        systemImage: "calendar.badge.plus",
                                        accent: AppPlanPalette.iconCreate
                                    )
                                }
                                .buttonStyle(LinkedTaskActionButtonStyle())
                                .help(AppText.tr("Create Today Task"))

                                Button {
                                    viewModel.presentLinkExistingTaskSheet()
                                } label: {
                                    linkedTaskActionButtonLabel(
                                        systemImage: "link.badge.plus",
                                        accent: AppPlanPalette.iconLink
                                    )
                                }
                                .buttonStyle(LinkedTaskActionButtonStyle())
                                .help(AppText.tr("Link Existing Task"))
                            }

                            if viewModel.linkedTasksForEditingSubtask.isEmpty {
                                Text("Save the subtask, then create or link Today tasks here.")
                                    .font(.system(size: 13, weight: .medium, design: .rounded))
                                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
                            } else {
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(viewModel.linkedTasksForEditingSubtask) { task in
                                        LinkedTaskItemRow(
                                            task: task,
                                            unitLabel: viewModel.subtaskDraftUnitLabel,
                                            onUpdateContribution: { newValue in
                                                viewModel.updateTaskContributionValue(task, contributionValue: newValue)
                                            },
                                            onUnlink: {
                                                viewModel.unlinkTask(task)
                                            }
                                        )
                                    }
                                }
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Linked Today Tasks")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)

                            Text("Convert this subtask to Quantified to link Today tasks.")
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.tertiaryText)
                        }
                    }

                    if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .font(.callout)
                            .foregroundStyle(.red)
                    }

                    HStack(spacing: 12) {
                        Spacer(minLength: 0)

                        Button(AppText.tr("Cancel")) {
                            viewModel.dismissSubtaskSheet()
                        }
                        .buttonStyle(AppGlassButtonStyle())

                        Button(AppText.tr(viewModel.isEditingSubtask ? "Save" : "Create")) {
                            _ = viewModel.saveSubtask()
                        }
                        .buttonStyle(AppAccentButtonStyle())
                    }
                }
                .padding(28)
                .frame(maxWidth: 560, alignment: .leading)
            }
        }
        .sheet(isPresented: taskLinkSheetBinding) {
            linkExistingTaskSheet
        }
    }

    private var taskLinkSheetBinding: Binding<Bool> {
        Binding(
            get: { viewModel.isPresentingTaskLinkSheet },
            set: { isPresented in
                if !isPresented {
                    viewModel.dismissTaskLinkSheet()
                }
            }
        )
    }

    private var linkExistingTaskSheet: some View {
        ZStack {
            AppCanvasBackground()

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Link Existing Task")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Text("Select an existing Today task or repeating task. If it is already linked to another subtask, linking here will move it.")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                AppPromptedTextField(
                    "Contribution value",
                    text: $viewModel.linkTaskContributionValue
                )

                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if viewModel.linkableTasks.isEmpty {
                            Text("No current Today tasks or repeating tasks are available to link.")
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.tertiaryText)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(14)
                                .background(AppInputSurface(cornerRadius: 16))
                        } else {
                            ForEach(viewModel.linkableTasks) { task in
                                Button {
                                    viewModel.selectTaskForLink(task)
                                } label: {
                                    HStack(alignment: .top, spacing: 12) {
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(task.title)
                                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                                .foregroundStyle(AppSurfaceTheme.primaryText)

                                            if let relationText = linkedTaskRelationText(for: task) {
                                                Text(relationText)
                                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
                                            }
                                        }

                                        Spacer(minLength: 12)

                                        if viewModel.selectedLinkTaskID == task.id {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(AppPlanPalette.iconCheck)
                                        }
                                    }
                                    .padding(14)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .fill(
                                                viewModel.selectedLinkTaskID == task.id
                                                ? Color.white.opacity(0.30)
                                                : Color.white.opacity(0.16)
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .frame(height: 260)

                HStack(spacing: 12) {
                    Spacer(minLength: 0)

                    Button(AppText.tr("Cancel")) {
                        viewModel.dismissTaskLinkSheet()
                    }
                    .buttonStyle(AppGlassButtonStyle())

                    Button(AppText.tr("Link")) {
                        _ = viewModel.confirmSelectedTaskLink()
                    }
                    .buttonStyle(AppAccentButtonStyle())
                }
            }
            .padding(28)
            .frame(maxWidth: 480, alignment: .leading)
        }
    }

    private var subtaskPreviewMetricText: String {
        if viewModel.subtaskDraftTrackingMode == .estimated {
            let progressValue = PlanViewModel.formatMetricValue(viewModel.currentSubtaskPreviewValue)
            return AppText.format("%@ complete", "\(progressValue)%")
        }

        let currentValue = PlanViewModel.formatMetricValue(viewModel.currentSubtaskPreviewValue)
        let targetValue = PlanViewModel.formatMetricValue(
            Double(viewModel.subtaskDraftTargetValue) ?? 0
        )
        let unitSuffix = viewModel.subtaskDraftUnitLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        return unitSuffix.isEmpty
            ? "\(currentValue) / \(targetValue)"
            : "\(currentValue) / \(targetValue) \(unitSuffix)"
    }

    private var estimatedCurrentCompletionField: some View {
        AppPromptedTextField(
            "Current completion %",
            text: $viewModel.subtaskDraftEstimatedProgressPercent
        )
    }

    private func goalSubtaskMetricText(for subtask: PlanGoalSubtask) -> String {
        if subtask.trackingMode == .estimated {
            return AppText.format("%@ complete", "\(viewModel.progressPercent(for: subtask))%")
        }

        let currentValue = PlanViewModel.formatMetricValue(viewModel.currentValue(for: subtask))
        let targetValue = PlanViewModel.formatMetricValue(subtask.targetValue)

        return subtask.unitLabel.isEmpty
            ? "\(currentValue)→\(targetValue)"
            : "\(currentValue)→\(targetValue) \(subtask.unitLabel)"
    }

    private func goalSubtaskSecondaryText(for subtask: PlanGoalSubtask, linkedTaskCount: Int) -> String {
        let goalShareText = AppText.format("%@ of goal", "\(PlanViewModel.formatMetricValue(subtask.goalSharePercent))%")

        guard subtask.trackingMode == .quantified else {
            return goalShareText
        }

        if linkedTaskCount == 0 {
            return goalShareText
        }

        return AppText.format("%@ · %d linked tasks", goalShareText, linkedTaskCount)
    }

    private func linkedTaskRelationText(for task: FocusTask) -> String? {
        guard let linkedSubtaskID = task.linkedSubtaskID else {
            return task.isCompleted ? AppText.tr("Completed task") : AppText.tr("Unlinked task")
        }

        guard let title = viewModel.subtaskTitle(for: linkedSubtaskID) else {
            return AppText.tr("Linked to another subtask")
        }

        return AppText.format("Currently linked to %@", title)
    }

    private func presentNewTodayTaskFromSubtaskSheet() {
        guard let subtask = viewModel.prepareSubtaskForNewTask() else {
            return
        }

        tasksViewModel.presentCreateSheet(
            linkedSubtaskID: subtask.id,
            linkedSubtaskTitle: subtask.title,
            contributionValue: 1
        )
        viewModel.dismissSubtaskSheet()
    }

    private func goalComposerSubtaskShareBinding(for row: SubtaskSiblingShareRow) -> Binding<String> {
        Binding(
            get: { row.shareText },
            set: { viewModel.setGoalComposerSubtaskShareText($0, for: row.id) }
        )
    }

    private func canMoveSubtaskLeft(_ subtask: PlanGoalSubtask, in goal: PlanGoal) -> Bool {
        guard let index = goal.subtasks.firstIndex(where: { $0.id == subtask.id }) else {
            return false
        }

        return index > 0
    }

    private func canMoveSubtaskRight(_ subtask: PlanGoalSubtask, in goal: PlanGoal) -> Bool {
        guard let index = goal.subtasks.firstIndex(where: { $0.id == subtask.id }) else {
            return false
        }

        return index < goal.subtasks.count - 1
    }

    private func linkedTaskActionButtonLabel(
        systemImage: String,
        accent: Color
    ) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.88))

            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(accent.opacity(0.12))

            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(accent.opacity(0.38), lineWidth: 1.2)

            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(accent)
        }
        .frame(width: 40, height: 40)
        .shadow(color: Color.black.opacity(0.06), radius: 4, x: 0, y: 2)
    }

    private struct LinkedTaskActionButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
                .opacity(configuration.isPressed ? 0.78 : 1.0)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        }
    }

    private struct LinkedTaskItemRow: View {
        let task: FocusTask
        let unitLabel: String
        let onUpdateContribution: (Double) -> Void
        let onUnlink: () -> Void

        @State private var text: String = ""
        @FocusState private var isFocused: Bool

        var body: some View {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(task.title)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    HStack(alignment: .center, spacing: 6) {
                        Text("Contribution")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)

                        HStack(spacing: 2) {
                            TextField("", text: $text)
                                .textFieldStyle(.plain)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                                .multilineTextAlignment(.center)
                                .frame(width: 52, height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color.white.opacity(0.85))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(isFocused ? Color.accentColor : Color.black.opacity(0.12), lineWidth: 1)
                                )
                                .focused($isFocused)
                                .onSubmit {
                                    commitText()
                                }
                                .onChange(of: isFocused) { _, focused in
                                    if !focused {
                                        commitText()
                                    }
                                }

                            Button {
                                adjust(by: -1)
                            } label: {
                                Image(systemName: "minus")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(AppSurfaceTheme.primaryText)
                                    .frame(width: 22, height: 26)
                                    .background(Color.white.opacity(0.75))
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .stroke(Color.black.opacity(0.08), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled((Double(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0) <= 0)

                            Button {
                                adjust(by: 1)
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(AppSurfaceTheme.primaryText)
                                    .frame(width: 22, height: 26)
                                    .background(Color.white.opacity(0.75))
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .stroke(Color.black.opacity(0.08), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }

                        let cleanUnit = unitLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !cleanUnit.isEmpty {
                            Text(cleanUnit)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.tertiaryText)
                        }
                    }
                }

                Spacer(minLength: 12)

                Button("Unlink") {
                    onUnlink()
                }
                .buttonStyle(AppGlassButtonStyle())
            }
            .padding(14)
            .background(AppInputSurface(cornerRadius: 16))
            .onAppear {
                text = PlanViewModel.formatMetricValue(task.contributionValue ?? 0)
            }
            .onChange(of: task.contributionValue) { _, newValue in
                if !isFocused {
                    text = PlanViewModel.formatMetricValue(newValue ?? 0)
                }
            }
        }

        private func commitText() {
            if let val = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)), val >= 0 {
                onUpdateContribution(val)
            } else {
                text = PlanViewModel.formatMetricValue(task.contributionValue ?? 0)
            }
        }

        private func adjust(by delta: Double) {
            let current = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? (task.contributionValue ?? 0)
            let new = max(0, current + delta)
            text = PlanViewModel.formatMetricValue(new)
            onUpdateContribution(new)
        }
    }

    private func goalRowFrameReader(for goal: PlanGoal) -> some View {
        GeometryReader { geometry in
            Color.clear.preference(
                key: GoalRowFramePreferenceKey.self,
                value: [goal.id: geometry.frame(in: .named(goalListCoordinateSpace))]
            )
        }
    }

    private func subtaskCardFrameReader(for subtask: PlanGoalSubtask) -> some View {
        GeometryReader { geometry in
            Color.clear.preference(
                key: SubtaskCardFramePreferenceKey.self,
                value: [subtask.id: geometry.frame(in: .named(goalListCoordinateSpace))]
            )
        }
    }

    private func dragOffset(for goal: PlanGoal) -> CGFloat {
        guard draggedGoalID == goal.id else {
            return 0
        }

        return draggedGoalTranslation
    }

    private func handleGoalDragChanged(for goal: PlanGoal, translation: CGFloat, readOnly: Bool) {
        guard !readOnly else { return }
        guard draggedGoalID == nil || draggedGoalID == goal.id else { return }

        if draggedGoalID == nil {
            draggedGoalID = goal.id
            dragStartFrames = goalRowFrames
        }

        draggedGoalTranslation = translation
    }

    private func handleGoalDragEnded(for goal: PlanGoal, readOnly: Bool) {
        guard !readOnly else { return }
        guard draggedGoalID == goal.id else { return }

        let dragTranslation = draggedGoalTranslation
        let stableFrames = dragStartFrames.isEmpty ? goalRowFrames : dragStartFrames
        defer {
            draggedGoalID = nil
            draggedGoalTranslation = 0
            dragStartFrames = [:]
        }

        guard abs(dragTranslation) > 8 else {
            return
        }

        guard let sourceFrame = stableFrames[goal.id] else {
            return
        }

        let draggedMidY = sourceFrame.midY + dragTranslation
        let nearestGoal = viewModel.activeGoals.min { lhs, rhs in
            guard
                let lhsFrame = stableFrames[lhs.id],
                let rhsFrame = stableFrames[rhs.id]
            else {
                return false
            }

            return abs(lhsFrame.midY - draggedMidY) < abs(rhsFrame.midY - draggedMidY)
        }

        guard let nearestGoal, nearestGoal.id != goal.id else {
            return
        }

        withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
            viewModel.moveActiveGoal(goal.id, to: nearestGoal.id)
        }
    }

    private func subtaskDragOffset(for subtask: PlanGoalSubtask) -> CGSize {
        guard draggedSubtaskID == subtask.id else {
            return .zero
        }

        return CGSize(width: draggedSubtaskTranslation, height: 0)
    }

    private func handleSubtaskDragChanged(
        for goal: PlanGoal,
        subtask: PlanGoalSubtask,
        translation: CGFloat
    ) {
        guard draggedSubtaskID == nil || draggedSubtaskID == subtask.id else { return }

        if draggedSubtaskID == nil {
            draggedSubtaskID = subtask.id
            subtaskDragStartFrames = subtaskCardFrames
            expandGoalSubtasks(for: goal)
        }

        draggedSubtaskTranslation = translation
    }

    private func handleSubtaskDragEnded(for goal: PlanGoal, subtask: PlanGoalSubtask) {
        guard draggedSubtaskID == subtask.id else { return }

        let dragTranslation = draggedSubtaskTranslation
        let stableFrames = subtaskDragStartFrames.isEmpty ? subtaskCardFrames : subtaskDragStartFrames
        defer {
            draggedSubtaskID = nil
            draggedSubtaskTranslation = 0
            subtaskDragStartFrames = [:]
        }

        guard abs(dragTranslation) > 8 else {
            return
        }

        guard let sourceFrame = stableFrames[subtask.id] else {
            return
        }

        let draggedMidX = sourceFrame.midX + dragTranslation
        let candidateSubtasks = goal.subtasks.filter { $0.id != subtask.id }
        let nearestSubtask = candidateSubtasks.min { lhs, rhs in
            guard
                let lhsFrame = stableFrames[lhs.id],
                let rhsFrame = stableFrames[rhs.id]
            else {
                return false
            }

            return abs(lhsFrame.midX - draggedMidX) < abs(rhsFrame.midX - draggedMidX)
        }

        guard let nearestSubtask else {
            return
        }

        animatedSubtaskReorder {
            viewModel.moveSubtask(subtask.id, in: goal.id, to: nearestSubtask.id)
        }
    }

    private func animatedSubtaskReorder(_ action: () -> Void) {
        withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
            action()
        }
    }

    private func toggleGoalSubtasks(for goal: PlanGoal) {
        withAnimation(.easeInOut(duration: 0.2)) {
            if expandedGoalIDs.contains(goal.id) {
                expandedGoalIDs.remove(goal.id)
            } else {
                expandedGoalIDs.insert(goal.id)
            }
        }
    }

    private func expandGoalSubtasks(for goal: PlanGoal) {
        withAnimation(.easeInOut(duration: 0.2)) {
            _ = expandedGoalIDs.insert(goal.id)
        }
    }

    private func applyGoalSubtaskLaunchPreference() {
        expandedGoalIDs = initialExpandedGoalIDs()
    }

    private func initialExpandedGoalIDs() -> Set<UUID> {
        switch preferencesStore.preferences.planGoalLaunchExpansion {
        case .collapsed:
            []
        case .expanded:
            Set(viewModel.activeGoals.filter(\.hasSubtasks).map(\.id))
        }
    }

    private func toggleNoMansLand() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isNoMansLandExpanded.toggle()
        }
    }

    private func annotationPosition(for placement: PlanGoalLabelPlacement) -> AnnotationPosition {
        switch placement {
        case .inside:
            .overlay
        case .leadingOutside:
            .leading
        case .trailingOutside:
            .trailing
        }
    }

    private func annotationAlignment(for placement: PlanGoalLabelPlacement) -> Alignment {
        switch placement {
        case .inside:
            .center
        case .leadingOutside:
            .trailing
        case .trailingOutside:
            .leading
        }
    }

    private func timelineAnnotationAlignment(for placement: PlanGoalLabelPlacement) -> Alignment {
        switch placement {
        case .inside:
            .center
        case .leadingOutside:
            .leading
        case .trailingOutside:
            .trailing
        }
    }

    private func goalTimelineTimeText(for goal: PlanGoal) -> String {
        let calendar = Calendar.autoupdatingCurrent
        let startHour = calendar.component(.hour, from: goal.startAt)
        let startMin = calendar.component(.minute, from: goal.startAt)
        let endHour = calendar.component(.hour, from: goal.endAt)
        let endMin = calendar.component(.minute, from: goal.endAt)
        let hasTime = (startHour != 0 || startMin != 0 || endHour != 0 || endMin != 0)

        let sameYear = calendar.isDate(goal.startAt, equalTo: goal.endAt, toGranularity: .year)

        if calendar.isDate(goal.startAt, inSameDayAs: goal.endAt) {
            let dateFmt = DateFormatter()
            dateFmt.locale = Locale(identifier: "zh_CN")
            dateFmt.dateFormat = sameYear ? "M月d日" : "yyyy年M月d日"
            if hasTime {
                let timeFmt = DateFormatter()
                timeFmt.locale = Locale(identifier: "zh_CN")
                timeFmt.dateFormat = "HH:mm"
                return "\(dateFmt.string(from: goal.startAt)) \(timeFmt.string(from: goal.startAt)) - \(timeFmt.string(from: goal.endAt))"
            } else {
                return dateFmt.string(from: goal.startAt)
            }
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        if hasTime {
            formatter.dateFormat = sameYear ? "M月d日 HH:mm" : "yyyy年M月d日 HH:mm"
        } else {
            formatter.dateFormat = sameYear ? "M月d日" : "yyyy年M月d日"
        }
        return "\(formatter.string(from: goal.startAt)) - \(formatter.string(from: goal.endAt))"
    }

    @ViewBuilder
    private func goalBarLabel(_ goal: PlanGoal, placement: PlanGoalLabelPlacement) -> some View {
        let label = Text(goal.title)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .lineLimit(1)

        switch placement {
        case .inside:
            label
                .foregroundStyle(AppSurfaceTheme.primaryText)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
        case .leadingOutside, .trailingOutside:
            label
                .foregroundStyle(AppSurfaceTheme.secondaryText)
        }
    }

    @ChartContentBuilder
    private func goalTimelineStatusMarker(for goal: PlanGoal) -> some ChartContent {
        if goal.status == .unfinished, let markerDate = goalTimelineMarkerDate(for: goal) {
            PointMark(
                x: .value("Status Marker", markerDate),
                y: .value("Goal", goal.timelineRowID)
            )
            .foregroundStyle(Color.clear)
            .symbolSize(1)
            .annotation(position: .overlay, alignment: .center) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(AppDangerPalette.solid)
                    .padding(6)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(0.82))
                    )
            }
        }
    }

    private func goalTimelineMarkerDate(for goal: PlanGoal) -> Date? {
        let duration = goal.endAt.timeIntervalSince(goal.startAt)
        guard duration.isFinite, duration >= 0 else {
            return nil
        }

        return goal.startAt.addingTimeInterval(duration / 2)
    }

    @ViewBuilder
    private func chartInteractionOverlay(proxy: ChartProxy, geometry: GeometryProxy) -> some View {
        if let plotFrame = proxy.plotFrame {
            let plotRect = geometry[plotFrame]

            TimelineZoomTrackingSurface { _, deltaY, location in
                let anchorDate = proxy.value(atX: location.x, as: Date.self)
                viewModel.adjustTimelineZoom(deltaY: deltaY, anchorDate: anchorDate)
            }
            .frame(width: plotRect.width, height: plotRect.height)
            .position(x: plotRect.midX, y: plotRect.midY)
            .preference(
                key: GoalRowCentersPreferenceKey.self,
                value: calculateGoalRowCenters(proxy: proxy, plotRect: plotRect)
            )
            .onAppear {
                let centers = calculateGoalRowCenters(proxy: proxy, plotRect: plotRect)
                viewModel.updateTimelineGoalRowCenters(centers)
            }
            .onChange(of: plotRect) { _, newRect in
                let centers = calculateGoalRowCenters(proxy: proxy, plotRect: newRect)
                viewModel.updateTimelineGoalRowCenters(centers)
            }
        }
    }

    private func calculateGoalRowCenters(proxy: ChartProxy, plotRect: CGRect) -> [String: CGFloat] {
        var centers: [String: CGFloat] = [:]
        for goal in viewModel.timelineGoals {
            if let yPosition = proxy.position(forY: goal.timelineRowID) {
                centers[goal.timelineRowID] = rulerHeight + 12 + PlanTimelinePresentation.timelineCardTopPadding + plotRect.minY + yPosition
            }
        }
        return centers
    }

    private func goalBarOverlayFrame(
        for goal: PlanGoal,
        proxy: ChartProxy,
        plotRect: CGRect
    ) -> CGRect? {
        guard
            let xStart = proxy.position(forX: goal.startAt),
            let xEnd = proxy.position(forX: goal.endAt),
            let yPosition = proxy.position(forY: goal.timelineRowID)
        else {
            return nil
        }

        let centerX = plotRect.minX + (xStart + xEnd) / 2
        let width = max(abs(xEnd - xStart), 30)
        let height: CGFloat = 34

        return CGRect(
            x: centerX - width / 2,
            y: plotRect.minY + yPosition - height / 2,
            width: width,
            height: height
        )
    }

    private func statusColor(for status: PlanGoalStatus) -> Color {
        AppGoalStatusPalette.color(for: status)
    }

    private func goalProgressFillEnd(for goal: PlanGoal) -> Date? {
        guard let progressPercent = viewModel.progressPercent(for: goal), progressPercent > 0 else {
            return nil
        }

        let duration = goal.endAt.timeIntervalSince(goal.startAt)
        guard duration > 0 else {
            return progressPercent >= 100 ? goal.endAt : nil
        }

        let progress = min(max(Double(progressPercent) / 100, 0), 1)
        return goal.startAt.addingTimeInterval(duration * progress)
    }

    private func subtaskCardProgressSurface(progress: Double, tint: Color) -> some View {
        GeometryReader { geometry in
            let clampedProgress = min(max(progress, 0), 1)

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(tint.opacity(0.18))

                Rectangle()
                    .fill(tint.opacity(0.52))
                    .frame(width: geometry.size.width * clampedProgress)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

private struct DownwardPointerTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct GoalProgressBar: View {
    let progress: Double
    let tint: Color

    var body: some View {
        GeometryReader { geometry in
            let clampedProgress = min(max(progress, 0), 1)

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: geometry.size.height / 2, style: .continuous)
                    .fill(Color.white.opacity(0.38))

                RoundedRectangle(cornerRadius: geometry.size.height / 2, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                tint.opacity(0.68),
                                tint
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(
                        width: max(
                            geometry.size.height,
                            geometry.size.width * clampedProgress
                        )
                    )
            }
        }
    }
}

private struct DraggableGoalProgressBar: View {
    let progress: Double
    let tint: Color
    let onProgressChange: (Double) -> Void

    var body: some View {
        GeometryReader { geometry in
            let clampedProgress = min(max(progress, 0), 1)
            let handleDiameter = max(geometry.size.height, 18)
            let fillWidth = max(handleDiameter, geometry.size.width * clampedProgress)
            let handleOffset = min(
                max((geometry.size.width * clampedProgress) - (handleDiameter / 2), 0),
                max(geometry.size.width - handleDiameter, 0)
            )

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: geometry.size.height / 2, style: .continuous)
                    .fill(Color.white.opacity(0.38))

                RoundedRectangle(cornerRadius: geometry.size.height / 2, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                tint.opacity(0.68),
                                tint
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: fillWidth)

                Circle()
                    .fill(Color.white.opacity(0.98))
                    .overlay(
                        Circle()
                            .fill(tint.opacity(0.92))
                            .padding(4)
                    )
                    .frame(width: handleDiameter, height: handleDiameter)
                    .shadow(color: tint.opacity(0.22), radius: 4, x: 0, y: 2)
                    .offset(x: handleOffset)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let nextProgress = min(max(value.location.x / max(geometry.size.width, 1), 0), 1)
                        onProgressChange(nextProgress)
                    }
            )
        }
    }
}

#if os(macOS)
private struct TimelineZoomTrackingSurface: NSViewRepresentable {
    let onScroll: (CGFloat, CGFloat, CGPoint) -> Void

    func makeNSView(context: Context) -> TimelineZoomTrackingView {
        let view = TimelineZoomTrackingView(frame: .zero)
        view.onScroll = onScroll
        return view
    }

    func updateNSView(_ nsView: TimelineZoomTrackingView, context: Context) {
        nsView.onScroll = onScroll
    }
}

@MainActor
private struct TimelineHorizontalScrollContainer<Content: View>: NSViewRepresentable {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(rootView: content)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        configure(scrollView)

        let hostingView = context.coordinator.hostingView
        hostingView.layoutSubtreeIfNeeded()
        hostingView.frame = CGRect(origin: .zero, size: hostingView.fittingSize)
        scrollView.documentView = hostingView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        configure(scrollView)

        let hostingView = context.coordinator.hostingView
        hostingView.rootView = content
        hostingView.layoutSubtreeIfNeeded()
        hostingView.frame = CGRect(origin: .zero, size: hostingView.fittingSize)

        if scrollView.documentView !== hostingView {
            scrollView.documentView = hostingView
        }
    }

    private func configure(_ scrollView: NSScrollView) {
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasHorizontalScroller = true
        scrollView.hasVerticalScroller = false
        scrollView.autohidesScrollers = false
        scrollView.scrollerStyle = .legacy
        scrollView.horizontalScrollElasticity = .allowed
        scrollView.verticalScrollElasticity = .none
    }

    @MainActor
    final class Coordinator {
        let hostingView: NSHostingView<Content>

        init(rootView: Content) {
            hostingView = NSHostingView(rootView: rootView)
        }
    }
}
#else
private struct TimelineZoomTrackingSurface: View {
    let onScroll: (CGFloat, CGFloat, CGPoint) -> Void

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
    }
}

private struct TimelineHorizontalScrollContainer<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            content
        }
    }
}
#endif

#if os(macOS)
struct TimelineZoomInteractionGate {
    private(set) var isActive = false

    mutating func activate() {
        isActive = true
    }

    mutating func deactivate() {
        isActive = false
    }

    mutating func deactivateIfNeeded(for location: CGPoint, in bounds: CGRect) {
        guard !bounds.contains(location) else { return }
        deactivate()
    }
}

enum TimelineZoomScrollRoute: Equatable {
    case zoom
    case passThrough
}

struct TimelineZoomScrollRouting {
    static func route(deltaX: CGFloat, deltaY: CGFloat, isZoomActive: Bool) -> TimelineZoomScrollRoute {
        guard isZoomActive else { return .passThrough }
        guard deltaX != 0 || deltaY != 0 else { return .passThrough }
        return abs(deltaY) > abs(deltaX) ? .zoom : .passThrough
    }
}

private final class TimelineZoomTrackingView: NSView {
    var onScroll: ((CGFloat, CGFloat, CGPoint) -> Void)?
    private var interactionGate = TimelineZoomInteractionGate()
    private var localClickMonitor: Any?
    private var localScrollMonitor: Any?
    private var windowResignObserver: NSObjectProtocol?

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil {
            removeEventMonitoring()
        }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        configureEventMonitoring()
        interactionGate.deactivate()
    }

    private func configureEventMonitoring() {
        removeEventMonitoring()

        localClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] event in
            guard let self else { return event }

            let location = self.convert(event.locationInWindow, from: nil)
            if self.bounds.contains(location) {
                self.interactionGate.activate()
            } else {
                self.interactionGate.deactivateIfNeeded(for: location, in: self.bounds)
            }

            return event
        }

        localScrollMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.scrollWheel]
        ) { [weak self] event in
            guard let self else { return event }

            let location = self.convert(event.locationInWindow, from: nil)
            guard self.bounds.contains(location) else {
                return event
            }

            switch TimelineZoomScrollRouting.route(
                deltaX: event.scrollingDeltaX,
                deltaY: event.scrollingDeltaY,
                isZoomActive: self.interactionGate.isActive
            ) {
            case .zoom:
                self.onScroll?(event.scrollingDeltaX, event.scrollingDeltaY, location)
                return nil
            case .passThrough:
                return event
            }
        }

        guard let window else { return }
        windowResignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.interactionGate.deactivate()
            }
        }
    }

    private func removeEventMonitoring() {
        Self.removeEventMonitoring(
            localClickMonitor: localClickMonitor,
            localScrollMonitor: localScrollMonitor,
            windowResignObserver: windowResignObserver
        )
        localClickMonitor = nil
        localScrollMonitor = nil
        windowResignObserver = nil
    }

    private static func removeEventMonitoring(
        localClickMonitor: Any?,
        localScrollMonitor: Any?,
        windowResignObserver: NSObjectProtocol?
    ) {
        if let localClickMonitor {
            NSEvent.removeMonitor(localClickMonitor)
        }

        if let localScrollMonitor {
            NSEvent.removeMonitor(localScrollMonitor)
        }

        if let windowResignObserver {
            NotificationCenter.default.removeObserver(windowResignObserver)
        }
    }
}
#endif

private struct GoalRowFramePreferenceKey: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]

    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct SubtaskCardFramePreferenceKey: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]

    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct GoalRowCentersPreferenceKey: PreferenceKey {
    static let defaultValue: [String: CGFloat] = [:]

    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}
