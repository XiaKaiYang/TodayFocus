import SwiftUI
import FocusSessionCore

struct NotesLibraryView: View {
    @StateObject private var viewModel: NotesLibraryViewModel

    init(viewModel: NotesLibraryViewModel = NotesLibraryViewModel(initialFilterAll: true)) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        GeometryReader { geometry in
            let widthTier = AppResponsiveWidthTier.detail(for: geometry.size.width)
            let notesListWidth = min(360, max(280, geometry.size.width * 0.30))
            let contentInsets = DetailDashboardLayoutMetrics.contentInsets(for: widthTier)

            ZStack {
                AppCanvasBackground()

                VStack(alignment: .leading, spacing: 24) {
                    pageHeader

                    Group {
                        if widthTier == .compact {
                            VStack(alignment: .leading, spacing: 20) {
                                notesListColumn
                                    .frame(maxWidth: .infinity)
                                    .frame(minHeight: 240)

                                noteDetailColumn
                                    .frame(maxWidth: .infinity)
                                    .frame(minHeight: 320)
                            }
                        } else {
                            HStack(alignment: .top, spacing: 20) {
                                notesListColumn
                                    .frame(width: notesListWidth)
                                    .frame(maxHeight: .infinity)

                                noteDetailColumn
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .padding(.top, contentInsets.top)
                .padding(.leading, contentInsets.leading)
                .padding(.trailing, contentInsets.trailing)
                .padding(.bottom, contentInsets.bottom)
            }
        }
        .sheet(isPresented: $viewModel.isPresentingComposer) {
            noteComposerSheet
        }
    }

    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(AppDangerPalette.text)
            }

            notesHeatmapCard
        }
    }

    private var notesListColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "note.text")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AppSurfaceTheme.coralText)

                Text("专注笔记")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Spacer()

                Button {
                    viewModel.presentAddNote()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                        Text("记笔记")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(AppSurfaceTheme.coralText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(
                        Capsule()
                            .fill(AppSurfaceTheme.coralClay.opacity(0.12))
                    )
                    .overlay(
                        Capsule()
                            .stroke(AppSurfaceTheme.coralClay.opacity(0.35), lineWidth: 0.8)
                    )
                }
                .buttonStyle(.plain)
                .fixedSize()
                .help("手动添加个人思考与复盘笔记")

                Text("\(viewModel.entries.count) 篇")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(AppSurfaceTheme.sandSunken.opacity(0.6))
                            .overlay(
                                Capsule()
                                    .stroke(AppSurfaceTheme.sandBorder.opacity(0.5), lineWidth: 0.8)
                            )
                    )
            }
            .padding(.horizontal, 2)
            .padding(.top, 2)

            Rectangle()
                .fill(AppSurfaceTheme.sandBorder.opacity(0.5))
                .frame(height: 1)

            if viewModel.entries.isEmpty {
                emptyListState
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(viewModel.entries) { entry in
                            noteRow(entry)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AppCardSurface(style: .standard, cornerRadius: 28))
    }

    private var noteDetailColumn: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let selectedEntry = viewModel.selectedEntry {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(selectedEntry.title)
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)

                            HStack(spacing: 8) {
                                if let moodEmoji = selectedEntry.moodEmoji {
                                    Text(moodEmoji)
                                }
                                Text(selectedEntry.endedAtText)
                                Text("•")
                                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
                                Text(selectedEntry.relativeEndedText)
                                if let durationText = selectedEntry.durationText {
                                    Text("•")
                                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                                    Text(durationText)
                                }
                            }
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                        }

                        Spacer()

                        Button {
                            viewModel.presentEditNote(selectedEntry)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "pencil")
                                    .font(.system(size: 11, weight: .semibold))
                                Text("编辑")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                            }
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .background(
                                Capsule()
                                    .fill(AppSurfaceTheme.sandSunken.opacity(0.6))
                            )
                            .overlay(
                                Capsule()
                                    .stroke(AppSurfaceTheme.sandBorder.opacity(0.6), lineWidth: 0.8)
                            )
                        }
                        .buttonStyle(.plain)
                        .fixedSize()

                        Button(role: .destructive) {
                            viewModel.deleteSelectedEntry()
                        } label: {
                            Label(AppText.tr("Delete"), systemImage: "trash")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                        }
                        .buttonStyle(
                            AppGlassButtonStyle(
                                cornerRadius: 999,
                                tint: AppDangerPalette.solid,
                                foregroundColor: AppDangerPalette.text
                            )
                        )
                    }
                }

                Rectangle()
                    .fill(AppSurfaceTheme.sandBorder.opacity(0.5))
                    .frame(height: 1)

                ScrollView {
                    Text(selectedEntry.body)
                        .font(.system(size: 15, weight: .regular, design: .rounded))
                        .lineSpacing(6)
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .textSelection(.enabled)
                }
            } else {
                emptyDetailState
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AppCardSurface(style: .standard, cornerRadius: 28))
    }

    private var emptyListState: some View {
        VStack(spacing: 12) {
            Spacer()

            Image(systemName: "square.and.pencil")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(AppSurfaceTheme.tertiaryText)

            Text(viewModel.emptyListTitle)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            Text(viewModel.emptyListMessage)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 6)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyDetailState: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "text.book.closed")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(AppSurfaceTheme.tertiaryText)

            Text(viewModel.emptyDetailTitle)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            Text(viewModel.emptyDetailMessage)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            Button {
                viewModel.presentAddNote()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 13, weight: .semibold))
                    Text("记录第一篇思考")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(AppSurfaceTheme.onCoralText)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(
                    Capsule()
                        .fill(AppSurfaceTheme.coralClay)
                )
                .shadow(color: AppSurfaceTheme.coralGlow.opacity(0.35), radius: 8, y: 3)
            }
            .buttonStyle(.plain)
            .fixedSize()
            .padding(.top, 4)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func noteRow(_ entry: NotesLibraryEntry) -> some View {
        let isSelected = viewModel.selectedEntryID == entry.id

        return Button {
            viewModel.selectEntry(entry)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(isSelected ? AppSurfaceTheme.coralClayDark : AppSurfaceTheme.coralClay)
                        .frame(width: 4, height: 38)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.title)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            if let moodEmoji = entry.moodEmoji {
                                Text(moodEmoji)
                                    .font(.system(size: 11))
                            }

                            Text(entry.endedAtText)
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.tertiaryText)
                        }

                        Text(entry.preview)
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 4)

                    if let durationText = entry.durationText {
                        Text(durationText)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? AppSurfaceTheme.sandRaised : AppSurfaceTheme.sandSunken.opacity(0.45))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(
                                isSelected ? AppSurfaceTheme.coralClayDark.opacity(0.5) : AppSurfaceTheme.sandBorder.opacity(0.4),
                                lineWidth: isSelected ? 1.2 : 0.8
                            )
                    )
            )
        }
        .buttonStyle(.plain)
        .focusable(false)
        .focusEffectDisabled()
    }

    private var noteComposerSheet: some View {
        ZStack {
            AppCanvasBackground()

            VStack(alignment: .leading, spacing: 20) {
                // Sheet Header
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(viewModel.isEditing ? "编辑专注笔记" : "记录思考笔记")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)

                        Text("随时记下你的顿悟、灵感、深度思考或专注复盘")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    }

                    Spacer()

                    Button {
                        viewModel.dismissComposer()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                            .padding(8)
                            .background(Circle().fill(Color.black.opacity(0.04)))
                    }
                    .buttonStyle(.plain)
                }

                // 标题输入
                VStack(alignment: .leading, spacing: 8) {
                    Text("笔记标题")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)

                    AppPromptedTextField("输入标题（如：今日思考、架构顿悟、复盘总结）", text: $viewModel.draftTitle)
                }

                // 心情状态选择
                VStack(alignment: .leading, spacing: 8) {
                    Text("心得状态")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)

                    HStack(spacing: 8) {
                        moodButton(mood: .focused, emoji: "🤩", title: "极佳")
                        moodButton(mood: .neutral, emoji: "😐", title: "平和")
                        moodButton(mood: .distracted, emoji: "😞", title: "需改进")
                    }
                }

                // 笔记内容 (多行 TextEditor)
                VStack(alignment: .leading, spacing: 8) {
                    Text("思考内容")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)

                    AppPromptedTextEditor(
                        prompt: "在此写下你的个人思考、复盘洞察或行动清单...",
                        text: $viewModel.draftBody,
                        fontSize: 15,
                        cornerRadius: 16,
                        horizontalInset: 14,
                        verticalInset: 12
                    )
                    .frame(minHeight: 180)
                }

                // 日期与时间
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("笔记时间")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)

                        DatePicker(
                            "",
                            selection: $viewModel.draftDate,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                        .datePickerStyle(.compact)
                        .labelsHidden()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(AppInputSurface(cornerRadius: 12))
                    }

                    Spacer()
                }

                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(.callout)
                        .foregroundStyle(AppDangerPalette.text)
                }

                // Action Buttons
                HStack(spacing: 12) {
                    Spacer()

                    Button(AppText.tr("Cancel")) {
                        viewModel.dismissComposer()
                    }
                    .buttonStyle(AppGlassButtonStyle())

                    Button("保存笔记") {
                        viewModel.saveDraftNote()
                    }
                    .buttonStyle(AppAccentButtonStyle())
                    .disabled(viewModel.draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && viewModel.draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.top, 4)
            }
            .padding(28)
            .frame(width: 540)
        }
    }

    private func moodButton(mood: SessionReflectionMood, emoji: String, title: String) -> some View {
        let isSelected = viewModel.draftMood == mood
        return Button {
            viewModel.draftMood = mood
        } label: {
            HStack(spacing: 6) {
                Text(emoji)
                    .font(.system(size: 15))
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .bold : .medium, design: .rounded))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(isSelected ? AppSurfaceTheme.coralClayDark.opacity(0.16) : Color.black.opacity(0.04))
            )
            .overlay(
                Capsule()
                    .stroke(isSelected ? AppSurfaceTheme.coralClayDark : AppSurfaceTheme.sandBorder.opacity(0.5), lineWidth: 1)
            )
            .foregroundStyle(isSelected ? AppSurfaceTheme.coralText : AppSurfaceTheme.secondaryText)
        }
        .buttonStyle(.plain)
    }

    private var notesHeatmapCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AppSurfaceTheme.coralText)

                    Text("思考热力图")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    HStack(spacing: 8) {
                        Text("共 \(viewModel.totalNotesCount) 篇思考")
                        Text("•")
                            .foregroundStyle(AppSurfaceTheme.tertiaryText)
                        Text("记录活跃 \(viewModel.activeDaysCount) 天")
                        if viewModel.currentStreakDays > 0 {
                            Text("•")
                                .foregroundStyle(AppSurfaceTheme.tertiaryText)
                            Text("连续 \(viewModel.currentStreakDays) 天")
                        }
                    }
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                Spacer()

                HStack(spacing: 8) {
                    // Range selector: 全年 / 半年
                    HStack(spacing: 2) {
                        ForEach(NotesHeatmapRange.allCases) { range in
                            let isSelected = viewModel.heatmapRange == range
                            Button {
                                viewModel.setHeatmapRange(range)
                            } label: {
                                Text(range.rawValue)
                                    .font(.system(size: 11, weight: isSelected ? .bold : .medium, design: .rounded))
                                    .foregroundStyle(isSelected ? AppSurfaceTheme.coralText : AppSurfaceTheme.secondaryText)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3.5)
                                    .background(
                                        Capsule()
                                            .fill(isSelected ? AppSurfaceTheme.coralClay.opacity(0.14) : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                    .background(
                        Capsule()
                            .fill(Color.black.opacity(0.04))
                            .overlay(
                                Capsule()
                                    .stroke(AppSurfaceTheme.sandBorder.opacity(0.4), lineWidth: 0.8)
                            )
                    )

                    Button {
                        viewModel.showAllNotes()
                    } label: {
                        HStack(spacing: 4) {
                            Text("全部")
                                .font(.system(size: 11, weight: viewModel.isShowingAllNotes ? .bold : .medium, design: .rounded))
                            Text("(\(viewModel.totalNotesCount))")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                        }
                        .foregroundStyle(viewModel.isShowingAllNotes ? AppSurfaceTheme.coralText : AppSurfaceTheme.secondaryText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(viewModel.isShowingAllNotes ? AppSurfaceTheme.coralClay.opacity(0.14) : Color.black.opacity(0.04))
                        )
                        .overlay(
                            Capsule()
                                .stroke(viewModel.isShowingAllNotes ? AppSurfaceTheme.coralClayDark.opacity(0.4) : AppSurfaceTheme.sandBorder.opacity(0.4), lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)

                    if let selectedDateTitle = viewModel.selectedHeatmapDateTitle {
                        Button {
                            viewModel.clearDateFilter()
                        } label: {
                            HStack(spacing: 4) {
                                Text(selectedDateTitle)
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundStyle(AppSurfaceTheme.coralText)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(AppSurfaceTheme.coralClay.opacity(0.16))
                            )
                            .overlay(
                                Capsule()
                                    .stroke(AppSurfaceTheme.coralClayDark.opacity(0.5), lineWidth: 0.8)
                            )
                        }
                        .buttonStyle(.plain)
                        .help("点击清除日期筛选，查看全部思考笔记")
                    }

                    HStack(spacing: 4) {
                        Text("少")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.tertiaryText)

                        heatmapLegendBlock(color: AppSurfaceTheme.sandSunken.opacity(0.7))
                        heatmapLegendBlock(color: AppSurfaceTheme.coralClay.opacity(0.35))
                        heatmapLegendBlock(color: AppSurfaceTheme.coralClay.opacity(0.70))
                        heatmapLegendBlock(color: AppSurfaceTheme.coralClayDark)

                        Text("多")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.tertiaryText)
                    }
                }
            }

            HStack(alignment: .top, spacing: 8) {
                VStack(spacing: 2) {
                    Text("")
                        .font(.system(size: 10))
                        .frame(height: 14)

                    weekdayLabel("一")
                    weekdaySpacer
                    weekdayLabel("三")
                    weekdaySpacer
                    weekdayLabel("五")
                    weekdaySpacer
                    weekdayLabel("日")
                }

                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 2) {
                            ForEach(viewModel.heatmapWeeks) { week in
                                VStack(spacing: 2) {
                                    Text(week.monthLabel ?? " ")
                                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                                        .frame(height: 14)

                                    ForEach(week.days) { day in
                                        heatmapDayCell(day)
                                    }
                                }
                                .id(week.id)
                            }
                        }
                        .padding(.horizontal, 2)
                        .padding(.bottom, 2)
                    }
                    .onAppear {
                        proxy.scrollTo("current-week", anchor: .trailing)
                    }
                    .onChange(of: viewModel.heatmapRange) { _ in
                        proxy.scrollTo("current-week", anchor: .trailing)
                    }
                }
            }
        }
        .padding(16)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    private func heatmapDayCell(_ day: NotesHeatmapDay) -> some View {
        let isSelected = viewModel.isDateSelected(day.date)

        let cellColor: Color = {
            if day.isFuture {
                return Color.black.opacity(0.02)
            }
            switch day.level {
            case 1:
                return AppSurfaceTheme.coralClay.opacity(0.35)
            case 2:
                return AppSurfaceTheme.coralClay.opacity(0.70)
            case 3:
                return AppSurfaceTheme.coralClayDark
            default:
                return AppSurfaceTheme.sandSunken.opacity(0.65)
            }
        }()

        let dayFormatted = viewModel.formattedHeatmapDate(day.date)
        let tooltip = day.isFuture
            ? "\(dayFormatted) (未到达)"
            : "\(dayFormatted) · \(day.count) 篇思考笔记\(day.isToday ? " (今日)" : "")"

        return Button {
            if !day.isFuture {
                viewModel.selectHeatmapDate(day.date)
            }
        } label: {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(cellColor)
                .frame(width: 12.5, height: 12.5)
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(
                            isSelected
                                ? AppSurfaceTheme.primaryText
                                : (day.isToday ? AppSurfaceTheme.coralClayDark : Color.black.opacity(0.06)),
                            lineWidth: isSelected ? 1.6 : (day.isToday ? 1.2 : 0.6)
                        )
                )
        }
        .buttonStyle(.plain)
        .disabled(day.isFuture)
        .help(tooltip)
    }

    private func weekdayLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .foregroundStyle(AppSurfaceTheme.tertiaryText)
            .frame(width: 12, height: 12.5)
    }

    private var weekdaySpacer: some View {
        Spacer()
            .frame(width: 12, height: 12.5)
    }

    private func heatmapLegendBlock(color: Color) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(color)
            .frame(width: 9.5, height: 9.5)
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(Color.black.opacity(0.08), lineWidth: 0.5)
            )
    }
}
