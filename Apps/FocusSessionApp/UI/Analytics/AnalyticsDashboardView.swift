import SwiftUI

struct AnalyticsDashboardView: View {
    @StateObject private var viewModel: AnalyticsViewModel

    init(viewModel: AnalyticsViewModel = AnalyticsViewModel()) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        GeometryReader { geometry in
            let widthTier = AppResponsiveWidthTier.detail(for: geometry.size.width)
            let contentInsets = DetailDashboardLayoutMetrics.contentInsets(for: widthTier)

            ZStack {
                AppCanvasBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        header
                        summaryGrid(widthTier: widthTier)
                        if widthTier == .compact {
                            VStack(alignment: .leading, spacing: 24) {
                                trendCard
                                focusBreakdownCard
                            }
                        } else {
                            HStack(alignment: .top, spacing: 24) {
                                trendCard
                                focusBreakdownCard
                            }
                        }
                        recentSessionsCard
                        aiVisionAnalyticsCard(widthTier: widthTier)
                    }
                    .padding(.top, contentInsets.top)
                    .padding(.leading, contentInsets.leading)
                    .padding(.trailing, contentInsets.trailing)
                    .padding(.bottom, contentInsets.bottom)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.red)
            }

            DashboardTimeNavigator(
                selectedScope: viewModel.selectedScope,
                referenceTitle: viewModel.referenceTitle,
                timeStrip: viewModel.timeStrip,
                onSelectScope: viewModel.setScope,
                onMoveBackward: viewModel.moveBackward,
                onMoveForward: viewModel.moveForward,
                onSelectDate: viewModel.selectDate
            )
        }
    }

    private func summaryGrid(widthTier: AppResponsiveWidthTier) -> some View {
        let columns: [GridItem] = widthTier == .compact
            ? [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)]
            : Array(repeating: GridItem(.flexible(), spacing: 16), count: 4)

        return LazyVGrid(
            columns: columns,
            spacing: 16
        ) {
            analyticsCard(
                title: "专注时长",
                value: formatDuration(viewModel.summary.focusTimeSeconds),
                detail: "所选范围内的专注时长"
            )
            analyticsCard(
                title: "已完成专注",
                value: "\(viewModel.summary.completedSessionsCount)",
                detail: "所选范围内完成的专注块"
            )
            analyticsCard(
                title: "平均专注时长",
                value: formatDuration(viewModel.summary.averageCompletedSessionSeconds),
                detail: "平均已完成专注块"
            )
            analyticsCard(
                title: "已记录笔记",
                value: "\(viewModel.summary.notesCapturedCount)",
                detail: "记录了笔记的已完成专注"
            )
        }
    }

    private var trendCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(viewModel.trendTitle)
                .font(.headline)
                .foregroundStyle(AppSurfaceTheme.primaryText)

            AnalyticsTrendPieChartView(
                buckets: viewModel.trendBuckets,
                selectedRangeTitle: viewModel.referenceTitle,
                emptyText: "所选范围内还没有完成的专注块。"
            )
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppCardSurface(style: .standard, cornerRadius: 28))
    }

    private var focusBreakdownCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(viewModel.topTasksTitle)
                .font(.headline)
                .foregroundStyle(AppSurfaceTheme.primaryText)

            TaskBreakdownPieChartView(
                rows: viewModel.focusRows,
                emptyText: "所选范围内还没有完成的任务，因此暂时没有可排名的内容。"
            )
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppCardSurface(style: .standard, cornerRadius: 28))
    }

    private var recentSessionsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(viewModel.recentSessionsTitle)
                .font(.headline)
                .foregroundStyle(AppSurfaceTheme.primaryText)

            if viewModel.recentSessions.isEmpty {
                Text("在所选范围内完成几次专注后，它们就会显示在这里。")
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            } else {
                ForEach(viewModel.recentSessions) { session in
                    HStack(alignment: .top, spacing: 12) {
                        Circle()
                            .fill(AppAnalyticsPalette.accent)
                            .frame(width: 10, height: 10)
                            .padding(.top, 6)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(session.intention)
                                .font(.headline)
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 4) {
                            Text(formatDuration(session.durationSeconds))
                                .font(.headline)
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                            Text(session.endedAt, format: .dateTime.month(.abbreviated).day().hour().minute())
                                .font(.caption)
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppCardSurface(style: .standard, cornerRadius: 28))
    }

    private func aiVisionAnalyticsCard(widthTier: AppResponsiveWidthTier) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            // Header
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(AppAnalyticsPalette.accent.opacity(0.18))
                        .frame(width: 38, height: 38)

                    Image(systemName: "sparkles")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(AppAnalyticsPalette.accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("AI 视觉大模型研判洞察")
                        .font(.headline)
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Text("基于自适应连续时间片的多模态视觉实时审计")
                        .font(.subheadline)
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                Spacer()

                HStack(spacing: 6) {
                    Circle()
                        .fill(viewModel.aiVisionSummary != nil ? Color.green : Color.gray.opacity(0.5))
                        .frame(width: 8, height: 8)
                    Text(viewModel.aiVisionSummary != nil ? "已捕获审计" : "就绪中")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(Color.black.opacity(0.06))
                )
            }

            if let ai = viewModel.aiVisionSummary {
                // 1. KPI Grid
                let columns: [GridItem] = widthTier == .compact
                    ? [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
                    : Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

                LazyVGrid(columns: columns, spacing: 12) {
                    aiMetricMiniCard(
                        title: "AI 专注率",
                        value: "\(Int(round(ai.focusRate * 100)))%",
                        detail: "真实专注时间片占比",
                        valueColor: AppFeedbackPalette.positive
                    )
                    aiMetricMiniCard(
                        title: "视觉审计时长",
                        value: formatDuration(ai.totalAuditedSeconds),
                        detail: "专注 \(formatDuration(ai.focusedSeconds)) · 走神 \(formatDuration(ai.distractedSeconds))",
                        valueColor: AppSurfaceTheme.primaryText
                    )
                    aiMetricMiniCard(
                        title: "偏离走神次数",
                        value: "\(ai.distractionCount) 次",
                        detail: ai.distractionCount == 0 ? "未触发偏离警告" : "已被弹框即时干预",
                        valueColor: ai.distractionCount > 0 ? AppFeedbackPalette.caution : AppFeedbackPalette.positive
                    )
                    aiMetricMiniCard(
                        title: "模型平均置信度",
                        value: "\(Int(round(ai.averageConfidence * 100)))%",
                        detail: "多模态视觉研判可信度",
                        valueColor: AppSurfaceTheme.primaryText
                    )
                }

                // 2. Focus vs Distraction Proportion Bar
                VStack(alignment: .leading, spacing: 8) {
                    GeometryReader { barGeo in
                        let totalW = barGeo.size.width
                        let focusedW = max(0, totalW * CGFloat(ai.focusRate))
                        let distractedW = max(0, totalW - focusedW)

                        HStack(spacing: 2) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(AppFeedbackPalette.positive)
                                .frame(width: max(4, focusedW))

                            if ai.distractedSeconds > 0 {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(AppFeedbackPalette.caution)
                                    .frame(width: max(4, distractedW))
                            }
                        }
                    }
                    .frame(height: 10)

                    HStack {
                        HStack(spacing: 4) {
                            Circle().fill(AppFeedbackPalette.positive).frame(width: 8, height: 8)
                            Text("保持专注：\(formatDuration(ai.focusedSeconds)) (\(Int(round(ai.focusRate * 100)))%)")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                        }

                        Spacer()

                        if ai.distractedSeconds > 0 {
                            HStack(spacing: 4) {
                                Circle().fill(AppFeedbackPalette.caution).frame(width: 8, height: 8)
                                Text("偏离走神：\(formatDuration(ai.distractedSeconds)) (\(Int(round((1.0 - ai.focusRate) * 100)))%)")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                            }
                        }
                    }
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.black.opacity(0.03))
                )

                // 3. Distraction Activities Breakdown (if any)
                if !ai.distractionActivities.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("🚨 偏离走神行为分布")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)

                        ForEach(ai.distractionActivities) { item in
                            HStack {
                                Image(systemName: "exclamationmark.circle.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(AppFeedbackPalette.caution)

                                Text(item.activity)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(AppSurfaceTheme.primaryText)

                                Spacer()

                                Text("\(formatDuration(item.totalSeconds)) · \(item.count)次")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.black.opacity(0.025))
                    )
                }

                // 4. Recent Audit Stream
                if !ai.recentVerdicts.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("📋 最近视觉研判流水")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)

                        ForEach(ai.recentVerdicts.prefix(6)) { verdict in
                            HStack(alignment: .top, spacing: 8) {
                                Circle()
                                    .fill(verdict.isFocused ? AppFeedbackPalette.positive : AppFeedbackPalette.caution)
                                    .frame(width: 8, height: 8)
                                    .padding(.top, 5)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text(verdict.currentActivity)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(AppSurfaceTheme.primaryText)

                                        Spacer()

                                        Text(verdict.timestamp.formatted(date: .omitted, time: .standard))
                                            .font(.caption2)
                                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                                    }

                                    if !verdict.reasoning.isEmpty {
                                        Text(verdict.reasoning)
                                            .font(.system(size: 11))
                                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                                            .lineLimit(2)
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.black.opacity(0.025))
                    )
                }
            } else {
                // Empty state
                VStack(spacing: 12) {
                    Image(systemName: "sparkles.tv")
                        .font(.system(size: 34))
                        .foregroundStyle(AppSurfaceTheme.secondaryText.opacity(0.6))
                        .padding(.top, 8)

                    Text("所选时间段暂无 AI 视觉研判数据")
                        .font(.headline)
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Text("在设置中开启「AI 视觉智能监工」并在专注期间运行，大模型将自动研判专注状态、走神偏离并在此呈现完整心流分析。")
                        .font(.subheadline)
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 480)
                        .padding(.bottom, 8)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppCardSurface(style: .standard, cornerRadius: 28))
    }

    private func aiMetricMiniCard(title: String, value: String, detail: String, valueColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundStyle(AppSurfaceTheme.secondaryText)

            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(valueColor)

            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(AppSurfaceTheme.secondaryText)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppCardSurface(style: .soft, cornerRadius: 16))
    }

    private func analyticsCard(title: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .foregroundStyle(AppSurfaceTheme.secondaryText)

            Text(value)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(AppSurfaceTheme.secondaryText)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppCardSurface(style: .soft, cornerRadius: 22))
    }

    private func formatDuration(_ seconds: Int) -> String {
        if seconds < 60 {
            return "\(seconds)s"
        }
        let minutes = seconds / 60
        if minutes >= 60 {
            return "\(minutes / 60)h \(minutes % 60)m"
        }
        return "\(minutes)m"
    }
}
