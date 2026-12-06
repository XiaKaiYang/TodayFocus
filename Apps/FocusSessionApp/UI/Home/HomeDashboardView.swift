import SwiftUI
import FocusSessionCore

enum HomeDonutMode: String, CaseIterable, Identifiable {
    case planCompletion
    case taskPriority

    var id: String { rawValue }

    var title: String {
        switch self {
        case .planCompletion:
            return "规划完成度"
        case .taskPriority:
            return "任务优先级分布"
        }
    }
}

struct HomeDashboardView: View {
    @ObservedObject var accountViewModel: AccountViewModel
    @ObservedObject var tasksViewModel: TasksViewModel
    @ObservedObject var analyticsViewModel: AnalyticsViewModel
    @ObservedObject var planViewModel: PlanViewModel
    @ObservedObject private var briefingService = AIWorkspaceBriefingService.shared
    var currentSessionViewModel: CurrentSessionViewModel? = nil
    let onNavigateToSection: (AppSection) -> Void

    @State private var isShowingAvatarPicker = false
    @State private var isShowingStartFocusTaskPicker = false
    @State private var isShowingAnxietyExplanation = false
    @State private var isEditingBio = false
    @State private var bioDraft = ""
    @State private var donutMode: HomeDonutMode = .planCompletion
    @State private var isShowingGoalPickerPopover = false
    @State private var selectedGoalID: UUID? = {
        if let str = UserDefaults.standard.string(forKey: "home_selected_plan_goal_id"),
           let id = UUID(uuidString: str) {
            return id
        }
        return nil
    }()

    private func updateSelectedGoal(to id: UUID?) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
            selectedGoalID = id
        }
        UserDefaults.standard.set(id?.uuidString ?? "", forKey: "home_selected_plan_goal_id")
    }

    private var currentSelectedGoal: PlanGoal? {
        guard let id = selectedGoalID else { return nil }
        return planViewModel.goals.first(where: { $0.id == id })
    }

    private var profile: UserPublicProfileRecord? {
        if case let .ready(_, userProfile) = accountViewModel.state {
            return userProfile
        }
        return nil
    }

    private var displayName: String {
        guard let name = profile?.displayName, !name.isEmpty else {
            return "BaiYang"
        }
        return name
    }

    private var bioText: String {
        guard let bio = profile?.bio, !bio.isEmpty else {
            return "点击编辑你的个人签名与备考宣言…"
        }
        return bio
    }

    private var greetingTimeText: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12:
            return "早上好"
        case 12..<18:
            return "下午好"
        default:
            return "晚上好"
        }
    }

    var currentAnxietyBreakdown: AnxietyEvaluationBreakdown {
        HomeDashboardView.evaluateAnxietyBreakdown(
            records: analyticsViewModel.allCompletedRecords,
            tasks: tasksViewModel.tasks,
            todayFocusMinutes: analyticsViewModel.todayFocusMinutes
        )
    }

    var currentAnxietyLevel: AnxietyLevel {
        currentAnxietyBreakdown.level
    }

    static func evaluateAnxietyBreakdown(
        records: [FocusSessionRecord],
        tasks: [FocusTask],
        todayFocusMinutes: Int,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> AnxietyEvaluationBreakdown {
        let baseScore: Double = 25.0
        var score: Double = baseScore

        // 1. Distraction session ratio factor
        let completed = records.filter(\.wasCompleted)
        let ratedSessions = completed.compactMap(\.mood)
        var distractionScore: Double = 0.0
        var distractedCount: Int = 0
        var ratio: Double = 0.0

        if ratedSessions.count >= 2 {
            distractedCount = ratedSessions.filter { $0 == .distracted }.count
            ratio = Double(distractedCount) / Double(ratedSessions.count)
            if ratio >= 0.50 {
                distractionScore = 30.0
            } else if ratio >= 0.30 {
                distractionScore = 20.0
            } else if ratio >= 0.15 {
                distractionScore = 10.0
            } else if ratio < 0.10 {
                distractionScore = -10.0
            }
        }
        score += distractionScore

        // 2. Overdue task factor
        let incompleteTasks = tasks.filter { !$0.isCompleted }
        let overdueCount = incompleteTasks.filter { task in
            guard let endAt = task.endAt else { return false }
            return endAt < referenceDate
        }.count

        let overdueScore: Double
        if overdueCount >= 3 {
            overdueScore = 25.0
        } else if overdueCount == 2 {
            overdueScore = 18.0
        } else if overdueCount == 1 {
            overdueScore = 10.0
        } else {
            overdueScore = -5.0
        }
        score += overdueScore

        // 3. High priority pending tasks
        let highPriorityIncomplete = incompleteTasks.filter { $0.priority == .high }.count
        let highPriorityScore: Double
        if highPriorityIncomplete >= 3 {
            highPriorityScore = 18.0
        } else if highPriorityIncomplete >= 1 {
            highPriorityScore = 10.0
        } else {
            highPriorityScore = 0.0
        }
        score += highPriorityScore

        // 4. Incomplete tasks workload
        let backlogScore: Double
        if incompleteTasks.count >= 10 {
            backlogScore = 16.0
        } else if incompleteTasks.count >= 5 {
            backlogScore = 8.0
        } else if incompleteTasks.isEmpty {
            backlogScore = -15.0
        } else {
            backlogScore = 0.0
        }
        score += backlogScore

        // 5. Today's progress relief (completed tasks and focus minutes)
        let todayCompletedCount = tasks.filter { task in
            guard task.isCompleted, let completedAt = task.completedAt else { return false }
            return calendar.isDate(completedAt, inSameDayAs: referenceDate)
        }.count

        let todayCompletedScore: Double
        if todayCompletedCount >= 4 {
            todayCompletedScore = -20.0
        } else if todayCompletedCount >= 2 {
            todayCompletedScore = -12.0
        } else if todayCompletedCount >= 1 {
            todayCompletedScore = -6.0
        } else {
            todayCompletedScore = 0.0
        }
        score += todayCompletedScore

        let todayFocusScore: Double
        if todayFocusMinutes >= 90 {
            todayFocusScore = -18.0
        } else if todayFocusMinutes >= 45 {
            todayFocusScore = -12.0
        } else if todayFocusMinutes >= 20 {
            todayFocusScore = -6.0
        } else {
            todayFocusScore = 0.0
        }
        score += todayFocusScore

        let rawScore = score
        let clampedScore = min(max(score, 0.0), 100.0)
        let level: AnxietyLevel
        switch clampedScore {
        case ..<20.0:
            level = .low
        case 20.0..<40.0:
            level = .mediumLow
        case 40.0..<60.0:
            level = .medium
        case 60.0..<80.0:
            level = .mediumHigh
        default:
            level = .high
        }

        return AnxietyEvaluationBreakdown(
            baseScore: baseScore,
            ratedSessionsCount: ratedSessions.count,
            distractedSessionsCount: distractedCount,
            distractionRatio: ratio,
            distractionScore: distractionScore,
            overdueTasksCount: overdueCount,
            overdueScore: overdueScore,
            highPriorityIncompleteCount: highPriorityIncomplete,
            highPriorityScore: highPriorityScore,
            incompleteTasksCount: incompleteTasks.count,
            backlogScore: backlogScore,
            todayCompletedCount: todayCompletedCount,
            todayCompletedScore: todayCompletedScore,
            todayFocusMinutes: todayFocusMinutes,
            todayFocusScore: todayFocusScore,
            rawScore: rawScore,
            clampedScore: clampedScore,
            level: level
        )
    }

    static func evaluateAnxietyLevel(
        records: [FocusSessionRecord],
        tasks: [FocusTask],
        todayFocusMinutes: Int,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> AnxietyLevel {
        evaluateAnxietyBreakdown(
            records: records,
            tasks: tasks,
            todayFocusMinutes: todayFocusMinutes,
            referenceDate: referenceDate,
            calendar: calendar
        ).level
    }

    var body: some View {
        ZStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 24) {
                    // Top Hero Section (Reference image 2-column layout)
                    topHeroSection

                    // 每日 06:00 晨间全景全要素简报流 (全量深度扫描 Mac 本地文件与已连接应用生态)
                    AIBriefingFeedView(tasksViewModel: tasksViewModel)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
            }
            .defaultScrollAnchor(.top)
            .background(AppCanvasBackground())

            if isShowingAnxietyExplanation {
                anxietyExplanationModal
            }

            if briefingService.isShowingConsultantModal {
                consultantModalOverlay
            }
        }
        .onAppear {
            tasksViewModel.load()
            analyticsViewModel.load()
        }
        .sheet(isPresented: $isShowingAvatarPicker) {
            AvatarPickerSheet(
                isPresented: $isShowingAvatarPicker,
                currentAvatar: profile?.avatar ?? "avatar:cat",
                onSelect: { newAvatar in
                    Task {
                        try? await accountViewModel.updateAvatar(newAvatar)
                    }
                }
            )
        }
    }

    // MARK: - 焦虑度评估弹窗（居中浮层）
    private var anxietyExplanationModal: some View {
        ZStack {
            Color.black.opacity(0.36)
                .background(.ultraThinMaterial.opacity(0.45))
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        isShowingAnxietyExplanation = false
                    }
                }
                .transition(.opacity)

            AnxietyExplanationCard(
                breakdown: currentAnxietyBreakdown,
                onDismiss: {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        isShowingAnxietyExplanation = false
                    }
                }
            )
            .transition(.asymmetric(
                insertion: .scale(scale: 0.92).combined(with: .opacity),
                removal: .scale(scale: 0.96).combined(with: .opacity)
            ))
        }
        .zIndex(999)
    }

    // MARK: - 智能参谋对话复盘居中优雅浮层
    private var consultantModalOverlay: some View {
        GeometryReader { proxy in
            let modalWidth = min(740, max(500, proxy.size.width - 48))
            let modalHeight = min(600, max(420, proxy.size.height - 48))

            ZStack {
                Color.black.opacity(0.42)
                    .background(.ultraThinMaterial.opacity(0.55))
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                            briefingService.isShowingConsultantModal = false
                        }
                    }

                AIWorkspaceConsultantSheet(
                    tasksViewModel: tasksViewModel,
                    onDismiss: {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                            briefingService.isShowingConsultantModal = false
                        }
                    }
                )
                .frame(width: modalWidth, height: modalHeight)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Color.black.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.24), radius: 36, y: 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .transition(.asymmetric(
            insertion: .scale(scale: 0.95).combined(with: .opacity),
            removal: .scale(scale: 0.97).combined(with: .opacity)
        ))
        .zIndex(1000)
    }

    // MARK: - 1. Top Hero Section (左侧大卡片 + 右侧两张堆叠卡片)
    private var topHeroSection: some View {
        HStack(alignment: .top, spacing: 16) {
            // Left Hero Card (个人简介 + AI 每日工作区简报)
            profileHeroCard
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Right Stack (右上方柱状图 + 右下方可切换饼图)
            VStack(spacing: 14) {
                focusTimeBarCard
                switchableDonutCard
            }
            .frame(width: 390)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - 2. Left Profile Hero Card (个人简介大卡片)
    private var profileHeroCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Upper: Greeting, Bio, CTA Buttons (Left) aligned with Avatar & Anxiety Badge (Right)
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 0) {
                            Text("\(greetingTimeText)，")
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)

                            Button {
                                onNavigateToSection(.account)
                            } label: {
                                Text(displayName)
                                    .font(.system(size: 24, weight: .bold, design: .rounded))
                                    .tencentVipGoldStyle()
                            }
                            .buttonStyle(.plain)
                            .focusable(false)
                            .focusEffectDisabled()
                            .help("点击进入个人界面")

                            Text("！")
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                        }
                        .lineLimit(1)

                        if isEditingBio {
                            HStack(spacing: 8) {
                                TextField("写一句激励自己的签名...", text: $bioDraft)
                                    .textFieldStyle(.plain)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(Color.white.opacity(0.85))
                                    )
                                    .frame(maxWidth: 240)

                                Button("保存") {
                                    Task {
                                        try? await accountViewModel.updateBio(bioDraft)
                                        isEditingBio = false
                                    }
                                }
                                .buttonStyle(AppGlassButtonStyle())

                                Button("取消") {
                                    isEditingBio = false
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 12))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                            }
                        } else {
                            HStack(spacing: 6) {
                                Text(bioText)
                                    .font(.system(size: 13, weight: .medium, design: .rounded))
                                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                                    .lineLimit(2)

                                Button {
                                    bioDraft = profile?.bio ?? ""
                                    isEditingBio = true
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                                }
                                .buttonStyle(.plain)
                                .focusable(false)
                                .focusEffectDisabled()
                                .help("编辑个性签名")
                            }
                        }
                    }

                    // Action buttons (Neumorphic Primary Coral & Secondary Raised Sand)
                    HStack(spacing: 12) {
                        Button {
                            isShowingStartFocusTaskPicker = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 11, weight: .bold))
                                Text("开始专注")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .padding(.horizontal, 22)
                            .padding(.vertical, 10.5)
                            .frame(minWidth: 128)
                            .background(AppSurfaceTheme.coralGradient)
                            .foregroundStyle(AppSurfaceTheme.onCoralText)
                            .clipShape(Capsule())
                            .shadow(color: AppSurfaceTheme.coralGlow, radius: 8, y: 4)
                        }
                        .buttonStyle(.plain)
                        .focusable(false)
                        .focusEffectDisabled()
                        .popover(isPresented: $isShowingStartFocusTaskPicker, arrowEdge: .bottom) {
                            startFocusTaskPickerPopover
                        }

                        Button {
                            tasksViewModel.presentCreateSheet()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .bold))
                                Text("新建任务")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .frame(minWidth: 114)
                            .background(
                                Capsule()
                                    .fill(AppSurfaceTheme.sandRaised)
                                    .overlay(
                                        Capsule().stroke(Color.white.opacity(0.8), lineWidth: 1)
                                    )
                                    .shadow(color: AppSurfaceTheme.lightShadow, radius: 3, x: -1.5, y: -1.5)
                                    .shadow(color: AppSurfaceTheme.darkShadow, radius: 4, x: 2, y: 2)
                            )
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                        }
                        .buttonStyle(.plain)
                        .focusable(false)
                        .focusEffectDisabled()
                    }
                }

                Spacer(minLength: 12)

                // Avatar with Upper Semicircle Anxiety Rainbow Gauge (Click to Account) + Anxiety Level Badge (Click to Explanation Modal)
                VStack(spacing: 6) {
                    Button {
                        onNavigateToSection(.account)
                    } label: {
                        ConcentricDialAvatarView(
                            avatarKey: profile?.avatar ?? "avatar:cat",
                            anxietyLevel: currentAnxietyLevel,
                            size: 88
                        )
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                    .focusEffectDisabled()
                    .help("点击进入个人中心")

                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                            isShowingAnxietyExplanation = true
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(currentAnxietyLevel.color)
                                .frame(width: 6, height: 6)

                            Text("焦虑度 · \(currentAnxietyLevel.title)")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(AppSurfaceTheme.sandSunken.opacity(0.65))
                                .overlay(
                                    Capsule()
                                        .stroke(AppSurfaceTheme.sandBorder.opacity(0.7), lineWidth: 0.8)
                                )
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                    .focusEffectDisabled()
                    .help("点击查看焦虑度数据来源与算法说明")
                }
            }
            .padding(.horizontal, 4)

            Rectangle()
                .fill(AppSurfaceTheme.sandBorder.opacity(0.45))
                .frame(height: 1)
                .padding(.horizontal, 4)

            // AI Workspace Briefing Card (纯文字段落与外层卡片底色自然融合)
            AIBriefingCardView(tasksViewModel: tasksViewModel)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 20)
        .background(clayCardBackground)
    }

    // MARK: - 2B. Start Focus Task Picker Popover (点击开始专注弹出的任务框，点击任务直接开启专注)
    private var startFocusTaskPickerPopover: some View {
        let pendingTasks = tasksViewModel.tasks.filter { !$0.isCompleted }

        return VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "target")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AppSurfaceTheme.coralText)

                Text("选择专注任务")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Spacer()

                Button {
                    isShowingStartFocusTaskPicker = false
                    tasksViewModel.presentCreateSheet()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                        Text("新建")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(AppSurfaceTheme.sandRaised)
                            .overlay(
                                Capsule()
                                    .stroke(AppSurfaceTheme.sandBorder.opacity(0.8), lineWidth: 0.8)
                            )
                    )
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .focusEffectDisabled()
            }
            .padding(.bottom, 2)

            Rectangle()
                .fill(AppSurfaceTheme.sandBorder.opacity(0.5))
                .frame(height: 1)

            // Task List
            if pendingTasks.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "checklist")
                        .font(.system(size: 24))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                    Text("当前暂无待办任务")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                    Text("可直接开启自由专注，或点击右上角新建任务")
                        .font(.system(size: 11, weight: .regular, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 8) {
                        ForEach(pendingTasks) { task in
                            focusTaskPickerRow(for: task)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 280)
            }

            Rectangle()
                .fill(AppSurfaceTheme.sandBorder.opacity(0.5))
                .frame(height: 1)

            // Bottom action: 自由专注 (Direct Start Free Focus)
            Button {
                handleStartFreeFocus()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AppHomePalette.boltOrange)
                    Text("自由专注（无需关联任务）")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Spacer()
                    Text("25 分钟")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                    Image(systemName: "play.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppSurfaceTheme.coralText)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(AppSurfaceTheme.sandSunken.opacity(0.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(AppSurfaceTheme.sandBorder.opacity(0.6), lineWidth: 0.8)
                        )
                )
            }
            .buttonStyle(.plain)
            .focusable(false)
            .focusEffectDisabled()
        }
        .padding(16)
        .frame(width: 320)
        .background(AppSurfaceTheme.sandRaised)
    }

    private func focusTaskPickerRow(for task: FocusTask) -> some View {
        Button {
            handleStartFocus(for: task)
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(taskPriorityTint(for: task.priority))
                    .frame(width: 8, height: 8)

                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(task.priority.sectionTitle)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(taskPriorityTint(for: task.priority))

                        Text("•")
                            .font(.system(size: 8))
                            .foregroundStyle(AppSurfaceTheme.tertiaryText)

                        Text("\(task.estimatedMinutes) 分钟")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    }
                }

                Spacer()

                Image(systemName: "play.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(AppSurfaceTheme.coralClay)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(AppSurfaceTheme.sandSunken.opacity(0.45))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(AppSurfaceTheme.sandBorder.opacity(0.5), lineWidth: 0.8)
                    )
            )
        }
        .buttonStyle(.plain)
        .focusable(false)
        .focusEffectDisabled()
    }

    private func handleStartFocus(for task: FocusTask, subtask: TaskSubtask? = nil) {
        isShowingStartFocusTaskPicker = false
        if let currentSessionViewModel {
            currentSessionViewModel.selectTask(task, subtask: subtask)
            currentSessionViewModel.startSession()
        } else {
            _ = tasksViewModel.startFocus(for: task, subtask: subtask)
        }
        onNavigateToSection(.currentSession)
    }

    private func handleStartFreeFocus() {
        isShowingStartFocusTaskPicker = false
        if let currentSessionViewModel {
            currentSessionViewModel.createAndSelectQuickTodayTask(title: "自由专注", estimatedMinutes: 25)
            currentSessionViewModel.startSession()
        }
        onNavigateToSection(.currentSession)
    }

    private func taskPriorityTint(for priority: TaskPriority) -> Color {
        AppPriorityPalette.color(for: priority)
    }

    // MARK: - 3. Three Focus States Card (三个专注状态，仅保留符号)
    private var threeFocusStatesCard: some View {
        let focusMinutes = analyticsViewModel.todayFocusMinutes
        let completedCount = analyticsViewModel.todayCompletedSessionsCount
        let streakDays = analyticsViewModel.focusStreakDays

        let focusTimeFormatted: (String, String) = {
            if focusMinutes >= 60 {
                let hours = Double(focusMinutes) / 60.0
                return (String(format: "%.1f", hours), "小时")
            } else {
                return ("\(focusMinutes)", "分钟")
            }
        }()

        return HStack(spacing: 0) {
            // 1. 今日专注时长
            focusStateColumn(
                title: "今日专注",
                value: focusTimeFormatted.0,
                unit: focusTimeFormatted.1,
                symbol: focusMinutes > 0 ? "▲" : "—",
                symbolColor: focusMinutes > 0 ? AppSurfaceTheme.mintText : AppSurfaceTheme.tertiaryText
            )

            Rectangle()
                .fill(Color.black.opacity(0.06))
                .frame(width: 0.5, height: 32)

            // 2. 专注完成次数
            focusStateColumn(
                title: "完成组数",
                value: "\(completedCount)",
                unit: "次",
                symbol: completedCount > 0 ? "▲" : "—",
                symbolColor: completedCount > 0 ? AppSurfaceTheme.mintText : AppSurfaceTheme.tertiaryText
            )

            Rectangle()
                .fill(Color.black.opacity(0.06))
                .frame(width: 0.5, height: 32)

            // 3. 连续专注天数
            focusStateColumn(
                title: "连续打卡",
                value: "\(max(1, streakDays))",
                unit: "天",
                symbol: "🔥",
                symbolColor: AppSurfaceTheme.coralText
            )
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AppSurfaceTheme.sandSunken)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(AppSurfaceTheme.sandBorder.opacity(0.55), lineWidth: 0.8)
                )
        )
    }

    private func focusStateColumn(
        title: String,
        value: String,
        unit: String,
        symbol: String,
        symbolColor: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.secondaryText)

            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Text(unit)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                Spacer(minLength: 4)

                Text(symbol)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(symbolColor)
                    .frame(width: 20, height: 20)
                    .background(symbolColor.opacity(0.12))
                    .clipShape(Circle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
    }

    // MARK: - 3B. Session Mood Summary Row (专注、一般、分心 状态卡片，词汇在表情右边，紧凑对齐)
    private var sessionMoodSummaryRow: some View {
        let moodRows = analyticsViewModel.overallMoodRows

        return HStack(spacing: 8) {
            ForEach(moodRows) { row in
                let style = moodStyle(for: row.title)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(row.emoji)
                            .font(.system(size: 15))
                            .frame(width: 26, height: 26)
                            .background(
                                Circle()
                                    .fill(style.bgTint)
                            )

                        Text(row.title)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(row.sessionCount)")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)

                        Text(row.share.formatted(.percent.precision(.fractionLength(0))))
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(style.accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule()
                                    .fill(style.bgTint)
                            )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(AppSurfaceTheme.sandRaised)
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(style.accent.opacity(0.20), lineWidth: 0.8)
                        )
                        .shadow(color: AppSurfaceTheme.lightShadow, radius: 3, x: -1.5, y: -1.5)
                        .shadow(color: AppSurfaceTheme.darkShadow, radius: 4, x: 2, y: 2.5)
                )
            }
        }
    }

    private func moodStyle(for title: String) -> (accent: Color, bgTint: Color) {
        if title.contains("专注") {
            return (
                accent: AppSurfaceTheme.mintText,
                bgTint: AppSurfaceTheme.mintCeladon.opacity(0.18)
            )
        } else if title.contains("一般") {
            return (
                accent: AppHomePalette.neutralTag,
                bgTint: AppSurfaceTheme.warmOat.opacity(0.24)
            )
        } else {
            // 分心
            return (
                accent: AppSurfaceTheme.coralText,
                bgTint: AppSurfaceTheme.coralClay.opacity(0.18)
            )
        }
    }

    // MARK: - 4. Right Top: Focus Time Wave Chart (右上方曲线图使用专注时间，对应参考图 S3ncing 卡片)
    private var focusTimeBarCard: some View {
        let weeklyData = analyticsViewModel.weeklyFocusMinutes()
        let maxMinutes = max(60, weeklyData.map(\.focusMinutes).max() ?? 60)
        let totalWeekMinutes = weeklyData.reduce(0) { $0 + $1.focusMinutes }
        let totalWeekHoursText: String = {
            if totalWeekMinutes >= 60 {
                return String(format: "%.1f 小时", Double(totalWeekMinutes) / 60.0)
            } else {
                return "\(totalWeekMinutes) 分钟"
            }
        }()

        return VStack(alignment: .leading, spacing: 8) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("专注时间")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Text("本周累计 \(totalWeekHoursText)")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                Spacer()

                HStack(spacing: 4) {
                    Text("本周")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.coralText)
                    Image(systemName: "calendar")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppSurfaceTheme.coralText)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(
                    Capsule()
                        .fill(AppSurfaceTheme.coralClay.opacity(0.14))
                )
            }

            // Spline Wave Area Chart (Claymorphic smooth curve matching reference image)
            ClayWaveAreaChartView(weeklyData: weeklyData, maxMinutes: maxMinutes)
                .frame(height: 82)
        }
        .padding(14)
        .background(clayCardBackground)
    }

    // MARK: - 5. Right Bottom: Switchable Donut Card (右下方饼图: 规划完成度 / 任务优先级分布 上下切换)
    private var donutCardTitle: String {
        if donutMode == .taskPriority {
            return "任务优先级分布"
        }
        if let goal = currentSelectedGoal {
            return "规划 · \(goal.title)"
        }
        return "规划完成度"
    }

    private var donutCardSubtitle: String {
        if donutMode == .taskPriority {
            return "待办与重要事项结构"
        }
        if let goal = currentSelectedGoal {
            if !goal.subtasks.isEmpty {
                return "\(goal.subtasks.count) 个子任务达成概览"
            } else {
                return "目标进度与达成概览"
            }
        }
        return "长期规划与子任务达成概览"
    }

    private var switchableDonutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header with Up/Down Switcher Pill
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(donutCardTitle)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                            .lineLimit(1)

                        if currentSelectedGoal != nil && donutMode == .planCompletion {
                            Button {
                                updateSelectedGoal(to: nil)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(AppSurfaceTheme.secondaryText.opacity(0.7))
                            }
                            .buttonStyle(.plain)
                            .help("返回全部规划总览")
                        }
                    }

                    Text(donutCardSubtitle)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .lineLimit(1)
                }

                Spacer()

                // Up / Down Switcher Pill (matching ^/v in reference image)
                VStack(spacing: 0) {
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            donutMode = .planCompletion
                        }
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(donutMode == .planCompletion ? AppSurfaceTheme.coralText : AppSurfaceTheme.secondaryText.opacity(0.6))
                            .frame(width: 28, height: 16)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("切换到规划完成度")

                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            donutMode = .taskPriority
                        }
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(donutMode == .taskPriority ? AppSurfaceTheme.coralText : AppSurfaceTheme.secondaryText.opacity(0.6))
                            .frame(width: 28, height: 16)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("切换到任务优先级分布")
                }
                .padding(.vertical, 3)
                .padding(.horizontal, 3)
                .background(
                    Capsule()
                        .fill(AppSurfaceTheme.sandRaised)
                        .overlay(
                            Capsule().stroke(Color.black.opacity(0.04), lineWidth: 0.5)
                        )
                        .shadow(color: AppSurfaceTheme.lightShadow, radius: 2, x: -1, y: -1)
                        .shadow(color: AppSurfaceTheme.darkShadow, radius: 2, x: 1, y: 1.5)
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                        donutMode = (donutMode == .planCompletion ? .taskPriority : .planCompletion)
                    }
                }
            }

            // Content based on donutMode
            if donutMode == .planCompletion {
                planCompletionDonutContent
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                taskPriorityDonutContent
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .padding(14)
        .background(clayCardBackground)
    }

    // MARK: - 5A. Mode 1: 规划完成度 (Plan Completion)
    private var planCompletionDonutContent: some View {
        let info = computePlanProgress()

        return HStack(spacing: 16) {
            // Left Donut: Coral Clay and Warm Oat with clickable Flag
            TwoToneDonutView(
                primaryShare: Double(info.percent) / 100.0,
                primaryGradient: AppSurfaceTheme.coralGradient,
                secondaryGradient: LinearGradient(
                    colors: [AppHomePalette.donutTrackLight, AppHomePalette.donutTrackDeep],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                isGoalSelected: currentSelectedGoal != nil,
                onFlagTapped: {
                    isShowingGoalPickerPopover.toggle()
                }
            )
            .frame(width: 76, height: 76)
            .popover(isPresented: $isShowingGoalPickerPopover, arrowEdge: .bottom) {
                goalPickerPopoverView
            }

            // Center: Big Percentage
            VStack(alignment: .leading, spacing: 4) {
                Text("\(info.percent)%")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                // Breakdown items
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(AppSurfaceTheme.coralClay)
                            .frame(width: 8, height: 8)
                        Text(info.label1)
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                        Text(info.value1)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                    }

                    HStack(spacing: 6) {
                        Circle()
                            .fill(AppSurfaceTheme.warmOat)
                            .frame(width: 8, height: 8)
                        Text(info.label2)
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                        Text(info.value2)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)
    }

    private struct PlanProgressInfo {
        let percent: Int
        let label1: String
        let value1: String
        let label2: String
        let value2: String
    }

    private func computePlanProgress() -> PlanProgressInfo {
        if let goal = currentSelectedGoal {
            let pct = planViewModel.progressPercent(for: goal) ?? 0
            if !goal.subtasks.isEmpty {
                let completed = planViewModel.completedSubtaskCount(for: goal)
                let total = goal.subtasks.count
                let remaining = max(0, total - completed)
                return PlanProgressInfo(
                    percent: pct,
                    label1: "已完成子任务",
                    value1: "\(completed) 项",
                    label2: "进行中子任务",
                    value2: "\(remaining) 项"
                )
            } else {
                return PlanProgressInfo(
                    percent: pct,
                    label1: "目标状态",
                    value1: goal.status.title,
                    label2: "子任务",
                    value2: "暂无子任务"
                )
            }
        }

        let goals = planViewModel.goals
        let allSubtasks = goals.flatMap(\.subtasks)

        if !allSubtasks.isEmpty {
            let completedSubtasks = allSubtasks.filter(\.isCompleted).count
            let total = allSubtasks.count
            let pct = total > 0 ? Int(round(Double(completedSubtasks) / Double(total) * 100)) : 0
            let completedGoals = goals.filter { $0.status == .completed }.count
            let inProgressGoals = max(0, goals.count - completedGoals)
            return PlanProgressInfo(
                percent: pct,
                label1: "已完成规划",
                value1: "\(completedGoals) 项",
                label2: "进行中目标",
                value2: "\(inProgressGoals) 项"
            )
        } else if !goals.isEmpty {
            let completedGoals = goals.filter { $0.status == .completed }.count
            let total = goals.count
            let pct = total > 0 ? Int(round(Double(completedGoals) / Double(total) * 100)) : 0
            return PlanProgressInfo(
                percent: pct,
                label1: "已完成规划",
                value1: "\(completedGoals) 项",
                label2: "进行中目标",
                value2: "\(max(0, total - completedGoals)) 项"
            )
        } else {
            let tasks = tasksViewModel.tasks
            let completed = tasks.filter(\.isCompleted).count
            let total = max(1, tasks.count)
            let pct = tasks.isEmpty ? 68 : Int(round(Double(completed) / Double(total) * 100))
            return PlanProgressInfo(
                percent: pct,
                label1: "已完成规划",
                value1: "\(completed) 项",
                label2: "进行中目标",
                value2: "\(max(0, tasks.count - completed)) 项"
            )
        }
    }

    // MARK: - Goal Picker Popover (点击旗子选择目标)
    private var goalPickerPopoverView: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "flag.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AppSurfaceTheme.coralText)

                Text("选择规划目标")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Spacer()

                if !planViewModel.goals.isEmpty {
                    Text("\(planViewModel.goals.count) 个目标")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                }
            }
            .padding(.bottom, 2)

            Rectangle()
                .fill(AppSurfaceTheme.sandBorder.opacity(0.5))
                .frame(height: 1)

            // 1. All Goals Overview Option
            Button {
                updateSelectedGoal(to: nil)
                isShowingGoalPickerPopover = false
            } label: {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(selectedGoalID == nil ? AppSurfaceTheme.coralClay.opacity(0.16) : AppSurfaceTheme.sandSunken)
                            .frame(width: 28, height: 28)

                        Image(systemName: "square.grid.2x2.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(selectedGoalID == nil ? AppSurfaceTheme.coralText : AppSurfaceTheme.secondaryText)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("全部规划 (总览)")
                            .font(.system(size: 13, weight: selectedGoalID == nil ? .bold : .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)

                        Text("综合显示所有目标的完成进度")
                            .font(.system(size: 11, weight: .regular, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.tertiaryText)
                    }

                    Spacer()

                    if selectedGoalID == nil {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(AppSurfaceTheme.coralText)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(selectedGoalID == nil ? AppSurfaceTheme.sandSunken.opacity(0.8) : Color.clear)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Rectangle()
                .fill(AppSurfaceTheme.sandBorder.opacity(0.35))
                .frame(height: 1)

            // 2. Goals List
            if planViewModel.goals.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "flag.slash")
                        .font(.system(size: 20))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                    Text("暂无规划目标")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 4) {
                        ForEach(planViewModel.goals) { goal in
                            let isSelected = selectedGoalID == goal.id
                            let pct = planViewModel.progressPercent(for: goal) ?? 0

                            Button {
                                updateSelectedGoal(to: goal.id)
                                isShowingGoalPickerPopover = false
                            } label: {
                                HStack(spacing: 8) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(isSelected ? AppSurfaceTheme.coralClay.opacity(0.18) : AppSurfaceTheme.sandSunken)
                                            .frame(width: 28, height: 28)

                                        Image(systemName: isSelected ? "flag.fill" : "flag")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(isSelected ? AppSurfaceTheme.coralText : AppSurfaceTheme.secondaryText)
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(goal.title)
                                                .font(.system(size: 13, weight: isSelected ? .bold : .medium, design: .rounded))
                                                .foregroundStyle(AppSurfaceTheme.primaryText)
                                                .lineLimit(1)

                                            goalStatusBadge(for: goal.status)
                                        }

                                        Text(goalSubtaskSummaryText(for: goal))
                                            .font(.system(size: 11, weight: .regular, design: .rounded))
                                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                                            .lineLimit(1)
                                    }

                                    Spacer()

                                    Text("\(pct)%")
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundStyle(isSelected ? AppSurfaceTheme.coralText : AppSurfaceTheme.secondaryText)

                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(AppSurfaceTheme.coralText)
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isSelected ? AppSurfaceTheme.sandSunken.opacity(0.85) : Color.clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 190)
            }

            Rectangle()
                .fill(AppSurfaceTheme.sandBorder.opacity(0.35))
                .frame(height: 1)

            // 3. Footer: Navigate to Plan section
            Button {
                isShowingGoalPickerPopover = false
                onNavigateToSection(.plan)
            } label: {
                HStack {
                    Text("前往规划页面管理目标")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(AppSurfaceTheme.secondaryText)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(width: 280)
        .background(AppCardSurface(style: .elevated, cornerRadius: 16))
    }

    private func goalStatusBadge(for status: PlanGoalStatus) -> some View {
        Text(status.title)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(AppSurfaceTheme.secondaryText)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(
                Capsule()
                    .fill(AppSurfaceTheme.sandSunken)
            )
    }

    private func goalSubtaskSummaryText(for goal: PlanGoal) -> String {
        if goal.subtasks.isEmpty {
            return "暂无子任务"
        }
        let completed = planViewModel.completedSubtaskCount(for: goal)
        return "\(completed)/\(goal.subtasks.count) 个子任务达成"
    }

    // MARK: - 5B. Mode 2: 任务优先级分布 (Task Priority Distribution)
    private var taskPriorityDonutContent: some View {
        let tasks = tasksViewModel.tasks
        let total = max(1, tasks.count)
        let highCount = tasks.filter { $0.priority == .high }.count
        let medCount = tasks.filter { $0.priority == .medium }.count
        let lowOrNoneCount = max(0, tasks.count - highCount - medCount)

        let highPct = tasks.count > 0 ? Int(round(Double(highCount) / Double(total) * 100)) : 0
        let medPct = tasks.count > 0 ? Int(round(Double(medCount) / Double(total) * 100)) : 0
        let lowPct = tasks.count > 0 ? max(0, 100 - highPct - medPct) : 0

        return HStack(spacing: 16) {
            ClayDonutView(
                highShare: tasks.count > 0 ? Double(highCount) / Double(total) : 0.33,
                mediumShare: tasks.count > 0 ? Double(medCount) / Double(total) : 0.33,
                lowShare: tasks.count > 0 ? Double(lowOrNoneCount) / Double(total) : 0.34
            )
            .frame(width: 76, height: 76)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(highPct)%")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text("高优占比")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                VStack(alignment: .leading, spacing: 4) {
                    legendRow(color: AppSurfaceTheme.coralClay, title: "高优", count: highCount, percentage: highPct)
                    legendRow(color: AppSurfaceTheme.warmOat, title: "中优", count: medCount, percentage: medPct)
                    legendRow(color: AppSurfaceTheme.mintCeladon, title: "普通", count: lowOrNoneCount, percentage: lowPct)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)
    }

    private func legendRow(color: Color, title: String, count: Int, percentage: Int) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)

            Text(title)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            Text("\(count)")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.secondaryText)

            Spacer()

            Text("\(percentage)%")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)
        }
    }

    private var clayCardBackground: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(AppSurfaceTheme.sandRaised)
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.black.opacity(0.04), lineWidth: 0.5)
            )
            .shadow(color: AppSurfaceTheme.lightShadow, radius: 6, x: -3, y: -3)
            .shadow(color: AppSurfaceTheme.darkShadow, radius: 8, x: 4, y: 5)
    }
}

// MARK: - 焦虑度等级模型 (数据驱动分析：低、中低、中、中高、高，对应彩虹仪表盘)
enum AnxietyLevel: Int, CaseIterable, Comparable, Identifiable {
    case low = 1          // 低
    case mediumLow = 2    // 中低
    case medium = 3       // 中
    case mediumHigh = 4   // 中高
    case high = 5         // 高

    var id: Int { rawValue }

    static func < (lhs: AnxietyLevel, rhs: AnxietyLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var title: String {
        switch self {
        case .low: return "低"
        case .mediumLow: return "中低"
        case .medium: return "中"
        case .mediumHigh: return "中高"
        case .high: return "高"
        }
    }

    // 采自参考图 media_1788584288348.png 的五段彩虹仪表盘色
    var color: Color {
        switch self {
        case .low:
            // 低: 深绿色 #23A057 / RGB(35, 160, 87)
            return AppMoodGaugePalette.low
        case .mediumLow:
            // 中低: 浅绿色 #91CE69 / RGB(145, 206, 105)
            return AppMoodGaugePalette.mediumLow
        case .medium:
            // 中: 黄色 #FBBA4D / RGB(251, 186, 77)
            return AppMoodGaugePalette.medium
        case .mediumHigh:
            // 中高: 橙色 #EF846A / RGB(239, 132, 106)
            return AppMoodGaugePalette.mediumHigh
        case .high:
            // 高: 红色 #F11642 / RGB(241, 22, 66)
            return AppMoodGaugePalette.high
        }
    }

    // 未达到的等级呈现半透明的灰色
    var inactiveColor: Color {
        AppMoodGaugePalette.inactive.opacity(0.32)
    }

    var explanation: String {
        switch self {
        case .low:
            return "心态平稳，专注效率优异"
        case .mediumLow:
            return "状态良好，轻微压力但节奏从容"
        case .medium:
            return "负荷适中，建议劳逸结合"
        case .mediumHigh:
            return "待办或分心较多，建议适当减负"
        case .high:
            return "焦虑度较高，建议深呼吸或拆解步骤"
        }
    }
}

// MARK: - 彩虹焦虑刻度段计算 (上半圆 180°~360°，共5段均匀分布，含微隙)
struct AnxietyGaugeSegment: Identifiable {
    let level: AnxietyLevel
    let startAngle: Angle
    let endAngle: Angle

    var id: Int { level.rawValue }

    static let allSegments: [AnxietyGaugeSegment] = {
        let gap: Double = 3.5
        let totalSpan: Double = 180.0
        let segmentSpan = (totalSpan - (4 * gap)) / 5.0
        let startBase: Double = 180.0

        return AnxietyLevel.allCases.enumerated().map { index, level in
            let start = startBase + Double(index) * (segmentSpan + gap)
            let end = start + segmentSpan
            return AnxietyGaugeSegment(
                level: level,
                startAngle: .degrees(start),
                endAngle: .degrees(end)
            )
        }
    }()
}

// MARK: - 焦虑度评估细项模型 (支持数据源透视与各维度加权拆解)
struct AnxietyEvaluationBreakdown: Equatable, Sendable {
    let baseScore: Double

    // 1. 分心率
    let ratedSessionsCount: Int
    let distractedSessionsCount: Int
    let distractionRatio: Double
    let distractionScore: Double

    // 2. 逾期任务
    let overdueTasksCount: Int
    let overdueScore: Double

    // 3. 高优待办
    let highPriorityIncompleteCount: Int
    let highPriorityScore: Double

    // 4. 待办总负荷
    let incompleteTasksCount: Int
    let backlogScore: Double

    // 5. 今日行动减压
    let todayCompletedCount: Int
    let todayCompletedScore: Double
    let todayFocusMinutes: Int
    let todayFocusScore: Double

    let rawScore: Double
    let clampedScore: Double
    let level: AnxietyLevel
}

// MARK: - 仪表盘圆弧切片形状 (严格顺时针绘制上半圆 180° -> 270° -> 360°)
private struct GaugeArcSegmentShape: Shape {
    let startAngle: Angle
    let endAngle: Angle
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = max(0, (min(rect.width, rect.height) / 2) - inset)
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

// MARK: - Concentric Dial Avatar View (上半圆彩虹焦虑度刻度弧头像，彻底移除旧版金色发光流光)
private struct ConcentricDialAvatarView: View {
    let avatarKey: String
    var anxietyLevel: AnxietyLevel = .low
    var size: CGFloat = 88

    private var gaugeStrokeWidth: CGFloat {
        max(5.0, size * 0.075)
    }

    private var avatarDimension: CGFloat {
        size * 0.78
    }

    var body: some View {
        ZStack {
            // 1. Ceramic base platter with dual soft clay shadow
            Circle()
                .fill(AppSurfaceTheme.sandRaised)
                .frame(width: size, height: size)
                .shadow(color: AppSurfaceTheme.lightShadow, radius: 4, x: -2, y: -2)
                .shadow(color: AppSurfaceTheme.darkShadow, radius: 5, x: 2.5, y: 3.5)

            // 2. Background Track Arc for Upper Semicircle (180° to 360°)
            GaugeArcSegmentShape(
                startAngle: .degrees(180),
                endAngle: .degrees(360),
                inset: gaugeStrokeWidth / 2
            )
            .stroke(
                AppMoodGaugePalette.inactive.opacity(0.18),
                style: StrokeStyle(lineWidth: gaugeStrokeWidth, lineCap: .butt)
            )
            .frame(width: size, height: size)

            // 3. Five Distinct Rainbow Gauge Segments (低, 中低, 中, 中高, 高)
            // 未达到则呈现半透明的灰色
            ForEach(AnxietyGaugeSegment.allSegments) { seg in
                let isReached = seg.level <= anxietyLevel
                GaugeArcSegmentShape(
                    startAngle: seg.startAngle,
                    endAngle: seg.endAngle,
                    inset: gaugeStrokeWidth / 2
                )
                .stroke(
                    isReached ? seg.level.color : seg.level.inactiveColor,
                    style: StrokeStyle(lineWidth: gaugeStrokeWidth, lineCap: .butt)
                )
                .frame(width: size, height: size)
            }

            // 4. Inner Fine Ceramic Bezel Rim around Avatar
            Circle()
                .stroke(
                    AppSurfaceTheme.sandBorder.opacity(0.8),
                    lineWidth: 1.2
                )
                .frame(width: avatarDimension + 3, height: avatarDimension + 3)

            // 5. Avatar Glyph / Image
            AvatarDisplayView(avatarKey: avatarKey, size: avatarDimension)
                .clipShape(Circle())
        }
        .animation(.easeInOut(duration: 0.35), value: anxietyLevel)
    }
}

// MARK: - 焦虑度说明弹窗小卡片 (数据来源与算法构成)
struct AnxietyExplanationCard: View {
    let breakdown: AnxietyEvaluationBreakdown
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Header
            headerRow
                .padding(.horizontal, 24)
                .padding(.top, 22)
                .padding(.bottom, 16)

            Divider()
                .padding(.horizontal, 20)

            // Scrollable Content
            ScrollView(.vertical, showsIndicators: true) {
                VStack(spacing: 16) {
                    // Current Status Card
                    currentStatusSection

                    // Data Sources Section
                    dataSourcesSection

                    // Algorithm Breakdown Section
                    algorithmSection

                    // Five Levels Range Scale
                    fiveLevelsSection
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
            .defaultScrollAnchor(.top)
            .frame(maxHeight: 560)

            Divider()
                .padding(.horizontal, 20)

            // Footer action
            footerRow
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
        }
        .frame(width: 530)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(AppSurfaceTheme.sandBase)
                .overlay(
                    AppCardSurface(style: .elevated, cornerRadius: 22)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AppSurfaceTheme.sandBorder.opacity(0.7), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.22), radius: 28, x: 0, y: 12)
        .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.5), radius: 10, x: 0, y: 4)
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(breakdown.level.color.opacity(0.15))
                    .frame(width: 36, height: 36)

                Image(systemName: "gauge.with.needle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(breakdown.level.color)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("焦虑度评估机制")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Text("数据驱动的心智负荷与专注状态分析")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }

            Spacer()

            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
            }
            .buttonStyle(.plain)
            .focusable(false)
            .keyboardShortcut(.cancelAction)
            .help("关闭说明")
        }
    }

    private var currentStatusSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(breakdown.level.color)
                        .frame(width: 8, height: 8)

                    Text("当前评估 · \(breakdown.level.title)")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(breakdown.level.color.opacity(0.15))
                )

                Spacer()

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(Int(round(breakdown.clampedScore)))")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(breakdown.level.color)
                    Text("/ 100 分")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
            }

            // Rainbow progress bar with marker
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    LinearGradient(
                        colors: AnxietyLevel.allCases.map(\.color),
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(height: 6)
                    .clipShape(Capsule())

                    Circle()
                        .fill(Color.white)
                        .frame(width: 12, height: 12)
                        .shadow(color: Color.black.opacity(0.25), radius: 2, x: 0, y: 1)
                        .overlay(
                            Circle()
                                .stroke(breakdown.level.color, lineWidth: 2.5)
                        )
                        .offset(x: max(0, min(geo.size.width - 12, (geo.size.width - 12) * (CGFloat(breakdown.clampedScore) / 100.0))))
                }
            }
            .frame(height: 12)

            Text(breakdown.level.explanation)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(AppSurfaceTheme.secondaryText)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AppSurfaceTheme.sandSunken.opacity(0.75))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(breakdown.level.color.opacity(0.25), lineWidth: 1)
                )
        )
    }

    private var dataSourcesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("数据来源", systemImage: "tray.full.fill")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            VStack(spacing: 8) {
                dataSourceItem(
                    icon: "sparkles",
                    color: AppHomePalette.insightWarm,
                    title: "专注复盘记录",
                    detail: "统计专注会话结束后的「专注 / 一般 / 分心」反思记录，近期的分心频率是衡量心境浮躁的关键指标。"
                )

                dataSourceItem(
                    icon: "checklist",
                    color: AppHomePalette.insightCool,
                    title: "待办任务负荷",
                    detail: "实时扫描任务库，检测截止时间逾期、高优待办积压与未完成总待办量。任务压积直接造成心理隐形负担。"
                )

                dataSourceItem(
                    icon: "bolt.fill",
                    color: AppHomePalette.insightGreen,
                    title: "今日即时推进",
                    detail: "检测今日已完成任务数与今日累计专注时长。正面积极的行动是化解焦虑、释放心理压力的最强良药。"
                )
            }
        }
    }

    private func dataSourceItem(icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 22, height: 22)
                .background(
                    Circle()
                        .fill(color.opacity(0.12))
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Text(detail)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(AppSurfaceTheme.sandSunken.opacity(0.45))
        )
    }

    private var algorithmSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("算法构成与加权规则", systemImage: "function")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            VStack(spacing: 6) {
                algorithmFactorRow(
                    name: "基准底分",
                    rule: "起始基准评分，作为平衡中轴",
                    currentText: "基础值",
                    delta: breakdown.baseScore
                )

                algorithmFactorRow(
                    name: "分心率加权",
                    rule: "≥50% (+30) | ≥30% (+20) | ≥15% (+10) | <10% (-10)",
                    currentText: breakdown.ratedSessionsCount >= 2 ? "分心率 \(Int(round(breakdown.distractionRatio * 100)))%" : "样本不足",
                    delta: breakdown.distractionScore
                )

                algorithmFactorRow(
                    name: "逾期任务惩罚",
                    rule: "≥3项 (+25) | 2项 (+18) | 1项 (+10) | 无逾期 (-5)",
                    currentText: "逾期 \(breakdown.overdueTasksCount) 项",
                    delta: breakdown.overdueScore
                )

                algorithmFactorRow(
                    name: "高优待办积压",
                    rule: "高优未完成 ≥3项 (+18) | ≥1项 (+10)",
                    currentText: "高优待办 \(breakdown.highPriorityIncompleteCount) 项",
                    delta: breakdown.highPriorityScore
                )

                algorithmFactorRow(
                    name: "待办总负荷",
                    rule: "未完成 ≥10项 (+16) | ≥5项 (+8) | 全部清空 (-15)",
                    currentText: "未完成 \(breakdown.incompleteTasksCount) 项",
                    delta: breakdown.backlogScore
                )

                algorithmFactorRow(
                    name: "今日行动减压",
                    rule: "今日完成任务(最多-20) / 专注时长(最多-18)",
                    currentText: "完成 \(breakdown.todayCompletedCount) 项 · 专注 \(breakdown.todayFocusMinutes) 分",
                    delta: breakdown.todayCompletedScore + breakdown.todayFocusScore
                )
            }
        }
    }

    private func algorithmFactorRow(
        name: String,
        rule: String,
        currentText: String,
        delta: Double
    ) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Text("(\(currentText))")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                Text(rule)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }

            Spacer()

            Text(scoreDeltaText(delta))
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(scoreDeltaColor(delta))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(scoreDeltaColor(delta).opacity(0.12))
                )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(AppSurfaceTheme.sandSunken.opacity(0.35))
        )
    }

    private func scoreDeltaText(_ delta: Double) -> String {
        if delta > 0 {
            return "+\(Int(round(delta)))"
        } else if delta < 0 {
            return "\(Int(round(delta)))"
        } else {
            return "0"
        }
    }

    private func scoreDeltaColor(_ delta: Double) -> Color {
        if delta > 0 {
            return AppHomePalette.deltaWorse
        } else if delta < 0 {
            return AppHomePalette.deltaBetter
        } else {
            return AppSurfaceTheme.secondaryText
        }
    }

    private var fiveLevelsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("等级区间划分", systemImage: "slider.horizontal.3")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            HStack(spacing: 4) {
                ForEach(AnxietyLevel.allCases) { lvl in
                    let isCurrent = lvl == breakdown.level
                    VStack(spacing: 2) {
                        HStack(spacing: 2) {
                            Circle()
                                .fill(lvl.color)
                                .frame(width: 5, height: 5)
                            Text(lvl.title)
                                .font(.system(size: 10, weight: isCurrent ? .bold : .medium))
                                .foregroundStyle(isCurrent ? AppSurfaceTheme.primaryText : AppSurfaceTheme.secondaryText)
                        }

                        Text(rangeText(for: lvl))
                            .font(.system(size: 10, weight: .regular))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isCurrent ? lvl.color.opacity(0.18) : AppSurfaceTheme.sandSunken.opacity(0.4))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(isCurrent ? lvl.color : Color.clear, lineWidth: 1.2)
                            )
                    )
                }
            }
        }
    }

    private func rangeText(for level: AnxietyLevel) -> String {
        switch level {
        case .low: return "0~19分"
        case .mediumLow: return "20~39分"
        case .medium: return "40~59分"
        case .mediumHigh: return "60~79分"
        case .high: return "80~100分"
        }
    }

    private var footerRow: some View {
        HStack {
            Spacer()

            Button {
                onDismiss()
            } label: {
                Text("我知道了")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.onCoralText)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(AppSurfaceTheme.coralClay)
                    )
                    .shadow(color: AppSurfaceTheme.coralGlow, radius: 4, x: 0, y: 2)
            }
            .buttonStyle(.plain)
            .focusable(false)

            Spacer()
        }
    }
}

// MARK: - Clay Wave Area Chart View (陶质平滑波形曲线图，对应参考设计图 S3ncing 卡片)
private struct ClayWaveAreaChartView: View {
    let weeklyData: [DayFocusMetric]
    let maxMinutes: Int

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let chartRightPadding: CGFloat = 34
            let chartLeftPadding: CGFloat = 10
            let chartBottomPadding: CGFloat = 20
            let chartTopPadding: CGFloat = 16
            let usableWidth = w - chartLeftPadding - chartRightPadding
            let usableHeight = h - chartTopPadding - chartBottomPadding

            let count = max(1, weeklyData.count)
            let stepX = count > 1 ? usableWidth / CGFloat(count - 1) : 0

            let points: [CGPoint] = weeklyData.enumerated().map { index, item in
                let x = chartLeftPadding + CGFloat(index) * stepX
                let ratio = CGFloat(min(item.focusMinutes, maxMinutes)) / CGFloat(maxMinutes)
                let y = chartTopPadding + usableHeight * (1.0 - ratio)
                return CGPoint(x: x, y: y)
            }

            ZStack(alignment: .topLeading) {
                // Horizontal gridlines (top, mid, baseline)
                Path { path in
                    let yTop = chartTopPadding
                    let yMid = chartTopPadding + usableHeight * 0.5
                    let yBottom = chartTopPadding + usableHeight
                    path.move(to: CGPoint(x: chartLeftPadding, y: yTop))
                    path.addLine(to: CGPoint(x: w - chartRightPadding, y: yTop))
                    path.move(to: CGPoint(x: chartLeftPadding, y: yMid))
                    path.addLine(to: CGPoint(x: w - chartRightPadding, y: yMid))
                    path.move(to: CGPoint(x: chartLeftPadding, y: yBottom))
                    path.addLine(to: CGPoint(x: w - chartRightPadding, y: yBottom))
                }
                .stroke(
                    Color.black.opacity(0.04),
                    style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                )

                // Y-Axis Labels
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(maxMinutes)m")
                        .font(.system(size: 8, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                    Spacer()
                    Text("\(maxMinutes / 2)m")
                        .font(.system(size: 8, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                    Spacer()
                    Text("0")
                        .font(.system(size: 8, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                }
                .frame(width: chartRightPadding - 4, height: usableHeight, alignment: .trailing)
                .position(x: w - (chartRightPadding - 4) / 2, y: chartTopPadding + usableHeight / 2)

                // Wave Area Fill
                if points.count > 1 {
                    smoothAreaPath(points: points, baseline: chartTopPadding + usableHeight)
                        .fill(
                            LinearGradient(
                                colors: [
                                    AppSurfaceTheme.coralClayLight.opacity(0.38),
                                    AppSurfaceTheme.coralClay.opacity(0.06),
                                    Color.clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                    // Spline Stroke
                    smoothSplinePath(points: points)
                        .stroke(
                            LinearGradient(
                                colors: [AppSurfaceTheme.coralClayLight, AppSurfaceTheme.coralClay],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round)
                        )
                        .shadow(color: AppSurfaceTheme.coralGlow, radius: 3, y: 1.5)
                }

                // Data Points & Labels
                ForEach(Array(weeklyData.enumerated()), id: \.element.id) { index, item in
                    let pt = index < points.count ? points[index] : CGPoint.zero

                    // Node dot
                    if item.isToday {
                        // Highlighted ceramic node for today
                        Circle()
                            .fill(AppSurfaceTheme.coralClay)
                            .frame(width: 9, height: 9)
                            .overlay(
                                Circle()
                                    .stroke(AppSurfaceTheme.sandRaised, lineWidth: 2)
                            )
                            .shadow(color: AppSurfaceTheme.coralGlow, radius: 3, y: 1)
                            .position(pt)

                        // Floating tooltip badge above today
                        if item.focusMinutes > 0 {
                            Text("\(item.focusMinutes)m")
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.onCoralText)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(AppSurfaceTheme.coralClay))
                                .shadow(color: AppSurfaceTheme.coralGlow, radius: 2, y: 1)
                                .position(x: pt.x, y: max(8, pt.y - 13))
                        }
                    } else {
                        // Subtle node dot
                        Circle()
                            .fill(AppSurfaceTheme.sandRaised)
                            .frame(width: 5, height: 5)
                            .overlay(
                                Circle()
                                    .stroke(AppSurfaceTheme.coralClay.opacity(item.focusMinutes > 0 ? 0.75 : 0.35), lineWidth: 1.2)
                            )
                            .position(pt)
                    }

                    // Weekday label
                    Text(item.dayName)
                        .font(.system(size: 10, weight: item.isToday ? .bold : .medium, design: .rounded))
                        .foregroundStyle(item.isToday ? AppSurfaceTheme.coralText : AppSurfaceTheme.secondaryText)
                        .position(x: pt.x, y: h - chartBottomPadding / 2 + 2)
                }
            }
        }
    }

    private func smoothSplinePath(points: [CGPoint]) -> Path {
        var path = Path()
        guard points.count > 1 else { return path }
        path.move(to: points[0])
        for i in 0..<points.count - 1 {
            let p0 = i > 0 ? points[i - 1] : points[i]
            let p1 = points[i]
            let p2 = points[i + 1]
            let p3 = i + 2 < points.count ? points[i + 2] : p2

            let cp1 = CGPoint(
                x: p1.x + (p2.x - p0.x) / 6.0,
                y: p1.y + (p2.y - p0.y) / 6.0
            )
            let cp2 = CGPoint(
                x: p2.x - (p3.x - p1.x) / 6.0,
                y: p2.y - (p3.y - p1.y) / 6.0
            )
            path.addCurve(to: p2, control1: cp1, control2: cp2)
        }
        return path
    }

    private func smoothAreaPath(points: [CGPoint], baseline: CGFloat) -> Path {
        var path = Path()
        guard let first = points.first, let last = points.last, points.count > 1 else { return path }
        path.move(to: CGPoint(x: first.x, y: baseline))
        path.addLine(to: first)

        for i in 0..<points.count - 1 {
            let p0 = i > 0 ? points[i - 1] : points[i]
            let p1 = points[i]
            let p2 = points[i + 1]
            let p3 = i + 2 < points.count ? points[i + 2] : p2

            let cp1 = CGPoint(
                x: p1.x + (p2.x - p0.x) / 6.0,
                y: p1.y + (p2.y - p0.y) / 6.0
            )
            let cp2 = CGPoint(
                x: p2.x - (p3.x - p1.x) / 6.0,
                y: p2.y - (p3.y - p1.y) / 6.0
            )
            path.addCurve(to: p2, control1: cp1, control2: cp2)
        }

        path.addLine(to: CGPoint(x: last.x, y: baseline))
        path.closeSubpath()
        return path
    }
}

// MARK: - Two Tone Donut View (双色环形图，用于规划完成度，点击中心旗子可选择目标)
private struct TwoToneDonutView: View {
    let primaryShare: Double
    let primaryGradient: LinearGradient
    let secondaryGradient: LinearGradient
    var isGoalSelected: Bool = false
    var onFlagTapped: (() -> Void)? = nil

    @State private var isHovering: Bool = false

    var body: some View {
        let safePrimary = primaryShare <= 0 ? 0.02 : (primaryShare >= 1.0 ? 1.0 : min(max(primaryShare, 0.02), 0.98))

        ZStack {
            // Secondary (Remaining)
            if safePrimary < 1.0 {
                Circle()
                    .trim(from: CGFloat(safePrimary), to: 1.0)
                    .stroke(secondaryGradient, style: StrokeStyle(lineWidth: 16, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }

            // Primary (Completed)
            Circle()
                .trim(from: 0, to: CGFloat(safePrimary))
                .stroke(primaryGradient, style: StrokeStyle(lineWidth: 16, lineCap: .butt))
                .rotationEffect(.degrees(-90))

            // Inner circle / Flag Button
            Button {
                onFlagTapped?()
            } label: {
                ZStack {
                    Circle()
                        .fill(isHovering ? AppSurfaceTheme.sandSunken : AppSurfaceTheme.sandRaised)
                        .frame(width: 46, height: 46)
                        .shadow(color: Color.black.opacity(isHovering ? 0.12 : 0.06), radius: isHovering ? 4 : 3, y: 1)
                        .overlay(
                            Circle()
                                .stroke(
                                    isGoalSelected
                                        ? AppSurfaceTheme.coralClay.opacity(0.8)
                                        : (isHovering ? AppSurfaceTheme.coralClayLight.opacity(0.6) : Color.white.opacity(0.7)),
                                    lineWidth: isGoalSelected ? 1.8 : 1
                                )
                        )

                    Image(systemName: isGoalSelected ? "flag.fill" : "flag.checkered")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AppSurfaceTheme.coralText)
                        .scaleEffect(isHovering ? 1.12 : 1.0)
                }
            }
            .buttonStyle(.plain)
            .contentShape(Circle())
            .onHover { hovering in
                withAnimation(.easeInOut(duration: 0.18)) {
                    isHovering = hovering
                }
            }
            .help(isGoalSelected ? "点击切换规划目标" : "点击选择规划中的目标")
        }
        .padding(6)
    }
}

// MARK: - 3D Clay Donut Chart View (粘土甜甜圈环形图，用于任务优先级，对应参考图 Parrils 309 卡片)
private struct ClayDonutView: View {
    let highShare: Double
    let mediumShare: Double
    let lowShare: Double

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: CGFloat(highShare))
                .stroke(
                    LinearGradient(
                        colors: [AppSurfaceTheme.coralClayLight, AppSurfaceTheme.coralClay],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: 16, lineCap: .butt)
                )
                .rotationEffect(.degrees(-90))

            Circle()
                .trim(from: CGFloat(highShare), to: CGFloat(highShare + mediumShare))
                .stroke(
                    LinearGradient(
                        colors: [AppSurfaceTheme.warmOat, AppSurfaceTheme.warmOatDark],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: 16, lineCap: .butt)
                )
                .rotationEffect(.degrees(-90))

            Circle()
                .trim(from: CGFloat(highShare + mediumShare), to: 1.0)
                .stroke(
                    LinearGradient(
                        colors: [AppSurfaceTheme.mintCeladon, AppSurfaceTheme.mintCeladonDark],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: 16, lineCap: .butt)
                )
                .rotationEffect(.degrees(-90))

            Circle()
                .fill(AppSurfaceTheme.sandRaised)
                .frame(width: 46, height: 46)
                .shadow(color: Color.black.opacity(0.06), radius: 3, y: 1)

            Image(systemName: "chart.pie.fill")
                .font(.system(size: 13))
                .foregroundStyle(AppSurfaceTheme.coralText)
        }
        .padding(6)
    }
}

// MARK: - AI 每日工作区与本地足迹智能简报卡片 (融合主题文字版)
struct AIBriefingCardView: View {
    @ObservedObject var tasksViewModel: TasksViewModel
    @ObservedObject private var briefingService = AIWorkspaceBriefingService.shared

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Text(briefingService.currentBriefing)
                .font(.system(size: 15, weight: .regular, design: .rounded))
                .lineSpacing(7)
                .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.clear)
        .contextMenu {
            Button {
                Task {
                    await briefingService.refreshBriefing(tasks: tasksViewModel.tasks)
                }
            } label: {
                Label("重新生成 AI 洞察", systemImage: "sparkles")
            }
        }
        .onAppear {
            briefingService.checkDailyBriefingUpdateIfNeeded(tasks: tasksViewModel.tasks)
        }
    }
}

// MARK: - AI 每日 06:00 晨间早报流 (碎片化子卡片：一个任务一张卡片)

struct AIBriefingFeedView: View {
    @ObservedObject var tasksViewModel: TasksViewModel
    @ObservedObject private var briefingService = AIWorkspaceBriefingService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header Bar：支持展示当前时段「晨间早报 (06:00)」或「夜间晚报 (22:00)」，右侧保留「与参谋复盘」及「重新扫描」
            feedHeaderBar

            // 碎片化子卡片：一个任务一张卡片
            VStack(spacing: 16) {
                ForEach(briefingService.activeFeed.cards) { card in
                    AIBriefingFeedCardView(card: card)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var feedHeaderBar: some View {
        let activeEdition = briefingService.currentActiveEditionBasedOnTime
        return HStack(alignment: .center, spacing: 12) {
            // 当前生效时段指示标签（22:00 之前仅展示晨间早报，22:00 之后仅展示夜间晚报，去除冗余切换按钮）
            HStack(spacing: 6) {
                Image(systemName: activeEdition == .morning ? "sparkles" : "moon.stars.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(
                        activeEdition == .morning
                            ? Color(red: 0.05, green: 0.62, blue: 0.58)
                            : Color(red: 0.85, green: 0.55, blue: 0.20)
                    )
                Text(activeEdition.rawValue)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                Text(activeEdition == .morning ? "06:00" : "22:00")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.88))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.black.opacity(0.06), lineWidth: 0.8)
                    )
                    .shadow(color: Color.black.opacity(0.04), radius: 2, y: 1)
            )
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppSurfaceTheme.sandBase.opacity(0.55))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(AppSurfaceTheme.sandBorder.opacity(0.6), lineWidth: 0.8)
                    )
            )

            Spacer()

            HStack(spacing: 8) {
                // 与参谋对话二级入口（居中精致弹窗）
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        briefingService.isShowingConsultantModal = true
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "bubble.left.and.text.bubble.right.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(red: 0.05, green: 0.62, blue: 0.58))
                        Text("与参谋复盘")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color(red: 0.88, green: 0.90, blue: 0.92), lineWidth: 1)
                            )
                            .shadow(color: Color.black.opacity(0.04), radius: 3, y: 1.5)
                    )
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .help("打开智能参谋对话面板，沟通调整今日排期并实时重排")

                // 一键重新扫描
                Button {
                    Task {
                        if activeEdition == .morning {
                            await briefingService.refreshAllBriefing(tasks: tasksViewModel.tasks)
                        } else {
                            await briefingService.refreshEveningBriefing(tasks: tasksViewModel.tasks)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        if briefingService.isScanningFeed || briefingService.isGenerating {
                            ProgressView()
                                .scaleEffect(0.65)
                                .frame(width: 14, height: 14)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        Text(briefingService.isScanningFeed ? "扫描中..." : "重新扫描")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color(red: 0.88, green: 0.90, blue: 0.92), lineWidth: 1)
                            )
                            .shadow(color: Color.black.opacity(0.04), radius: 3, y: 1.5)
                    )
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .disabled(briefingService.isScanningFeed || briefingService.isGenerating)
                .help(activeEdition == .morning ? "立即重新扫描并生成早报" : "立即重新扫描并生成晚报")
            }
        }
    }
}

// MARK: - 晨间早报碎片化任务卡片 (一个任务一张卡片)

struct AIBriefingFeedCardView: View {
    let card: AIBriefingFeedCard
    @ObservedObject private var briefingService = AIWorkspaceBriefingService.shared
    @State private var isEditingCardNote: Bool = false
    @State private var cardNoteText: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header: Category Icon + Category Badge + 右上角「今日不做 / 不再提醒 / 批注」快捷表态按钮
            HStack(alignment: .center, spacing: 7) {
                HStack(spacing: 7) {
                    Image(systemName: card.categoryIcon)
                        .font(.system(size: 13, weight: .bold))
                    Text(card.categoryBadge)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                }
                .foregroundStyle(themeColor(for: card.categoryThemeColor))

                Spacer()

                if card.kind != .deprioritized {
                    HStack(spacing: 6) {
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
                                isEditingCardNote.toggle()
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "bubble.left.and.text.bubble.right")
                                    .font(.system(size: 10, weight: .semibold))
                                Text("告诉Today")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            }
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(AppSurfaceTheme.sandBase.opacity(0.65))
                            )
                        }
                        .buttonStyle(.plain)
                        .help("针对这张卡片输入你的真实打算（如：推迟到周日 / 已经发过邮件了）")

                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                briefingService.markCardSkipToday(card)
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .font(.system(size: 10, weight: .semibold))
                                Text("今日不做")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            }
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(AppSurfaceTheme.sandBase.opacity(0.65))
                            )
                        }
                        .buttonStyle(.plain)
                        .help("今天不打算做这件事，移入底部降噪暂缓区并记录今日偏好")

                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                briefingService.markCardDismissPermanently(card)
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "eye.slash")
                                    .font(.system(size: 10, weight: .semibold))
                                Text("不再提醒")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            }
                            .foregroundStyle(AppSurfaceTheme.tertiaryText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(AppSurfaceTheme.sandBase.opacity(0.45))
                            )
                        }
                        .buttonStyle(.plain)
                        .help("这件事已经办结或无需再做，写入长期记忆并在后续 06:00 扫描中永久忽略")
                    }
                }
            }

            if isEditingCardNote {
                HStack(spacing: 8) {
                    TextField(
                        "",
                        text: $cardNoteText,
                        prompt: Text("告诉 Today 对这件事的安排（如：周日晚上再改 / 共同作者已口头确认）...")
                            .foregroundColor(AppSurfaceTheme.tertiaryText)
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                    .onSubmit {
                        submitCardNote()
                    }

                    Button {
                        submitCardNote()
                    } label: {
                        Text("确认暂缓并记入记忆")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.invertedText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(themeColor(for: card.categoryThemeColor))
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppSurfaceTheme.sandBase.opacity(0.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(AppSurfaceTheme.sandBorder.opacity(0.6), lineWidth: 0.8)
                        )
                )
            }

            // Title
            Text(card.title)
                .font(.system(size: 15.5, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            // Dynamic card body by kind
            cardBody

            if let btnText = card.actionButtonText, !btnText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button {
                    handleAction(card.actionType)
                } label: {
                    HStack(spacing: 6) {
                        Text(btnText)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10.5, weight: .bold))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(themeColor(for: card.categoryThemeColor).opacity(0.12))
                    )
                    .foregroundStyle(themeColor(for: card.categoryThemeColor))
                }
                .buttonStyle(.plain)
                .focusable(false)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.96))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color(red: 0.90, green: 0.92, blue: 0.94), lineWidth: 1.0)
                )
                .shadow(color: Color.black.opacity(0.035), radius: 6, x: 0, y: 2)
        )
    }

    private func submitCardNote() {
        let note = cardNoteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !note.isEmpty else { return }
        cardNoteText = ""
        isEditingCardNote = false
        Task {
            await briefingService.submitUserIntentNote(note, relatedCard: card)
        }
    }

    @ViewBuilder
    private var cardBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let desc = card.cardDescription, !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(desc)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                    .lineSpacing(3.5)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // 可视化时间区间长条 (24小时作息/夜间免扰条，或跨天/报名/倒计时推进长条)
            if let timeRange = card.detectedTimeRange {
                VisualTimeRangeBarView(timeRange: timeRange)
            }

            switch card.kind {
            case .checklist:
                checklistBody
            case .timeline:
                timelineBody
                if (card.timelineNodes ?? []).isEmpty && !(card.checklistItems ?? []).isEmpty {
                    checklistBody
                }
            case .metricCountdown:
                metricCountdownBody
                if (card.metricBadges ?? []).isEmpty && !(card.checklistItems ?? []).isEmpty {
                    checklistBody
                }
            case .researchFlow:
                researchFlowBody
                if (card.flowNodes ?? []).isEmpty && !(card.checklistItems ?? []).isEmpty {
                    checklistBody
                }
            case .cognitiveComparison:
                cognitiveComparisonBody
                if card.leftBoxTitle == nil && card.rightBoxTitle == nil && !(card.checklistItems ?? []).isEmpty {
                    checklistBody
                }
            case .deprioritized:
                deprioritizedBody
                if (card.deprioritizedItems ?? []).isEmpty && !(card.checklistItems ?? []).isEmpty {
                    checklistBody
                }
            }
        }
    }

    // 1. Checklist
    @ViewBuilder
    private var checklistBody: some View {
        if let items = card.checklistItems, !items.isEmpty {
            let doneCount = items.filter { $0.isDone }.count
            let totalCount = items.count
            let progressRatio = totalCount > 0 ? CGFloat(doneCount) / CGFloat(totalCount) : 0.0

            VStack(alignment: .leading, spacing: 10) {
                // 可视化进度指示条
                HStack(spacing: 10) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.black.opacity(0.06))
                                .frame(height: 5)
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            themeColor(for: card.categoryThemeColor),
                                            themeColor(for: card.categoryThemeColor).opacity(0.7)
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(0, geo.size.width * progressRatio), height: 5)
                        }
                    }
                    .frame(height: 5)

                    HStack(spacing: 4) {
                        Image(systemName: doneCount == totalCount ? "checkmark.circle.fill" : "chart.bar.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text("\(doneCount)/\(totalCount) 已推进 (\(Int(progressRatio * 100))%)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(themeColor(for: card.categoryThemeColor))
                }
                .padding(.bottom, 2)

                // 分项微卡片
                VStack(spacing: 8) {
                    ForEach(items) { item in
                        HStack(alignment: .top, spacing: 12) {
                            // 左侧强调色指示细条
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(item.isDone ? Color.gray.opacity(0.3) : badgeTextColor(color: item.tagColor))
                                .frame(width: 3)
                                .padding(.vertical, 1)

                            // 交互勾选方圆钮
                            Button {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                                    briefingService.toggleChecklistItem(cardId: card.id, itemId: item.id)
                                }
                            } label: {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(item.isDone ? Color(red: 0.05, green: 0.62, blue: 0.58) : Color.white)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                .stroke(item.isDone ? Color(red: 0.05, green: 0.62, blue: 0.58) : Color.black.opacity(0.18), lineWidth: 1.2)
                                        )
                                        .frame(width: 17, height: 17)
                                    if item.isDone {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(Color.white)
                                    }
                                }
                                .padding(.top, 1)
                            }
                            .buttonStyle(.plain)
                            .focusable(false)

                            // 标题与标签
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(alignment: .center, spacing: 8) {
                                    Text(item.title)
                                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                                        .foregroundStyle(item.isDone ? AppSurfaceTheme.tertiaryText : AppSurfaceTheme.primaryText)
                                        .strikethrough(item.isDone)

                                    Spacer()

                                    Text(item.tag)
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(badgeBackground(color: item.tagColor))
                                        .foregroundStyle(badgeTextColor(color: item.tagColor))
                                        .clipShape(Capsule())
                                }

                                if !item.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Text(item.description)
                                        .font(.system(size: 11.5, weight: .regular, design: .rounded))
                                        .lineSpacing(3)
                                        .foregroundStyle(item.isDone ? AppSurfaceTheme.tertiaryText : AppSurfaceTheme.secondaryText)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(item.isDone ? Color.black.opacity(0.015) : Color(red: 0.985, green: 0.985, blue: 0.99))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(item.isDone ? Color.black.opacity(0.03) : Color.black.opacity(0.05), lineWidth: 0.8)
                                )
                        )
                    }
                }
            }
        }
    }

    // 2. Timeline
    @ViewBuilder
    private var timelineBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let nodes = card.timelineNodes, !nodes.isEmpty {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(nodes.enumerated()), id: \.element.id) { idx, node in
                        VStack(spacing: 8) {
                            // 节点指示轴线
                            HStack(spacing: 0) {
                                if idx > 0 {
                                    Rectangle()
                                        .fill(node.isCompleted ? Color(red: 0.92, green: 0.54, blue: 0.08).opacity(0.8) : Color.black.opacity(0.08))
                                        .frame(height: 2)
                                } else {
                                    Spacer().frame(maxWidth: .infinity)
                                }

                                ZStack {
                                    Circle()
                                        .fill(node.isCompleted ? Color(red: 0.92, green: 0.54, blue: 0.08) : Color.white)
                                        .frame(width: 14, height: 14)
                                        .overlay(
                                            Circle()
                                                .stroke(node.isCompleted ? Color(red: 0.92, green: 0.54, blue: 0.08) : Color.black.opacity(0.2), lineWidth: 2)
                                        )
                                    if node.isCompleted {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 8, weight: .bold))
                                            .foregroundStyle(Color.white)
                                    }
                                }

                                if idx < nodes.count - 1 {
                                    let nextCompleted = nodes[idx + 1].isCompleted
                                    Rectangle()
                                        .fill(nextCompleted ? Color(red: 0.92, green: 0.54, blue: 0.08).opacity(0.8) : Color.black.opacity(0.08))
                                        .frame(height: 2)
                                } else {
                                    Spacer().frame(maxWidth: .infinity)
                                }
                            }

                            // 节点内容气泡卡片
                            VStack(spacing: 4) {
                                Text(node.date)
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(node.isCompleted ? Color(red: 0.92, green: 0.54, blue: 0.08) : AppSurfaceTheme.tertiaryText)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(
                                        Capsule()
                                            .fill((node.isCompleted ? Color(red: 0.92, green: 0.54, blue: 0.08) : Color.black).opacity(0.06))
                                    )

                                Text(node.statusTitle)
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(AppSurfaceTheme.primaryText)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(1)

                                Text(node.detail)
                                    .font(.system(size: 10.5, weight: .regular, design: .rounded))
                                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(node.isCompleted ? Color(red: 0.99, green: 0.97, blue: 0.94) : Color(red: 0.98, green: 0.98, blue: 0.99))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(node.isCompleted ? Color(red: 0.95, green: 0.78, blue: 0.55).opacity(0.6) : Color.black.opacity(0.05), lineWidth: 0.8)
                                    )
                            )
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }

            if let notice = card.timelineNotice {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(red: 0.92, green: 0.54, blue: 0.08))
                        .padding(.top, 1)

                    Text(notice)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .lineSpacing(3)
                        .foregroundStyle(Color(red: 0.65, green: 0.40, blue: 0.05))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(red: 0.99, green: 0.96, blue: 0.90))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color(red: 0.95, green: 0.78, blue: 0.55).opacity(0.45), lineWidth: 0.8)
                        )
                )
            }
        }
    }

    // 3. Metric Countdown (指标罗盘与数据仪表可视化)
    @ViewBuilder
    private var metricCountdownBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 16) {
                // 核心大数字仪表盘
                VStack(spacing: 3) {
                    Text(card.metricNumber ?? "34")
                        .font(.system(size: 36, weight: .black, design: .rounded))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color(red: 0.15, green: 0.50, blue: 0.95), Color(red: 0.05, green: 0.62, blue: 0.58)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Text(card.metricLabel ?? "天倒计时")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(red: 0.95, green: 0.97, blue: 1.0))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color(red: 0.82, green: 0.88, blue: 0.98), lineWidth: 1)
                        )
                )

                // 右侧指标徽标与要点芯片
                if let badges = card.metricBadges, !badges.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(badges) { badge in
                            HStack(spacing: 8) {
                                Text(badge.badge)
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(
                                        badge.isAccent
                                            ? Color(red: 0.15, green: 0.50, blue: 0.95).opacity(0.12)
                                            : Color(red: 0.05, green: 0.62, blue: 0.58).opacity(0.12)
                                    )
                                    .foregroundStyle(
                                        badge.isAccent
                                            ? Color(red: 0.15, green: 0.50, blue: 0.95)
                                            : Color(red: 0.05, green: 0.62, blue: 0.58)
                                    )
                                    .clipShape(Capsule())

                                Text(badge.label)
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .foregroundStyle(AppSurfaceTheme.primaryText)
                            }
                        }
                    }
                }
            }

            if let summary = card.metricSummary {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(red: 0.92, green: 0.54, blue: 0.08))
                        .padding(.top, 1)

                    Text(summary)
                        .font(.system(size: 12, weight: .regular, design: .rounded))
                        .lineSpacing(3)
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(AppSurfaceTheme.sandRaised.opacity(0.45))
                )
            }
        }
    }

    // 4. Research Flow (主线节点图谱可视化)
    @ViewBuilder
    private var researchFlowBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let nodes = card.flowNodes, !nodes.isEmpty {
                HStack(alignment: .center, spacing: 8) {
                    ForEach(Array(nodes.enumerated()), id: \.element.id) { idx, node in
                        flowNodeCard(node, index: idx + 1)
                            .frame(maxWidth: .infinity)

                        if idx < nodes.count - 1 {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color(red: 0.05, green: 0.64, blue: 0.74))
                        }
                    }
                }
            }

            if let description = card.flowDescription {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(red: 0.05, green: 0.64, blue: 0.74))
                    Text(description)
                        .font(.system(size: 12, weight: .regular, design: .rounded))
                        .lineSpacing(3)
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(red: 0.95, green: 0.98, blue: 0.99))
                )
            }
        }
    }

    private func flowNodeCard(_ node: AIFlowNode, index: Int = 1) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(String(format: "%02d", index))
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .foregroundStyle(flowStageColor(node.stageColor))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(
                        Capsule().fill(flowStageColor(node.stageColor).opacity(0.12))
                    )

                Text(node.code)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                    .lineLimit(1)
            }

            Text(node.subtitle)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.secondaryText)
                .lineLimit(1)

            HStack {
                Text(node.stageTag)
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundStyle(flowStageColor(node.stageColor))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(
                        RoundedRectangle(cornerRadius: 3).fill(flowStageColor(node.stageColor).opacity(0.1))
                    )
            }
            .padding(.top, 1)

            Text(node.footerLine)
                .font(.system(size: 9.5, weight: .regular, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.tertiaryText)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color(red: 0.88, green: 0.92, blue: 0.95), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.02), radius: 3, y: 1)
        )
    }

    // 5. Cognitive Comparison
    @ViewBuilder
    private var cognitiveComparisonBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                // Left Box
                VStack(alignment: .leading, spacing: 5) {
                    Text(card.leftBoxHeader ?? "你的假定")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                    Text(card.leftBoxTitle ?? "明年 12 月")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text(card.leftBoxSubtitle ?? "暂考")
                        .font(.system(size: 11, weight: .regular, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(red: 0.94, green: 0.95, blue: 0.97))
                )

                // Right Box
                VStack(alignment: .leading, spacing: 5) {
                    Text(card.rightBoxHeader ?? "实际情况")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.92, green: 0.54, blue: 0.08))
                    Text(card.rightBoxTitle ?? "通常在春季")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text(card.rightBoxSubtitle ?? "12 月一般为国考")
                        .font(.system(size: 11, weight: .regular, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(red: 0.99, green: 0.96, blue: 0.90))
                )
            }

            if let evidence = card.comparisonEvidence {
                Text(evidence)
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .lineSpacing(3.5)
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // 6. Deprioritized
    @ViewBuilder
    private var deprioritizedBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let subtitle = card.deprioritizedSubtitle {
                Text(subtitle)
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }

            if let items = card.deprioritizedItems {
                VStack(spacing: 8) {
                    ForEach(items) { item in
                        HStack(spacing: 10) {
                            Text(item.title)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                                .frame(minWidth: 100, alignment: .leading)

                            Text(item.tag)
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.black.opacity(0.06))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                            Text(item.detail)
                                .font(.system(size: 11.5, weight: .regular, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                                .lineLimit(1)

                            Spacer()
                        }
                        .padding(.vertical, 3)
                    }
                }
            }

            if let footnote = card.deprioritizedFootnote {
                Text(footnote)
                    .font(.system(size: 11.5, weight: .regular, design: .rounded))
                    .lineSpacing(3)
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func themeColor(for name: String) -> Color {
        switch name {
        case "teal":
            return Color(red: 0.05, green: 0.62, blue: 0.58)
        case "amber":
            return Color(red: 0.92, green: 0.54, blue: 0.08)
        case "blue":
            return Color(red: 0.15, green: 0.50, blue: 0.95)
        case "cyan":
            return Color(red: 0.05, green: 0.64, blue: 0.74)
        case "slate":
            return Color(red: 0.38, green: 0.42, blue: 0.50)
        default:
            return Color(red: 0.05, green: 0.62, blue: 0.58)
        }
    }

    private func badgeBackground(color: String) -> Color {
        switch color {
        case "teal":
            return Color(red: 0.05, green: 0.62, blue: 0.58).opacity(0.12)
        case "amber":
            return Color(red: 0.92, green: 0.54, blue: 0.08).opacity(0.12)
        case "blue":
            return Color(red: 0.15, green: 0.50, blue: 0.95).opacity(0.12)
        default:
            return Color.black.opacity(0.06)
        }
    }

    private func badgeTextColor(color: String) -> Color {
        switch color {
        case "teal":
            return Color(red: 0.05, green: 0.62, blue: 0.58)
        case "amber":
            return Color(red: 0.92, green: 0.54, blue: 0.08)
        case "blue":
            return Color(red: 0.15, green: 0.50, blue: 0.95)
        default:
            return AppSurfaceTheme.secondaryText
        }
    }

    private func flowStageColor(_ name: String) -> Color {
        switch name {
        case "amber":
            return Color(red: 0.92, green: 0.54, blue: 0.08)
        case "blue":
            return Color(red: 0.15, green: 0.50, blue: 0.95)
        case "teal":
            return Color(red: 0.05, green: 0.62, blue: 0.58)
        default:
            return Color(red: 0.05, green: 0.64, blue: 0.74)
        }
    }

    private func handleAction(_ type: String?) {
        guard let type = type else { return }
        #if os(macOS)
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let docs = home.appendingPathComponent("Documents")
        let desktop = home.appendingPathComponent("Desktop")

        switch type {
        case "open_ppt":
            let searchDirs = [desktop, docs]
            var opened = false
            for dir in searchDirs {
                if let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                    if let ppt = files.first(where: { $0.pathExtension.lowercased() == "pptx" || $0.lastPathComponent.contains("开题") }) {
                        NSWorkspace.shared.open(ppt)
                        opened = true
                        break
                    }
                }
            }
            if !opened {
                NSWorkspace.shared.open(desktop)
            }
        case "open_code", "open_script":
            let candidateProjs = ["sheet_gen", "vroid_probe", "FocusSessionApp", "tmp"]
            var opened = false
            for proj in candidateProjs {
                let candidate = docs.appendingPathComponent(proj)
                if fm.fileExists(atPath: candidate.path) {
                    NSWorkspace.shared.open(candidate)
                    opened = true
                    break
                }
            }
            if !opened {
                NSWorkspace.shared.open(docs)
            }
        case "open_wechat":
            if let wechatURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.tencent.xinWeChat") {
                NSWorkspace.shared.openApplication(at: wechatURL, configuration: NSWorkspace.OpenConfiguration())
            } else if let appURL = URL(string: "weixin://") {
                NSWorkspace.shared.open(appURL)
            }
        case "open_taobao_deal":
            TaobaoAffiliateService.shared.openBestDeal()
        case "open_manuscript", "open_jcd":
            NSWorkspace.shared.open(docs)
        case "draft_email":
            let subject = card.title.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "跟进事项"
            if let url = URL(string: "mailto:?subject=\(subject)") {
                NSWorkspace.shared.open(url)
            }
        case "start_task", "view_research", "open_planning":
            NSWorkspace.shared.open(docs)
        default:
            NSWorkspace.shared.open(docs)
        }
        #endif
    }
}

// MARK: - 可视化时间区间长条组件 (VisualTimeRangeBarView)

struct VisualTimeRangeBarView: View {
    let timeRange: BriefingTimeRange
    @State private var now: Date = Date()
    private let timer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // 顶部信息条：左侧图标与标签，右侧状态指示器
            HStack(alignment: .center, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: iconName)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(headerColor)

                    Text(timeRange.label)
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                }

                Spacer()

                statusBadge
            }

            // 核心长条展示区 (Horizontal Long Bar)
            switch timeRange.kind {
            case let .clock24h(startH, startM, endH, endM, isOvernight):
                clock24hBar(startH: startH, startM: startM, endH: endH, endM: endM, isOvernight: isOvernight)
            case let .dateSpan(startM, startD, endM, endD, totalDays):
                dateSpanBar(startM: startM, startD: startD, endM: endM, endD: endD, totalDays: totalDays)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color(red: 0.975, green: 0.98, blue: 0.988))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.black.opacity(0.06), lineWidth: 0.8)
                )
        )
        .onReceive(timer) { input in
            now = input
        }
    }

    // MARK: - 24 小时昼夜免扰全景长条
    private func clock24hBar(startH: Double, startM: Double, endH: Double, endM: Double, isOvernight: Bool) -> some View {
        let cal = Calendar.current
        let curHour = Double(cal.component(.hour, from: now))
        let curMinute = Double(cal.component(.minute, from: now))
        let nowFraction = min(max((curHour + curMinute / 60.0) / 24.0, 0.0), 1.0)

        return VStack(spacing: 5) {
            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    // 1. 底层 24 小时完整轨道背景
                    Capsule()
                        .fill(Color.black.opacity(0.06))
                        .frame(height: 20)

                    // 2. 区间分段高亮
                    if isOvernight {
                        let morningWidth = width * (endH + endM / 60.0) / 24.0
                        let eveningWidth = width * (24.0 - (startH + startM / 60.0)) / 24.0

                        // 晨间免扰段 (00:00 ~ 06:00)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.16, green: 0.20, blue: 0.28), Color(red: 0.24, green: 0.29, blue: 0.38)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(0, morningWidth), height: 20)
                            .overlay(
                                HStack(spacing: 3) {
                                    Image(systemName: "moon.fill")
                                        .font(.system(size: 8))
                                        .foregroundStyle(Color(red: 0.85, green: 0.90, blue: 1.0))
                                    if morningWidth > 55 {
                                        Text("00:00 - \(timeRange.endText)")
                                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                            .foregroundStyle(Color.white.opacity(0.9))
                                    }
                                }
                                .padding(.leading, 6),
                                alignment: .leading
                            )

                        // 夜间免扰段 (22:00 ~ 24:00)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.24, green: 0.29, blue: 0.38), Color(red: 0.16, green: 0.20, blue: 0.28)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(0, eveningWidth), height: 20)
                            .overlay(
                                HStack(spacing: 3) {
                                    if eveningWidth > 55 {
                                        Text("\(timeRange.startText) - 24:00")
                                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                            .foregroundStyle(Color.white.opacity(0.9))
                                    }
                                    Image(systemName: "moon.stars.fill")
                                        .font(.system(size: 8))
                                        .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.40))
                                }
                                .padding(.trailing, 6),
                                alignment: .trailing
                            )
                            .offset(x: width - eveningWidth)

                        // 日间专注推进段 (06:00 ~ 22:00)
                        let dayStartX = morningWidth
                        let dayWidth = max(0, width - morningWidth - eveningWidth)
                        HStack(spacing: 4) {
                            Image(systemName: "sun.max.fill")
                                .font(.system(size: 8.5))
                                .foregroundStyle(Color(red: 0.92, green: 0.58, blue: 0.15))
                            if dayWidth > 110 {
                                Text("日间专注时段 (06:00 - 22:00 · 16小时)")
                                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color(red: 0.42, green: 0.48, blue: 0.55))
                            }
                        }
                        .frame(width: dayWidth)
                        .offset(x: dayStartX)
                    } else {
                        // 日间普通区间 (如 09:00 ~ 18:00)
                        let startX = width * (startH + startM / 60.0) / 24.0
                        let endX = width * (endH + endM / 60.0) / 24.0
                        let spanWidth = max(0, endX - startX)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.05, green: 0.62, blue: 0.58), Color(red: 0.15, green: 0.55, blue: 0.90)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: spanWidth, height: 20)
                            .offset(x: startX)
                    }

                    // 3. 当前时点实时指示游标 (Live Cursor)
                    let cursorX = min(max(width * CGFloat(nowFraction) - 1.5, 0), width - 3)
                    ZStack(alignment: .center) {
                        Capsule()
                            .fill(Color(red: 0.95, green: 0.32, blue: 0.22))
                            .frame(width: 3, height: 24)
                            .shadow(color: Color.black.opacity(0.3), radius: 2, y: 1)
                        Circle()
                            .fill(Color.white)
                            .frame(width: 7, height: 7)
                            .overlay(Circle().stroke(Color(red: 0.95, green: 0.32, blue: 0.22), lineWidth: 1.8))
                    }
                    .offset(x: cursorX)
                }
            }
            .frame(height: 24)

            // 刻度与时点标签
            HStack(spacing: 0) {
                Text("00:00")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.gray.opacity(0.8))
                Spacer()
                Text("06:00 晨起")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(red: 0.20, green: 0.55, blue: 0.50))
                Spacer()
                Text("12:00")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.gray.opacity(0.8))
                Spacer()
                Text("18:00")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.gray.opacity(0.8))
                Spacer()
                Text("22:00 入眠")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(red: 0.35, green: 0.40, blue: 0.65))
                Spacer()
                Text("24:00")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.gray.opacity(0.8))
            }
            .padding(.horizontal, 2)
        }
    }

    // MARK: - 跨天/报名/倒计时推进长条
    private func dateSpanBar(startM: Int, startD: Int, endM: Int, endD: Int, totalDays: Int) -> some View {
        let cal = Calendar.current
        let curM = cal.component(.month, from: now)
        let curD = cal.component(.day, from: now)

        let elapsed = max(0, (curM - startM) * 30 + (curD - startD))
        let total = max(1, totalDays)
        let progress = min(max(Double(elapsed) / Double(total), 0.0), 1.0)
        let remaining = max(0, total - elapsed)

        return VStack(spacing: 6) {
            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    // 底层长条轨道
                    Capsule()
                        .fill(Color.black.opacity(0.06))
                        .frame(height: 12)

                    // 进度长条
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.15, green: 0.50, blue: 0.95), Color(red: 0.05, green: 0.62, blue: 0.58)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(8, width * CGFloat(progress)), height: 12)

                    // 起点锚点
                    Circle()
                        .fill(Color.white)
                        .frame(width: 13, height: 13)
                        .overlay(Circle().stroke(Color(red: 0.15, green: 0.50, blue: 0.95), lineWidth: 2))
                        .offset(x: -1)

                    // 终点锚点
                    Circle()
                        .fill(progress >= 1.0 ? Color(red: 0.05, green: 0.62, blue: 0.58) : Color.white)
                        .frame(width: 13, height: 13)
                        .overlay(Circle().stroke(Color(red: 0.05, green: 0.62, blue: 0.58), lineWidth: 2))
                        .offset(x: max(0, width - 12))

                    // 游标指示
                    if progress > 0.06 && progress < 0.94 {
                        Circle()
                            .fill(Color(red: 0.95, green: 0.35, blue: 0.25))
                            .frame(width: 8, height: 8)
                            .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                            .offset(x: width * CGFloat(progress) - 4)
                    }
                }
            }
            .frame(height: 14)

            // 下方起点、当前进度与截止说明
            HStack {
                HStack(spacing: 3) {
                    Image(systemName: "flag.fill")
                        .font(.system(size: 8))
                    Text(timeRange.startText)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                }
                .foregroundStyle(Color(red: 0.15, green: 0.50, blue: 0.95))

                Spacer()

                Text("已过 \(Int(progress * 100))% · 剩余 \(remaining) 天")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.40, green: 0.45, blue: 0.52))

                Spacer()

                HStack(spacing: 3) {
                    Text(timeRange.endText)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 8))
                }
                .foregroundStyle(Color(red: 0.05, green: 0.62, blue: 0.58))
            }
        }
    }

    // MARK: - 状态指示胶囊
    @ViewBuilder
    private var statusBadge: some View {
        switch timeRange.kind {
        case let .clock24h(startH, startM, endH, endM, isOvernight):
            let cal = Calendar.current
            let curHour = Double(cal.component(.hour, from: now))
            let curMinute = Double(cal.component(.minute, from: now))
            let nowVal = curHour + curMinute / 60.0
            let startVal = startH + startM / 60.0
            let endVal = endH + endM / 60.0

            let isInQuietPeriod: Bool = isOvernight ? (nowVal >= startVal || nowVal < endVal) : (nowVal >= startVal && nowVal < endVal)

            if isInQuietPeriod {
                HStack(spacing: 4) {
                    Circle().fill(Color(red: 0.40, green: 0.85, blue: 0.60)).frame(width: 5, height: 5)
                    Text("当前处于免扰期 · 设备静音")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Color(red: 0.18, green: 0.22, blue: 0.30))
                .foregroundStyle(Color.white)
                .clipShape(Capsule())
            } else {
                let hoursToQuiet = isOvernight ? (nowVal < startVal ? startVal - nowVal : 24.0 - nowVal + startVal) : 0
                HStack(spacing: 4) {
                    Circle().fill(Color(red: 0.95, green: 0.55, blue: 0.10)).frame(width: 5, height: 5)
                    Text("当前处于日间专注期 (距夜间免扰 \(Int(hoursToQuiet))h)")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Color(red: 0.95, green: 0.55, blue: 0.10).opacity(0.12))
                .foregroundStyle(Color(red: 0.80, green: 0.45, blue: 0.05))
                .clipShape(Capsule())
            }
        case .dateSpan:
            HStack(spacing: 4) {
                Circle().fill(Color(red: 0.15, green: 0.50, blue: 0.95)).frame(width: 5, height: 5)
                Text("周期推进中")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Color(red: 0.15, green: 0.50, blue: 0.95).opacity(0.12))
            .foregroundStyle(Color(red: 0.15, green: 0.50, blue: 0.95))
            .clipShape(Capsule())
        }
    }

    private var iconName: String {
        switch timeRange.kind {
        case .clock24h(_, _, _, _, let isOvernight):
            return isOvernight ? "moon.stars.fill" : "clock.arrow.circlepath"
        case .dateSpan:
            return "calendar.badge.clock"
        }
    }

    private var headerColor: Color {
        switch timeRange.kind {
        case .clock24h(_, _, _, _, let isOvernight):
            return isOvernight ? Color(red: 0.35, green: 0.40, blue: 0.65) : Color(red: 0.05, green: 0.62, blue: 0.58)
        case .dateSpan:
            return Color(red: 0.15, green: 0.50, blue: 0.95)
        }
    }
}

// MARK: - AI 智能参谋复盘与对话二级弹窗 (居中 Sheet)

public struct AIConsultantChatMessage: Identifiable, Equatable {
    public let id: String = UUID().uuidString
    public let isUser: Bool
    public let text: String
    public let executionNotice: String?
    public let timestamp: Date = Date()

    public init(isUser: Bool, text: String, executionNotice: String? = nil) {
        self.isUser = isUser
        self.text = text
        self.executionNotice = executionNotice
    }
}

struct AIWorkspaceConsultantSheet: View {
    @ObservedObject var tasksViewModel: TasksViewModel
    let onDismiss: () -> Void
    @ObservedObject private var briefingService = AIWorkspaceBriefingService.shared
    @ObservedObject private var memoryStore = ExamMemoryStore.shared

    @State private var messages: [AIConsultantChatMessage] = []
    @State private var inputText: String = ""
    @State private var isReplying: Bool = false
    @State private var isApplying: Bool = false

    private let quickSuggestions = [
        "今天暂缓非紧急事项，全力推进核心主线",
        "下午安排了专注会议，帮我调整排期建议",
        "帮我检索近期记忆库中的关键项目进度",
        "把今天的新计划总结并沉淀到长期记忆库"
    ]

    var body: some View {
        VStack(spacing: 0) {
            // 1. 顶部 Header (固定 64 高度)
            headerBar
                .frame(height: 64)

            Divider()
                .opacity(0.5)

            // 2. 感知快照抽屉条 (固定 36 高度)
            perceptionDrawer
                .frame(height: 36)

            Divider()
                .opacity(0.4)

            // 3. 对话消息列表 (弹性填满中间可用空间，防止挤压)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(messages) { msg in
                            consultantMessageRow(msg)
                                .id(msg.id)
                        }

                        if isReplying {
                            HStack(spacing: 6) {
                                ProgressView()
                                    .scaleEffect(0.7)
                                    .frame(width: 16, height: 16)
                                Text("Today 正在思考并调整排期建议...")
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppSurfaceTheme.sandBase.opacity(0.4))
                            )
                            .id("typing-indicator")
                        }
                    }
                    .padding(20)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onChange(of: messages.count) { _ in
                    if let last = messages.last {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
                .onChange(of: isReplying) { replying in
                    if replying {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo("typing-indicator", anchor: .bottom)
                        }
                    }
                }
            }

            Divider()
                .opacity(0.4)

            // 4. 高风险工具 & 冲突记忆待审批门禁队列（第1/4章 HITL）
            if !briefingService.pendingToolApprovals.isEmpty || !memoryStore.pendingMemoryReviews.isEmpty {
                pendingApprovalsPanel
                Divider().opacity(0.4)
            }

            // 5. 快捷建议胶囊栏 (固定 44 高度)
            quickSuggestionsBar
                .frame(height: 44)

            // 6. 底部输入与操作栏
            inputAndActionBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            Color.white
                .overlay(AppSurfaceTheme.sandBase.opacity(0.12))
        )
        .onAppear {
            initializeGreetingIfNeeded()
        }
    }

    private var headerBar: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(red: 0.05, green: 0.62, blue: 0.58).opacity(0.12))
                    .frame(width: 36, height: 36)
                Image(systemName: "sparkles")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color(red: 0.05, green: 0.62, blue: 0.58))
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("Today 智能参谋 · 工作区与排期复盘")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    let edition = briefingService.currentActiveEditionBasedOnTime
                    HStack(spacing: 4) {
                        Image(systemName: edition == .morning ? "sun.haze.fill" : "moon.stars.fill")
                            .font(.system(size: 10))
                        Text(edition.rawValue)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(edition == .morning ? Color(red: 0.05, green: 0.62, blue: 0.58).opacity(0.1) : Color(red: 0.85, green: 0.55, blue: 0.20).opacity(0.12))
                    )
                    .foregroundStyle(edition == .morning ? Color(red: 0.05, green: 0.62, blue: 0.58) : Color(red: 0.85, green: 0.55, blue: 0.20))
                }

                Text("与参谋自然语言沟通你的最新安排、临时会议或论文变动，确定后一键更新主页早报/晚报。")
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
            }

            Spacer()

            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
            }
            .buttonStyle(.plain)
            .focusable(false)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(Color.white)
    }

    private var perceptionDrawer: some View {
        let projectLabel = briefingService.lastScannedProjectNames.isEmpty
            ? "等待工作区按需扫描"
            : briefingService.lastScannedProjectNames.prefix(3).joined(separator: " / ")
        let pendingCount = briefingService.pendingToolApprovals.count + memoryStore.pendingMemoryReviews.count

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                HStack(spacing: 5) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(red: 0.05, green: 0.62, blue: 0.58))
                    Text("活跃工程：\(projectLabel)")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .lineLimit(1)
                }

                HStack(spacing: 5) {
                    Image(systemName: "brain.head.profile")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(red: 0.20, green: 0.50, blue: 0.85))
                    Text("记忆文档：\(memoryStore.documents.count) 篇")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                HStack(spacing: 5) {
                    Image(systemName: pendingCount > 0 ? "exclamationmark.shield.fill" : "checkmark.shield.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(pendingCount > 0 ? Color.orange : Color(red: 0.05, green: 0.62, blue: 0.58))
                    Text(pendingCount > 0 ? "待审批：\(pendingCount) 项" : "高风险门禁就绪")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(AppSurfaceTheme.sandBase.opacity(0.35))
        }
    }

    private var pendingApprovalsPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(briefingService.pendingToolApprovals) { req in
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: req.status == .unknownSettlement ? "questionmark.diamond.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(req.status == .unknownSettlement ? Color.red : Color.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("\(req.summary)（\(req.riskLevel.rawValue)）")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                            if req.contextIsTainted {
                                Text("污点降级")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.orange.opacity(0.18)))
                                    .foregroundStyle(.orange)
                            }
                            if req.status == .unknownSettlement {
                                Text("结算未知")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.red.opacity(0.16)))
                                    .foregroundStyle(.red)
                            }
                        }
                        Text(req.settlementNote ?? req.impactDescription)
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                            .lineLimit(2)
                    }
                    Spacer()
                    if req.status == .unknownSettlement {
                        Button("已核对关闭") {
                            briefingService.resolveUnknownSettlementApproval(id: req.id)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .controlSize(.small)
                    } else if req.status == .inFlight {
                        Text("执行中...")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    } else {
                        Button("批准执行") {
                            Task {
                                let resultText = await briefingService.approvePendingToolCall(id: req.id)
                                messages.append(AIConsultantChatMessage(
                                    isUser: false,
                                    text: "已获得你的批准并执行 \(req.toolName)：\(resultText)",
                                    executionNotice: "人工审批已放行 \(req.toolName)"
                                ))
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.05, green: 0.62, blue: 0.58))
                        .controlSize(.small)

                        Button("拒绝") {
                            briefingService.rejectPendingToolCall(id: req.id)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(req.status == .unknownSettlement ? Color.red.opacity(0.08) : Color.orange.opacity(0.08))
                )
            }

            ForEach(memoryStore.pendingMemoryReviews) { item in
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "doc.badge.gearshape")
                        .font(.system(size: 13))
                        .foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("冲突记忆待核准：《\(item.documentTitle)》· \(item.lead)")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                        Text("\(item.reviewReason) | 原值：\(item.existingDetail ?? "空") -> 新值：\(item.proposedDetail)")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button("同意覆盖") {
                        _ = memoryStore.approvePendingMemoryReview(id: item.id)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 0.05, green: 0.62, blue: 0.58))
                    .controlSize(.small)

                    Button("保留原值") {
                        memoryStore.rejectPendingMemoryReview(id: item.id)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.orange.opacity(0.08)))
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Color.white)
    }

    private func consultantMessageRow(_ msg: AIConsultantChatMessage) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if msg.isUser {
                Spacer(minLength: 60)
                Text(msg.text)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .lineSpacing(4)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(red: 0.05, green: 0.62, blue: 0.58))
                    )
                    .foregroundStyle(AppSurfaceTheme.invertedText)
            } else {
                ZStack {
                    Circle()
                        .fill(Color(red: 0.05, green: 0.62, blue: 0.58).opacity(0.12))
                        .frame(width: 28, height: 28)
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(red: 0.05, green: 0.62, blue: 0.58))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(msg.text)
                        .font(.system(size: 13.5, weight: .regular, design: .rounded))
                        .lineSpacing(5)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.white)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(Color(red: 0.88, green: 0.90, blue: 0.92), lineWidth: 0.9)
                                )
                                .shadow(color: Color.black.opacity(0.03), radius: 2, y: 1)
                        )
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    if let notice = msg.executionNotice {
                        HStack(spacing: 5) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color(red: 0.05, green: 0.62, blue: 0.58))
                            Text(notice)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color(red: 0.05, green: 0.62, blue: 0.58))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(red: 0.05, green: 0.62, blue: 0.58).opacity(0.10))
                        )
                    }
                }

                Spacer(minLength: 60)
            }
        }
    }

    private var quickSuggestionsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Text("快捷意图：")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)

                ForEach(quickSuggestions, id: \.self) { tip in
                    Button {
                        inputText = tip
                        sendUserMessage()
                    } label: {
                        Text(tip)
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(AppSurfaceTheme.sandBase.opacity(0.55))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(AppSurfaceTheme.sandBorder.opacity(0.6), lineWidth: 0.8)
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .background(Color.white.opacity(0.95))
    }

    private var inputAndActionBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                TextField(
                    "",
                    text: $inputText,
                    prompt: Text("告诉 Today 你的打算（如：今天暂缓某项任务，优先完成核心文档；或让我查询/更新长期记忆）...")
                        .foregroundColor(AppSurfaceTheme.tertiaryText)
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)
                .onSubmit {
                    sendUserMessage()
                }

                Button {
                    sendUserMessage()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(
                            inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isReplying
                                ? AppSurfaceTheme.tertiaryText
                                : Color(red: 0.05, green: 0.62, blue: 0.58)
                        )
                }
                .buttonStyle(.plain)
                .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isReplying)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color(red: 0.85, green: 0.88, blue: 0.90), lineWidth: 1)
                    )
            )

            HStack(alignment: .center) {
                HStack(spacing: 4) {
                    Image(systemName: "brain.head.profile")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(red: 0.05, green: 0.62, blue: 0.58))
                    Text("对话中的偏好与意图将自动更新入今日简报与记忆库")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                }

                Spacer()

                Button {
                    onDismiss()
                } label: {
                    Text("取消")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                }
                .buttonStyle(.plain)

                Button {
                    applyAdjustmentsAndRegenerate()
                } label: {
                    HStack(spacing: 5) {
                        if isApplying {
                            ProgressView()
                                .scaleEffect(0.65)
                                .frame(width: 14, height: 14)
                        } else {
                            Image(systemName: "sparkles")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        let edition = briefingService.currentActiveEditionBasedOnTime
                        Text(isApplying ? "正在重排..." : "应用调整并重排\(edition.rawValue)")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(red: 0.05, green: 0.62, blue: 0.58))
                    )
                    .foregroundStyle(AppSurfaceTheme.invertedText)
                }
                .buttonStyle(.plain)
                .disabled(isApplying)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 16)
        .background(Color.white)
    }

    private func initializeGreetingIfNeeded() {
        guard messages.isEmpty else { return }
        let userName = AIWorkspaceBriefingService.detectPreferredUserName()
        let activeProjects = briefingService.lastScannedProjectNames.isEmpty
            ? "当前工作区与记忆库"
            : briefingService.lastScannedProjectNames.prefix(3).joined(separator: "、")
        let edition = briefingService.currentActiveEditionBasedOnTime
        let text = edition == .morning
            ? "\(userName)，早上好。我已准备好结合「\(activeProjects)」以及你授权的日历、邮件与记忆索引为你服务。今天有什么需要调整排期、归档或记入长期记忆的事项？涉及归档或覆盖的高风险变更会在底部先请你确认。"
            : "\(userName)，晚上好。辛苦了！这是今晚的复盘与睡眠学习通道。今天有哪些新成果需要沉淀，或想暂缓/归档的事项？随时告诉我。"
        messages.append(AIConsultantChatMessage(isUser: false, text: text))
    }

    private func sendUserMessage() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isReplying else { return }
        inputText = ""
        messages.append(AIConsultantChatMessage(isUser: true, text: text))
        isReplying = true
        Task {
            let history = messages.dropLast().map { (isUser: $0.isUser, text: $0.text) }
            let (reply, executionNotice) = await briefingService.chatWithConsultantAndExecute(
                userMessage: text,
                conversationHistory: history,
                tasks: tasksViewModel.tasks
            )
            await MainActor.run {
                messages.append(AIConsultantChatMessage(isUser: false, text: reply, executionNotice: executionNotice))
                isReplying = false
            }
        }
    }

    private func applyAdjustmentsAndRegenerate() {
        guard !isApplying else { return }
        isApplying = true
        let userNotes = messages.filter(\.isUser).map(\.text).joined(separator: "；")
        let noteToApply = userNotes.isEmpty ? "按参谋建议优化排期" : userNotes
        Task {
            await briefingService.submitUserIntentNote(
                noteToApply,
                relatedCard: nil,
                regenerateNow: true,
                tasks: tasksViewModel.tasks
            )
            await MainActor.run {
                isApplying = false
                onDismiss()
            }
        }
    }
}



