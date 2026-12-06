import SwiftUI
#if os(macOS)
import AppKit
#endif

struct TasksDashboardView: View {
    @ObservedObject private var viewModel: TasksViewModel
    var analyticsViewModel: AnalyticsViewModel? = nil
    @StateObject private var fallbackAnalyticsViewModel = AnalyticsViewModel()

    private var effectiveAnalyticsViewModel: AnalyticsViewModel {
        analyticsViewModel ?? fallbackAnalyticsViewModel
    }

    @State private var collapsedPriorities: Set<TaskPriority> = []
    @State private var selectedScope: TasksDashboardScope = .today
    @State private var expandedParentTaskIDs: Set<UUID> = []
    @State private var seenParentTaskIDs: Set<UUID> = []
    @State private var draggedTaskID: UUID?
    @State private var draggedTaskTranslation: CGFloat = 0
    @State private var taskRowFrames: [UUID: CGRect] = [:]
    @State private var taskDragStartFrames: [UUID: CGRect] = [:]
    @State private var focusedParentTaskID: UUID?
    @State private var isCompletedSectionCollapsed = true
    private let isShortcutBlocked: Bool
    private let onTaskStarted: () -> Void
    private let taskListCoordinateSpace = "tasks-list"

    init(
        viewModel: TasksViewModel = TasksViewModel(),
        analyticsViewModel: AnalyticsViewModel? = nil,
        isShortcutBlocked: Bool = false,
        onTaskStarted: @escaping () -> Void = {}
    ) {
        _viewModel = ObservedObject(wrappedValue: viewModel)
        self.analyticsViewModel = analyticsViewModel
        self.isShortcutBlocked = isShortcutBlocked
        self.onTaskStarted = onTaskStarted
    }

    var body: some View {
        let prioritySections = viewModel.prioritySections(in: selectedScope)

        ZStack {
            AppCanvasBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    headerRow

                    if selectedScope == .today {
                        TaskDurationBarChartCard(
                            tasksViewModel: viewModel,
                            analyticsViewModel: effectiveAnalyticsViewModel
                        )
                    }

                    if prioritySections.isEmpty {
                        Text(selectedScope == .today ? AppText.tr("No active tasks") : AppText.tr("No tasks for tomorrow"))
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.tertiaryText)
                    } else {
                        ForEach(prioritySections) { section in
                            prioritySection(section, scope: selectedScope)
                        }
                    }

                    if selectedScope == .today {
                        let todayCompleted = viewModel.todayCompletedTasks
                        if !todayCompleted.isEmpty {
                            todayCompletedSection(todayCompleted)
                        }
                    }
                }
                .padding(.horizontal, 32)
                .padding(.top, 28)
                .padding(.bottom, 112)
            }
            .scrollDisabled(draggedTaskID != nil)
            .coordinateSpace(name: taskListCoordinateSpace)
            .onPreferenceChange(TaskRowFramePreferenceKey.self) { updatedFrames in
                guard draggedTaskID == nil else { return }
                taskRowFrames = updatedFrames
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            #if os(macOS)
            TodaySpaceShortcutAnchorView(
                context: TodaySpaceShortcutContext(
                    isTodayScope: selectedScope == .today,
                    isComposerPresented: viewModel.isPresentingCreateSheet,
                    isPopoverPresented: focusedParentTaskID != nil,
                    isExternalOverlayPresented: isShortcutBlocked
                ),
                onTriggerCreate: {
                    viewModel.presentCreateSheet()
                }
            )
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            #endif
        }
        .overlay(alignment: .bottom) {
            scopeSwitcher
        }
        .onAppear {
            selectedScope = .today
            effectiveAnalyticsViewModel.load()
            syncExpandedParentTaskIDs()
            syncInitialCollapsedState()
        }
        .onChange(of: viewModel.prioritySections(in: .today).flatMap(\.tasks).map(\.id)) { _, _ in
            syncExpandedParentTaskIDs()
            syncPriorityExpansionOnDataChange()
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 16) {
            Text(selectedScope.title)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            Spacer(minLength: 20)

            if selectedScope == .today {
                Button("Create") {
                    viewModel.presentCreateSheet()
                }
                .buttonStyle(NeumorphicPrimaryButtonStyle())
            }
        }
    }

    private func taskActionRow(task: FocusTask, scope: TasksDashboardScope) -> some View {
        ViewThatFits(in: .horizontal) {
            taskActionRowContent(task: task, scope: scope)

            VStack(alignment: .leading, spacing: 8) {
                Text(task.isCountUp ? "正计时" : AppText.format("%d min", task.estimatedMinutes))
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)

                taskActionButtons(task: task, scope: scope)
            }
        }
    }

    private func taskDescriptionBlock(task: FocusTask) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                Text(task.title)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(task.isCompleted ? AppSurfaceTheme.secondaryText : AppSurfaceTheme.primaryText)
                    .strikethrough(task.isCompleted, color: AppSurfaceTheme.tertiaryText)

                taskRecurrenceBadge(for: task)
                linkedTaskBadge(for: task)

                Spacer(minLength: 0)
            }

            if let details = task.details, !details.isEmpty {
                Text(details)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(task.isCompleted ? AppSurfaceTheme.tertiaryText : AppSurfaceTheme.secondaryText)
                    .lineLimit(2)
            }

            if let repeatSummary = taskRepeatSummaryText(for: task) {
                Text(repeatSummary)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
                    .lineLimit(1)
            }

        }
        .opacity(task.isCompleted ? 0.74 : 1)
    }

    private func prioritySection(
        _ section: TaskPrioritySection,
        scope: TasksDashboardScope
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                toggleSection(section.priority)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: collapsedPriorities.contains(section.priority) ? "chevron.right" : "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)

                    Text(section.title)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Text("\(section.tasks.count)")
                        .font(.system(size: 17, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)

                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)

            if !collapsedPriorities.contains(section.priority) {
                if section.tasks.isEmpty {
                    Text("No tasks yet")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                        .padding(.leading, 30)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(section.tasks.enumerated()), id: \.element.id) { index, task in
                            taskRow(task, section: section, scope: scope)

                            if index < section.tasks.count - 1 {
                                Divider()
                                    .padding(.leading, scope == .today ? 52 : 20)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func todayCompletedSection(_ tasks: [FocusTask]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isCompletedSectionCollapsed.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isCompletedSectionCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)

                    Text("今日已完成")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Text("\(tasks.count)")
                        .font(.system(size: 17, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)

                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)

            if !isCompletedSectionCollapsed {
                VStack(spacing: 0) {
                    ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                        completedTaskRow(task)

                        if index < tasks.count - 1 {
                            Divider()
                                .padding(.leading, 52)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func completedTaskRow(_ task: FocusTask) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(AppSurfaceTheme.tertiaryText.opacity(0.6))

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
                    .strikethrough(true, color: AppSurfaceTheme.tertiaryText.opacity(0.5))

                if let completedAt = task.completedAt {
                    Text(completedAt, style: .time)
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText.opacity(0.7))
                }
            }

            Spacer(minLength: 0)

            Button {
                viewModel.restoreTask(task)
            } label: {
                Text("恢复")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.5))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(AppSurfaceTheme.outline.opacity(0.6), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 14)
        .padding(.leading, 20)
        .padding(.trailing, 16)
    }

    private func taskRow(
        _ task: FocusTask,
        section: TaskPrioritySection,
        scope: TasksDashboardScope
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            taskParentRow(task: task, scope: scope)

            if scope == .today, task.hasSubtasks, expandedParentTaskIDs.contains(task.id) {
                VStack(spacing: 0) {
                    ForEach(Array(task.subtasks.enumerated()), id: \.element.id) { index, subtask in
                        taskSubtaskRow(task: task, subtask: subtask)

                        if index < task.subtasks.count - 1 {
                            Divider()
                                .padding(.leading, 72)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 16)
        .padding(.leading, 20)
        .padding(.trailing, 4)
        .background(taskRowFrameReader(for: task))
        .offset(y: dragOffset(for: task))
        .zIndex(draggedTaskID == task.id ? 1 : 0)
        .opacity(draggedTaskID == task.id ? 0.94 : 1)
        .shadow(
            color: draggedTaskID == task.id ? Color.black.opacity(0.12) : .clear,
            radius: draggedTaskID == task.id ? 16 : 0,
            x: 0,
            y: draggedTaskID == task.id ? 10 : 0
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named(taskListCoordinateSpace))
                .onChanged { value in
                    guard scope == .today else { return }
                    handleTaskDragChanged(for: task, translation: value.translation.height)
                }
                .onEnded { _ in
                    guard scope == .today else { return }
                    handleTaskDragEnded(for: task, in: section)
                }
        )
    }

    private func taskParentRow(task: FocusTask, scope: TasksDashboardScope) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) {
                taskLeadingControl(for: task, scope: scope)
                taskDescriptionBlock(task: task)
                    .frame(maxWidth: .infinity, alignment: .leading)
                taskActionRow(task: task, scope: scope)
                    .layoutPriority(1)
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    taskLeadingControl(for: task, scope: scope)
                    taskDescriptionBlock(task: task)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                taskActionRow(task: task, scope: scope)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private func taskLeadingControl(for task: FocusTask, scope: TasksDashboardScope) -> some View {
        if scope == .today {
            if task.hasSubtasks {
                parentHierarchyToggle(for: task)
            } else {
                completionToggle(for: task)
            }
        }
    }

    private func completionToggle(for task: FocusTask) -> some View {
        Button {
            if task.isCompleted {
                viewModel.restoreTask(task)
            } else {
                let priority = task.priority
                viewModel.markTaskCompleted(task)
                autoAdvancePriorityExpansion(afterCompleting: priority)
            }
        } label: {
            ZStack {
                if task.isCompleted {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(AppSurfaceTheme.deepTeal)
                        .frame(width: 26, height: 26)
                        .shadow(color: AppSurfaceTheme.deepTealGlow, radius: 4, y: 2)

                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AppSurfaceTheme.invertedText)
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(AppSurfaceTheme.sandSunken)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(priorityTint(for: task.priority).opacity(0.8), lineWidth: 1.5)
                        )
                        .frame(width: 26, height: 26)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
    }

    private func parentHierarchyToggle(for task: FocusTask) -> some View {
        Button {
            toggleParentExpansion(for: task)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: expandedParentTaskIDs.contains(task.id) ? "chevron.down" : "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(priorityTint(for: task.priority), lineWidth: 2)
                        .frame(width: 28, height: 28)

                    Image(systemName: "list.bullet.indent")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(priorityTint(for: task.priority))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
    }

    private func taskSubtaskRow(task: FocusTask, subtask: TaskSubtask) -> some View {
        HStack(alignment: .center, spacing: 12) {
            subtaskCompletionToggle(task: task, subtask: subtask)

            Text(subtask.title)
                .font(.system(size: 17, weight: .medium, design: .rounded))
                .foregroundStyle(subtask.isCompleted ? AppSurfaceTheme.secondaryText : AppSurfaceTheme.primaryText)
                .strikethrough(subtask.isCompleted, color: AppSurfaceTheme.tertiaryText)

            Spacer(minLength: 0)
        }
        .padding(.leading, 44)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
    }

    private func subtaskCompletionToggle(task: FocusTask, subtask: TaskSubtask) -> some View {
        Button {
            let priority = task.priority
            viewModel.toggleTaskSubtaskCompletion(subtask, in: task)
            autoAdvancePriorityExpansion(afterCompleting: priority)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(priorityTint(for: task.priority), lineWidth: 2)
                    .frame(width: 28, height: 28)

                if subtask.isCompleted {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(priorityTint(for: task.priority))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func taskActionRowContent(task: FocusTask, scope: TasksDashboardScope) -> some View {
        HStack(spacing: 8) {
            Text(task.isCountUp ? "正计时" : AppText.format("%d min", task.estimatedMinutes))
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.tertiaryText)

            taskActionButtons(task: task, scope: scope)
        }
    }

    private func taskActionButtons(
        task: FocusTask,
        scope: TasksDashboardScope
    ) -> some View {
        HStack(spacing: 8) {
            if scope == .today && !task.isCompleted {
                focusSelectionButton(for: task)
            }

            Button("Edit") {
                viewModel.presentEditSheet(for: task)
            }
            .buttonStyle(AppGlassButtonStyle())

            Button("Delete") {
                viewModel.deleteTask(task)
            }
            .buttonStyle(
                AppGlassButtonStyle(
                    tint: AppDangerPalette.soft,
                    foregroundColor: AppDangerPalette.text
                )
            )
            .lineLimit(1)
        }
    }

    private func focusSelectionButton(for task: FocusTask) -> some View {
        let remainingSubtasks = task.subtasks.filter { !$0.isCompleted }

        return Button {
            handleFocusSelection(for: task, remainingSubtasks: remainingSubtasks)
        } label: {
            Text("Select")
                .lineLimit(1)
                .frame(minWidth: 78)
        }
        .buttonStyle(NeumorphicPrimaryButtonStyle(cornerRadius: 12))
        .popover(
            isPresented: focusSelectionPopoverBinding(for: task),
            attachmentAnchor: .rect(.bounds),
            arrowEdge: .bottom
        ) {
            subtaskFocusPopover(for: task)
        }
    }

    private func handleFocusSelection(for task: FocusTask, remainingSubtasks: [TaskSubtask]) {
        guard task.hasSubtasks else {
            if viewModel.startFocus(for: task) {
                onTaskStarted()
            }
            return
        }

        guard remainingSubtasks.isEmpty == false else {
            return
        }

        if remainingSubtasks.count == 1, let remainingSubtask = remainingSubtasks.first {
            if viewModel.startFocus(for: task, subtask: remainingSubtask) {
                onTaskStarted()
            }
            return
        }

        focusedParentTaskID = task.id
    }

    private func focusSelectionPopoverBinding(for task: FocusTask) -> Binding<Bool> {
        Binding(
            get: { focusedParentTaskID == task.id },
            set: { isPresented in
                if isPresented {
                    focusedParentTaskID = task.id
                } else if focusedParentTaskID == task.id {
                    focusedParentTaskID = nil
                }
            }
        )
    }

    private func subtaskFocusPopover(for task: FocusTask) -> some View {
        let remainingSubtasks = task.subtasks.filter { !$0.isCompleted }

        return VStack(alignment: .leading, spacing: 8) {
            Text(task.title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.secondaryText)

            ForEach(remainingSubtasks) { subtask in
                Button {
                    focusedParentTaskID = nil
                    if viewModel.startFocus(for: task, subtask: subtask) {
                        onTaskStarted()
                    }
                } label: {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(subtask.title)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)

                            Text(task.isCountUp ? "正计时" : AppText.format("%d min", task.estimatedMinutes))
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                        }

                        Spacer(minLength: 12)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(AppSurfaceTheme.taskSelectorWarmBorder.opacity(0.10))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(AppSurfaceTheme.taskSelectorWarmBorder.opacity(0.24), lineWidth: 1)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(minWidth: 280, maxWidth: 320, alignment: .leading)
        .background(
            AppGlassRoundedSurface(
                cornerRadius: 22,
                tint: AppSurfacePalette.warmTintDeep
            )
        )
        .padding(8)
    }

    private func toggleSection(_ priority: TaskPriority) {
        if collapsedPriorities.contains(priority) {
            collapsedPriorities.remove(priority)
        } else {
            collapsedPriorities.insert(priority)
        }
    }

    private func syncInitialCollapsedState() {
        let sections = viewModel.prioritySections(in: .today)
        let activePriorities = Set(sections.map(\.priority))
        let priorityOrder: [TaskPriority] = [.high, .medium, .low, .none]

        var expandedPriority: TaskPriority?
        for priority in priorityOrder {
            if activePriorities.contains(priority) {
                expandedPriority = priority
                break
            }
        }

        let allPriorities = Set(TaskPriority.allCases)
        if let expandedPriority {
            collapsedPriorities = allPriorities.subtracting([expandedPriority])
        } else {
            collapsedPriorities = allPriorities
        }
    }

    private func autoAdvancePriorityExpansion(afterCompleting completedPriority: TaskPriority) {
        guard selectedScope == .today else { return }

        let remainingSections = viewModel.prioritySections(in: .today)
        let activePriorities = Set(remainingSections.map(\.priority))

        // If the completed priority still has uncompleted tasks, do not advance
        if activePriorities.contains(completedPriority) {
            return
        }

        let priorityOrder: [TaskPriority] = [.high, .medium, .low, .none]
        guard let currentIndex = priorityOrder.firstIndex(of: completedPriority) else { return }

        // Find the next priority in order that has remaining tasks
        if let nextPriority = priorityOrder[(currentIndex + 1)...].first(where: { activePriorities.contains($0) }) {
            withAnimation(.easeInOut(duration: 0.25)) {
                collapsedPriorities.insert(completedPriority)
                collapsedPriorities.remove(nextPriority)
            }
        }
    }

    private func syncPriorityExpansionOnDataChange() {
        guard selectedScope == .today else { return }
        let sections = viewModel.prioritySections(in: .today)
        let activePriorities = Set(sections.map(\.priority))
        let priorityOrder: [TaskPriority] = [.high, .medium, .low, .none]

        // Check if any active priority is currently expanded
        let hasActiveExpanded = activePriorities.contains(where: { !collapsedPriorities.contains($0) })
        if !hasActiveExpanded {
            // No active section is currently expanded; expand the highest priority that has remaining tasks
            if let firstActive = priorityOrder.first(where: { activePriorities.contains($0) }) {
                withAnimation(.easeInOut(duration: 0.25)) {
                    collapsedPriorities.remove(firstActive)
                }
            }
        }
    }

    private func toggleParentExpansion(for task: FocusTask) {
        withAnimation(.easeInOut(duration: 0.18)) {
            if expandedParentTaskIDs.contains(task.id) {
                expandedParentTaskIDs.remove(task.id)
            } else {
                expandedParentTaskIDs.insert(task.id)
            }
        }
    }

    private func syncExpandedParentTaskIDs() {
        let availableTaskIDs = Set(
            viewModel.prioritySections(in: .today)
                .flatMap(\.tasks)
                .filter(\.hasSubtasks)
                .map(\.id)
        )
        let newTaskIDs = availableTaskIDs.subtracting(seenParentTaskIDs)
        expandedParentTaskIDs.formUnion(newTaskIDs)
        expandedParentTaskIDs.formIntersection(availableTaskIDs)
        seenParentTaskIDs.formUnion(availableTaskIDs)
    }

    private func taskRowFrameReader(for task: FocusTask) -> some View {
        GeometryReader { geometry in
            Color.clear.preference(
                key: TaskRowFramePreferenceKey.self,
                value: [task.id: geometry.frame(in: .named(taskListCoordinateSpace))]
            )
        }
    }

    private func dragOffset(for task: FocusTask) -> CGFloat {
        guard draggedTaskID == task.id else {
            return 0
        }

        return draggedTaskTranslation
    }

    private func handleTaskDragChanged(for task: FocusTask, translation: CGFloat) {
        guard draggedTaskID == nil || draggedTaskID == task.id else { return }

        if draggedTaskID == nil {
            draggedTaskID = task.id
            taskDragStartFrames = taskRowFrames
        }

        draggedTaskTranslation = translation
    }

    private func handleTaskDragEnded(for task: FocusTask, in section: TaskPrioritySection) {
        guard draggedTaskID == task.id else { return }

        let dragTranslation = draggedTaskTranslation
        let stableFrames = taskDragStartFrames.isEmpty ? taskRowFrames : taskDragStartFrames
        defer {
            draggedTaskID = nil
            draggedTaskTranslation = 0
            taskDragStartFrames = [:]
        }

        guard abs(dragTranslation) > 8 else {
            return
        }

        guard let sourceFrame = stableFrames[task.id] else {
            return
        }

        let draggedMidY = sourceFrame.midY + dragTranslation
        let candidateTasks = section.tasks.filter { $0.id != task.id }
        let nearestTask = candidateTasks.min { lhs, rhs in
            guard
                let lhsFrame = stableFrames[lhs.id],
                let rhsFrame = stableFrames[rhs.id]
            else {
                return false
            }

            return abs(lhsFrame.midY - draggedMidY) < abs(rhsFrame.midY - draggedMidY)
        }

        guard let nearestTask else {
            return
        }

        withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
            viewModel.moveTask(task.id, to: nearestTask.id)
        }
    }

    private func priorityTint(for priority: TaskPriority) -> Color {
        AppPriorityPalette.color(for: priority)
    }

    @ViewBuilder
    private func taskRecurrenceBadge(for task: FocusTask) -> some View {
        if task.isRepeating, let recurrenceProgressText = task.recurrenceProgressText {
            let badgeText = recurrenceProgressText == "∞" ? "∞" : recurrenceProgressText

            HStack(spacing: 4) {
                Image(systemName: "repeat")
                    .font(.system(size: 10, weight: .bold))

                Text(badgeText)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
            }
            .foregroundStyle(AppControlPalette.badgeText)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(AppControlPalette.badgeFill)
            )
        }
    }

    @ViewBuilder
    private func linkedTaskBadge(for task: FocusTask) -> some View {
        if task.isLinkedToSubtask {
            HStack(spacing: 4) {
                Image(systemName: "link")
                    .font(.system(size: 10, weight: .bold))

                Text("Linked")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
            }
            .foregroundStyle(AppSurfaceTheme.taskSelectorWarmText)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(AppSurfaceTheme.taskSelectorWarmBorder.opacity(0.14))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(AppSurfaceTheme.taskSelectorWarmBorder.opacity(0.28), lineWidth: 1)
            )
        }
    }

    private func taskRepeatSummaryText(for task: FocusTask) -> String? {
        guard task.repeatRule != .none else {
            return nil
        }

        var parts = [task.repeatRule.title]
        if task.repeatRule == .weekly, let repeatWeekday = task.repeatWeekday {
            parts.append(repeatWeekday.title)
        }

        return parts.joined(separator: " · ")
    }

    private var scopeSwitcher: some View {
        HStack {
            Spacer(minLength: 0)

            HStack(spacing: 14) {
                ForEach(TasksDashboardScope.allCases, id: \.self) { scope in
                    let isSelected = scope == selectedScope
                    let helpTitle = scope == .today ? "Today" : "Tomorrow"

                    Button {
                        guard selectedScope != scope else { return }
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.84, blendDuration: 0.12)) {
                            selectedScope = scope
                        }
                    } label: {
                        Image(systemName: scopeSwitcherSymbolName(for: scope))
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(
                                isSelected
                                    ? AppSurfaceTheme.taskSelectorWarmGlyph
                                    : AppSurfaceTheme.secondaryText
                            )
                            .frame(width: 20, height: 20)
                            .frame(width: 34, height: 30)
                    }
                    .buttonStyle(.plain)
                    .help(helpTitle)
                    .accessibilityLabel(helpTitle)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                AppGlassCapsuleSurface(
                    tint: AppSurfaceTheme.taskSelectorWarmBorder
                )
            )

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.top, 6)
        .padding(.bottom, 18)
    }

    private func scopeSwitcherSymbolName(for scope: TasksDashboardScope) -> String {
        switch scope {
        case .today:
            "sun.max"
        case .tomorrow:
            "calendar"
        }
    }

    static func scheduleText(
        startAt: Date,
        endAt: Date,
        calendar: Calendar = .current,
        referenceDate: Date = Date()
    ) -> String {
        let dateTimeFormatter = makeTaskDateTimeFormatter(timeZone: calendar.timeZone)
        let timeFormatter = makeTaskTimeFormatter(timeZone: calendar.timeZone)

        if calendar.isDate(startAt, inSameDayAs: endAt) {
            if calendar.isDate(startAt, inSameDayAs: referenceDate) {
                return "今日 \(timeFormatter.string(from: startAt)) - \(timeFormatter.string(from: endAt))"
            }

            return "\(dateTimeFormatter.string(from: startAt)) - \(timeFormatter.string(from: endAt))"
        }

        let startText = calendar.isDate(startAt, inSameDayAs: referenceDate)
            ? "今日 \(timeFormatter.string(from: startAt))"
            : dateTimeFormatter.string(from: startAt)
        let endText = calendar.isDate(endAt, inSameDayAs: referenceDate)
            ? "今日 \(timeFormatter.string(from: endAt))"
            : dateTimeFormatter.string(from: endAt)

        return "\(startText) - \(endText)"
    }

    private static func makeTaskDateTimeFormatter(timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = timeZone
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter
    }

    private static func makeTaskTimeFormatter(timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = timeZone
        formatter.dateFormat = "HH:mm"
        return formatter
    }
}

struct SharedTaskComposerSheet: View {
    @ObservedObject private var viewModel: TasksViewModel
    @FocusState private var isTitleFocused: Bool

    init(viewModel: TasksViewModel) {
        _viewModel = ObservedObject(wrappedValue: viewModel)
    }

    var body: some View {
        ZStack {
            AppCanvasBackground()

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(viewModel.isEditingTask ? "Edit" : "Create")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Text(viewModel.isEditingTask
                         ? "Update the task, repeat cadence, and priority."
                         : "Add a task, choose repeat cadence, set the focus length, then jump back into the list.")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                AppPromptedTextField("Task title", text: $viewModel.newTaskTitle)
                    .focused($isTitleFocused)

                AppPromptedTextField(
                    "Notes (optional)",
                    text: $viewModel.newTaskDetails,
                    axis: .vertical,
                    verticalPadding: 14
                )

                if viewModel.isEditingTask {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Subtasks")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)

                        VStack(spacing: 8) {
                            ForEach(viewModel.taskSubtasksDraft) { subtask in
                                HStack(spacing: 8) {
                                    AppPromptedTextField(
                                        "Subtask title",
                                        text: taskSubtaskDraftBinding(for: subtask)
                                    )

                                    Button("Remove") {
                                        viewModel.removeTaskSubtaskDraft(id: subtask.id)
                                    }
                                    .buttonStyle(AppGlassButtonStyle())
                                }
                            }
                        }

                        Button("Add subtask") {
                            viewModel.addTaskSubtaskDraft()
                        }
                        .buttonStyle(AppGlassButtonStyle())
                    }
                }

                if viewModel.linkedSubtaskID != nil {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Linked Subtask")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)

                        Text(viewModel.linkedSubtaskTitle ?? "Selected from Plan")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(AppInputSurface(cornerRadius: 16))

                        AppPromptedTextField(
                            "Contribution value",
                            text: $viewModel.contributionValueText
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Priority")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)

                    AppSegmentedControl(
                        options: TaskPriority.allCases,
                        selection: $viewModel.newTaskPriority,
                        tint: priorityTint(for: viewModel.newTaskPriority),
                        verticalPadding: 10
                    ) { priority in
                        priority.composerTitle
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Repeat")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)

                    AppDropdownField(
                        selection: viewModel.newTaskRepeatRule,
                        selectedTitle: viewModel.newTaskRepeatRule.title,
                        options: repeatOptions,
                        height: 44,
                        cornerRadius: 16,
                        onSelect: { viewModel.newTaskRepeatRule = $0 }
                    )
                }

                if viewModel.newTaskRepeatRule == .weekly {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Repeat day")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)

                        AppDropdownField(
                            selection: viewModel.newTaskRepeatWeekday,
                            selectedTitle: viewModel.newTaskRepeatWeekday.title,
                            options: repeatWeekdayOptions,
                            onSelect: { viewModel.newTaskRepeatWeekday = $0 }
                        )
                    }
                }

                if viewModel.newTaskRepeatRule != .none {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Repeat count")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)

                        AppPromptedTextField(
                            "Leave blank for unlimited",
                            text: $viewModel.newTaskRepeatCountText
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("计时方式")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)

                    AppSegmentedControl(
                        options: [false, true],
                        selection: $viewModel.newIsCountUp,
                        tint: AppControlPalette.segmentSelected
                    ) { isCountUp in
                        isCountUp ? "正计时" : "倒计时"
                    }
                }

                if !viewModel.newIsCountUp {
                    AppInlineStepper(
                        title: "Pomodoro",
                        valueText: "\(viewModel.newEstimatedMinutes) min",
                        decrementDisabled: viewModel.newEstimatedMinutes <= 5,
                        incrementDisabled: viewModel.newEstimatedMinutes >= 120,
                        onDecrement: {
                            viewModel.newEstimatedMinutes = max(5, viewModel.newEstimatedMinutes - 5)
                        },
                        onIncrement: {
                            viewModel.newEstimatedMinutes = min(120, viewModel.newEstimatedMinutes + 5)
                        }
                    )
                } else {
                    HStack(spacing: 14) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(AppControlPalette.segmentSelected)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("正计时模式")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)

                            Text("开始专注后从 00:00 向上累积计时，不设时间上限")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                        }

                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(AppInputSurface(cornerRadius: 16))
                }

                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(.callout)
                        .foregroundStyle(.red)
                }

                HStack(spacing: 14) {
                    Spacer(minLength: 0)

                    Button("Cancel") {
                        viewModel.dismissCreateSheet()
                    }
                    .buttonStyle(AppGlassButtonStyle())

                    Button(viewModel.isEditingTask ? "Save" : "Create") {
                        _ = viewModel.saveTask()
                    }
                    .buttonStyle(AppAccentButtonStyle())
                }
            }
            .padding(28)
            .frame(maxWidth: 460, alignment: .leading)
        }
        .onAppear {
            guard !viewModel.isEditingTask else { return }
            Task { @MainActor in
                await Task.yield()
                isTitleFocused = true
            }
        }
    }

    private func priorityTint(for priority: TaskPriority) -> Color {
        AppPriorityPalette.color(for: priority)
    }

    private var repeatOptions: [AppDropdownOption<TaskRepeatRule>] {
        TaskRepeatRule.allCases.map { rule in
            AppDropdownOption(value: rule, title: rule.title)
        }
    }

    private var repeatWeekdayOptions: [AppDropdownOption<TaskRepeatWeekday>] {
        TaskRepeatWeekday.allCases.map { weekday in
            AppDropdownOption(value: weekday, title: weekday.title)
        }
    }

    private func taskSubtaskDraftBinding(for subtask: TaskSubtask) -> Binding<String> {
        Binding(
            get: {
                viewModel.taskSubtasksDraft.first(where: { $0.id == subtask.id })?.title ?? ""
            },
            set: { viewModel.updateTaskSubtaskDraftTitle($0, id: subtask.id) }
        )
    }
}

private struct TaskRowFramePreferenceKey: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]

    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

// MARK: - Task Duration Ranking Card (今日任务耗时排行模块)
struct TaskDurationBarChartCard: View {
    @ObservedObject var tasksViewModel: TasksViewModel
    @ObservedObject var analyticsViewModel: AnalyticsViewModel
    @State private var selectedDurationScope: TaskDurationTimeScope = .daily

    enum TaskDurationTimeScope: String, CaseIterable, Identifiable {
        case daily = "每日"
        case weekly = "每周"
        case monthly = "每月"
        case yearly = "每年"

        var id: String { rawValue }
        var title: String { rawValue }
    }

    private struct TaskDurationItem: Identifiable, Equatable {
        let id: String
        let title: String
        let totalSeconds: Int
        let isCompleted: Bool
        let rank: Int

        var formattedDuration: String {
            let minutes = max(1, Int(round(Double(totalSeconds) / 60.0)))
            if totalSeconds >= 3600 {
                let hours = Double(totalSeconds) / 3600.0
                return String(format: "%.1f 小时", hours)
            } else {
                return "\(minutes) 分钟"
            }
        }
    }

    var body: some View {
        let items = taskDurationItems

        return VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Image(systemName: "chart.bar.xaxis")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(AppSurfaceTheme.coralClay)

                        Text("任务耗时排行")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                    }

                    Text("展示各任务实际专注投入与完成时间花费")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                Spacer()

                HStack(spacing: 8) {
                    durationScopeSelector

                    HStack(spacing: 2) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 8, weight: .bold))
                        Text("降序")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(AppSurfaceTheme.coralText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(AppSurfaceTheme.coralClay.opacity(0.14))
                    )
                }
            }

            if items.isEmpty {
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "hourglass.badge.plus")
                            .font(.system(size: 24))
                            .foregroundStyle(AppSurfaceTheme.coralClay.opacity(0.65))
                        Text(emptyStateMessage(for: selectedDurationScope))
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    }
                    .padding(.vertical, 20)
                    Spacer()
                }
            } else {
                let maxSeconds = max(1800, items.map(\.totalSeconds).max() ?? 1800)

                VStack(spacing: 12) {
                    // Axis
                    chartAxis(maxSeconds: maxSeconds)

                    // Rows
                    ForEach(items) { item in
                        horizontalBarRow(item: item, maxSeconds: maxSeconds)
                    }
                }
                .padding(.top, 4)
                .animation(.easeInOut(duration: 0.25), value: selectedDurationScope)
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(AppSurfaceTheme.sandBase.opacity(0.62))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(AppSurfaceTheme.sandBorder.opacity(0.65), lineWidth: 0.8)
                )
        )
    }

    private func dateMatchesScope(
        _ date: Date,
        scope: TaskDurationTimeScope,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        switch scope {
        case .daily:
            return calendar.isDate(date, inSameDayAs: now)
        case .weekly:
            guard let interval = calendar.dateInterval(of: .weekOfYear, for: now) else {
                return calendar.isDate(date, inSameDayAs: now)
            }
            return interval.contains(date)
        case .monthly:
            guard let interval = calendar.dateInterval(of: .month, for: now) else {
                return calendar.isDate(date, inSameDayAs: now)
            }
            return interval.contains(date)
        case .yearly:
            guard let interval = calendar.dateInterval(of: .year, for: now) else {
                return calendar.isDate(date, inSameDayAs: now)
            }
            return interval.contains(date)
        }
    }

    private var taskDurationItems: [TaskDurationItem] {
        var durationMap: [String: (seconds: Int, isCompleted: Bool)] = [:]
        let calendar = Calendar.current
        let now = Date()

        // 1. All completed focus sessions in selected time scope
        for record in analyticsViewModel.allCompletedRecords {
            let matches = dateMatchesScope(record.endedAt, scope: selectedDurationScope, now: now, calendar: calendar) ||
                          dateMatchesScope(record.startedAt, scope: selectedDurationScope, now: now, calendar: calendar)
            guard matches else { continue }
            let trimmed = record.intention.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            durationMap[trimmed, default: (seconds: 0, isCompleted: true)].seconds += record.durationSeconds
        }

        // 2. All tasks from tasksViewModel in selected time scope
        for task in tasksViewModel.tasks {
            let taskDate = task.completedAt ?? task.endAt ?? task.startAt ?? task.createdAt
            let matches = dateMatchesScope(taskDate, scope: selectedDurationScope, now: now, calendar: calendar)
            guard matches else { continue }
            let trimmed = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if var existing = durationMap[trimmed] {
                if task.isCompleted {
                    existing.isCompleted = true
                }
                durationMap[trimmed] = existing
            } else if task.isCompleted {
                durationMap[trimmed] = (seconds: max(1, task.estimatedMinutes) * 60, isCompleted: true)
            }
        }

        let nonZero = durationMap
            .filter { $0.value.seconds > 0 }
            .sorted { lhs, rhs in
                if lhs.value.seconds != rhs.value.seconds {
                    return lhs.value.seconds > rhs.value.seconds
                }
                return lhs.key < rhs.key
            }

        return nonZero.prefix(6).enumerated().map { index, entry in
            TaskDurationItem(
                id: entry.key,
                title: entry.key,
                totalSeconds: entry.value.seconds,
                isCompleted: entry.value.isCompleted,
                rank: index + 1
            )
        }
    }

    private func emptyStateMessage(for scope: TaskDurationTimeScope) -> String {
        switch scope {
        case .daily:
            return "暂无今日任务耗时数据，开启一次专注或在下方完成任务即可实时生成排行！"
        case .weekly:
            return "暂无本周任务耗时数据，开启专注即可实时生成排行！"
        case .monthly:
            return "暂无本月任务耗时数据，开启专注即可实时生成排行！"
        case .yearly:
            return "暂无本年任务耗时数据，开启专注即可实时生成排行！"
        }
    }

    private var durationScopeSelector: some View {
        HStack(spacing: 2) {
            ForEach(TaskDurationTimeScope.allCases) { scope in
                let isSelected = selectedDurationScope == scope
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                        selectedDurationScope = scope
                    }
                } label: {
                    Text(scope.title)
                        .font(.system(size: 11, weight: isSelected ? .bold : .medium, design: .rounded))
                        .foregroundStyle(
                            isSelected
                                ? AppSurfaceTheme.onCoralText
                                : AppSurfaceTheme.secondaryText
                        )
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(
                                    isSelected
                                        ? AnyShapeStyle(AppSurfaceTheme.coralGradient)
                                        : AnyShapeStyle(Color.clear)
                                )
                                .shadow(
                                    color: isSelected
                                        ? AppSurfaceTheme.coralGlow
                                        : Color.clear,
                                    radius: 3,
                                    y: 1
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            Capsule(style: .continuous)
                .fill(AppSurfaceTheme.sandSunken.opacity(0.75))
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(AppSurfaceTheme.sandBorder.opacity(0.65), lineWidth: 0.5)
                )
        )
    }

    private func chartAxis(maxSeconds: Int) -> some View {
        HStack(spacing: 12) {
            Spacer()
                .frame(width: 120)

            GeometryReader { proxy in
                let availableWidth = max(60, proxy.size.width - 80)
                let steps = 4

                VStack(spacing: 2) {
                    HStack(spacing: 0) {
                        ForEach(0...steps, id: \.self) { i in
                            let fraction = Double(i) / Double(steps)
                            let currentSec = Int(Double(maxSeconds) * fraction)
                            let label: String = {
                                if currentSec == 0 { return "0" }
                                if currentSec >= 3600 {
                                    return String(format: "%.1fh", Double(currentSec) / 3600.0)
                                } else {
                                    return "\(currentSec / 60)m"
                                }
                            }()

                            Text(label)
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(AppSurfaceTheme.tertiaryText)
                                .frame(width: 36)
                                .offset(x: i == 0 ? -10 : (i == steps ? 10 : 0))

                            if i < steps {
                                Spacer()
                            }
                        }
                    }
                    .frame(width: availableWidth)

                    // Axis line with tick marks
                    ZStack(alignment: .topLeading) {
                        Rectangle()
                            .fill(Color.black.opacity(0.12))
                            .frame(width: availableWidth, height: 1)

                        HStack(spacing: 0) {
                            ForEach(0...steps, id: \.self) { i in
                                Rectangle()
                                    .fill(Color.black.opacity(0.25))
                                    .frame(width: 1, height: 4)

                                if i < steps {
                                    Spacer()
                                }
                            }
                        }
                        .frame(width: availableWidth)
                    }
                }
            }
            .frame(height: 22)
        }
    }

    private func horizontalBarRow(item: TaskDurationItem, maxSeconds: Int) -> some View {
        HStack(spacing: 12) {
            Text(item.title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)
                .lineLimit(1)
                .frame(width: 120, alignment: .trailing)

            GeometryReader { proxy in
                let availableWidth = proxy.size.width
                let barAreaWidth = max(80, availableWidth - 80)
                let ratio = CGFloat(item.totalSeconds) / CGFloat(maxSeconds)
                let barWidth = max(55, min(barAreaWidth, barAreaWidth * ratio))

                HStack(spacing: 8) {
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(AppSurfaceTheme.sandSunken.opacity(0.75))
                            .frame(width: barAreaWidth, height: 22)

                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(AppSurfaceTheme.coralGradient)
                            .frame(width: barWidth, height: 22)
                            .shadow(color: AppSurfaceTheme.coralGlow, radius: 3, y: 1.5)

                        if item.rank <= 3 {
                            rankBadge(for: item.rank)
                                .padding(.leading, 3)
                        } else {
                            Text("\(item.rank)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.invertedText)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule().fill(AppRankPalette.badge.opacity(0.7))
                                )
                                .padding(.leading, 3)
                        }
                    }

                    Text(item.formattedDuration)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.coralText)
                        .frame(width: 70, alignment: .leading)
                }
            }
            .frame(height: 22)
        }
    }

    private func rankBadge(for rank: Int) -> some View {
        HStack(spacing: 2) {
            Rectangle()
                .fill(rankAccentColor(for: rank))
                .frame(width: 2.5, height: 12)

            Text("NO.\(rank)")
                .font(.system(size: 10, weight: .black, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.invertedText)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2.5)
        .background(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(AppRankPalette.badge.opacity(0.88))
        )
    }

    private func rankAccentColor(for rank: Int) -> Color {
        switch rank {
        case 1: return AppRankPalette.first
        case 2: return AppRankPalette.second
        case 3: return AppRankPalette.third
        default: return AppSurfaceTheme.secondaryText
        }
    }
}

/// Captures UI visibility flags needed to gate Today-page Spacebar creation.
struct TodaySpaceShortcutContext: Equatable {
    let isTodayScope: Bool
    let isComposerPresented: Bool
    let isPopoverPresented: Bool
    let isExternalOverlayPresented: Bool
}

/// Evaluates whether a Spacebar key-down event should open the Today task composer.
enum TodaySpaceShortcutGate {
    static let spaceKeyCode: UInt16 = 49

    static func shouldTriggerCreate(
        keyCode: UInt16,
        isRepeat: Bool,
        hasDisallowedModifiers: Bool,
        isAppActive: Bool,
        context: TodaySpaceShortcutContext,
        isWindowEligible: Bool,
        isEditingText: Bool
    ) -> Bool {
        guard keyCode == spaceKeyCode,
              !isRepeat,
              !hasDisallowedModifiers,
              isAppActive,
              context.isTodayScope,
              !context.isComposerPresented,
              !context.isPopoverPresented,
              !context.isExternalOverlayPresented,
              isWindowEligible,
              !isEditingText else {
            return false
        }
        return true
    }
}

#if os(macOS)
extension TodaySpaceShortcutGate {
    @MainActor
    static func isTextInputResponder(_ responder: NSResponder?) -> Bool {
        guard let responder else { return false }
        return responder is NSText || responder is NSTextField
    }

    @MainActor
    static func isEligibleHostWindow(
        _ hostWindow: NSWindow?,
        keyWindow: NSWindow?,
        modalWindow: NSWindow?,
        hasVisiblePopoverChildWindow: Bool
    ) -> Bool {
        guard modalWindow == nil,
              !hasVisiblePopoverChildWindow,
              let hostWindow,
              let keyWindow,
              keyWindow === hostWindow,
              !(hostWindow is NSPanel),
              hostWindow.canBecomeMain,
              hostWindow.isKeyWindow,
              hostWindow.sheetParent == nil,
              hostWindow.sheets.isEmpty else {
            return false
        }
        return true
    }
}

private struct TodaySpaceShortcutAnchorView: NSViewRepresentable {
    let context: TodaySpaceShortcutContext
    let onTriggerCreate: () -> Void

    func makeNSView(context: Context) -> TodaySpaceShortcutNSView {
        let view = TodaySpaceShortcutNSView()
        view.shortcutContext = self.context
        view.onTriggerCreate = onTriggerCreate
        return view
    }

    func updateNSView(_ nsView: TodaySpaceShortcutNSView, context: Context) {
        nsView.shortcutContext = self.context
        nsView.onTriggerCreate = onTriggerCreate
        if nsView.window != nil {
            nsView.startMonitoring()
        }
    }

    static func dismantleNSView(_ nsView: TodaySpaceShortcutNSView, coordinator: ()) {
        nsView.stopMonitoring()
    }
}

private final class TodaySpaceShortcutNSView: NSView {
    var shortcutContext = TodaySpaceShortcutContext(
        isTodayScope: false,
        isComposerPresented: false,
        isPopoverPresented: false,
        isExternalOverlayPresented: false
    )
    var onTriggerCreate: (() -> Void)?

    private nonisolated(unsafe) var keyDownMonitor: Any?

    deinit {
        if let keyDownMonitor {
            NSEvent.removeMonitor(keyDownMonitor)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            startMonitoring()
        } else {
            stopMonitoring()
        }
    }

    func startMonitoring() {
        guard keyDownMonitor == nil else {
            return
        }
        keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            var consumed = false
            MainActor.assumeIsolated {
                consumed = self?.handleKeyDown(event) ?? false
            }
            return consumed ? nil : event
        }
    }

    func stopMonitoring() {
        if let keyDownMonitor {
            NSEvent.removeMonitor(keyDownMonitor)
        }
        keyDownMonitor = nil
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else {
            return false
        }
        let hasDisallowedModifiers = !event.modifierFlags
            .intersection([.command, .control, .option, .shift])
            .isEmpty
        let hasVisiblePopoverChildWindow = window?.childWindows?.contains(where: { child in
            child.isVisible && String(describing: type(of: child)).contains("Popover")
        }) ?? false
        let isWindowEligible = TodaySpaceShortcutGate.isEligibleHostWindow(
            window,
            keyWindow: NSApp.keyWindow,
            modalWindow: NSApp.modalWindow,
            hasVisiblePopoverChildWindow: hasVisiblePopoverChildWindow
        )
        let isEditingText = TodaySpaceShortcutGate.isTextInputResponder(window?.firstResponder)

        guard TodaySpaceShortcutGate.shouldTriggerCreate(
            keyCode: event.keyCode,
            isRepeat: event.isARepeat,
            hasDisallowedModifiers: hasDisallowedModifiers,
            isAppActive: NSApp.isActive,
            context: shortcutContext,
            isWindowEligible: isWindowEligible,
            isEditingText: isEditingText
        ) else {
            return false
        }

        onTriggerCreate?()
        return true
    }
}
#endif
