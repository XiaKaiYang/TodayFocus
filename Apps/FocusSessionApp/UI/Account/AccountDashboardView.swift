import AuthenticationServices
import FocusSessionCore
import SwiftUI

private enum AuthTab: String, CaseIterable, Identifiable {
    case signIn = "登录"
    case signUp = "注册"

    var id: String { rawValue }
}

struct AccountDashboardView: View {
    @ObservedObject var viewModel: AccountViewModel
    var tasksViewModel: TasksViewModel? = nil
    var analyticsViewModel: AnalyticsViewModel? = nil
    @StateObject private var fallbackAnalyticsViewModel = AnalyticsViewModel()
    @StateObject private var fallbackTasksViewModel = TasksViewModel()

    private var effectiveAnalyticsViewModel: AnalyticsViewModel {
        analyticsViewModel ?? fallbackAnalyticsViewModel
    }

    private var effectiveTasksViewModel: TasksViewModel {
        tasksViewModel ?? fallbackTasksViewModel
    }
    @State private var authTab: AuthTab = .signIn
    @State private var email = ""
    @State private var password = ""
    @State private var displayName = ""
    @State private var bioDraft = ""
    @State private var isEditingBio = false
    @State private var isSavingBio = false
    @State private var bioMessage: String?
    @State private var showAvatarPicker = false
    @State private var isEditingDisplayName = false
    @State private var displayNameDraft = ""

    var body: some View {
        ZStack {
            AppCanvasBackground()
            contentView
        }
        .onAppear {
            syncBioDraft()
            effectiveAnalyticsViewModel.load()
            effectiveTasksViewModel.load()
        }
        .onChange(of: viewModel.currentProfile?.bio) { _, _ in
            syncBioDraft()
        }
        .sheet(isPresented: $showAvatarPicker) {
            if let profile = viewModel.currentProfile {
                AvatarPickerSheet(
                    isPresented: $showAvatarPicker,
                    currentAvatar: profile.avatar
                ) { newAvatar in
                    Task {
                        try? await viewModel.updateAvatar(newAvatar)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var contentView: some View {
        switch viewModel.state {
        case .signedOut:
            signedOutView

        case .signingIn:
            VStack(spacing: 16) {
                ProgressView()
                    .controlSize(.regular)
                Text("正在验证登录…")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
            }

        case .profileLoading(let identity):
            VStack(spacing: 16) {
                ProgressView()
                    .controlSize(.regular)
                Text("正在加载 \(identity.displayName) 的资料…")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
            }

        case .ready(_, let profile):
            profileCard(profile)

        case .error(let message):
            errorView(message)
        }
    }

    private var signedOutView: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 8) {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 40, weight: .medium))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)

                    Text("TodayFocus 账户")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Text("连接云端账号，同步个人资料与专注战绩。")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                .padding(.top, 12)

                VStack(spacing: 20) {
                    HStack(spacing: 6) {
                        ForEach(AuthTab.allCases) { tab in
                            let isSelected = authTab == tab
                            Button {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    authTab = tab
                                }
                            } label: {
                                Text(tab.rawValue)
                                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium, design: .rounded))
                                    .foregroundStyle(isSelected ? AppSurfaceTheme.primaryText : AppSurfaceTheme.secondaryText)
                                    .padding(.horizontal, 22)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(isSelected ? Color.white.opacity(0.9) : Color.clear)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(isSelected ? AppSurfaceTheme.outline.opacity(0.6) : Color.clear, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(4)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.black.opacity(0.05))
                    )

                    VStack(alignment: .leading, spacing: 12) {
                        if authTab == .signUp {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("昵称（可选）")
                                    .font(.system(size: 13, weight: .medium, design: .rounded))
                                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                                TextField("输入您的显示昵称", text: $displayName)
                                    .textFieldStyle(.roundedBorder)
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("邮箱地址")
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)

                            TextField("name@example.com", text: $email)
                                .textFieldStyle(.roundedBorder)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("密码")
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)

                            SecureField("至少 6 位密码", text: $password)
                                .textFieldStyle(.roundedBorder)
                        }
                    }

                    Button {
                        handleFormSubmit()
                    } label: {
                        Text(authTab == .signIn ? "登录" : "注册")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(NeumorphicPrimaryButtonStyle())
                    .disabled(email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)

                    HStack {
                        Rectangle()
                            .fill(AppSurfaceTheme.outline.opacity(0.6))
                            .frame(height: 1)
                        Text("或")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(AppSurfaceTheme.tertiaryText)
                        Rectangle()
                            .fill(AppSurfaceTheme.outline.opacity(0.6))
                            .frame(height: 1)
                    }

                    SignInWithAppleButton(.signIn) { request in
                        request.requestedScopes = [.fullName, .email]
                    } onCompletion: { _ in
                        viewModel.signInWithApple()
                    }
                    .signInWithAppleButtonStyle(.white)
                    .frame(height: 38)
                }
                .padding(28)
                .frame(maxWidth: 380)
                .background(AppCardSurface(style: .elevated, cornerRadius: 22))
            }
            .padding(32)
        }
    }

    private func handleFormSubmit() {
        if authTab == .signIn {
            viewModel.signIn(email: email, password: password)
        } else {
            viewModel.signUp(email: email, password: password, displayName: displayName)
        }
    }

    private func profileCard(_ profile: UserPublicProfileRecord) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .center, spacing: 16) {
                    Button {
                        showAvatarPicker = true
                    } label: {
                        ZStack(alignment: .bottomTrailing) {
                            AvatarDisplayView(avatarKey: profile.avatar, size: 68)
                                .shadow(color: Color.black.opacity(0.12), radius: 6, y: 3)

                            Circle()
                                .fill(AppSurfaceTheme.deepTeal)
                                .frame(width: 22, height: 22)
                                .overlay(
                                    Image(systemName: "pencil")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(AppSurfaceTheme.invertedText)
                                )
                                .offset(x: 2, y: 2)
                        }
                    }
                    .buttonStyle(.plain)
                    .help("点击更换头像")

                    VStack(alignment: .leading, spacing: 6) {
                        if isEditingDisplayName {
                            HStack(spacing: 8) {
                                TextField("输入新昵称", text: $displayNameDraft)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 20, weight: .bold, design: .rounded))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(AppSurfaceTheme.sandSunken)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .stroke(AppSurfaceTheme.deepTeal.opacity(0.6), lineWidth: 1)
                                            )
                                    )
                                    .frame(maxWidth: 220)
                                    .onSubmit {
                                        saveDisplayName()
                                    }

                                Button {
                                    saveDisplayName()
                                } label: {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 20))
                                        .foregroundStyle(AppSurfaceTheme.deepTeal)
                                }
                                .buttonStyle(.plain)
                                .help("保存昵称")

                                Button {
                                    isEditingDisplayName = false
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 20))
                                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                                }
                                .buttonStyle(.plain)
                                .help("取消")
                            }
                        } else {
                            HStack(spacing: 8) {
                                Text(profile.displayName)
                                    .font(.system(size: 28, weight: .bold, design: .rounded))
                                    .tencentVipGoldStyle()

                                Button {
                                    displayNameDraft = profile.displayName
                                    isEditingDisplayName = true
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                                }
                                .buttonStyle(.plain)
                                .help("点击修改昵称")
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                displayNameDraft = profile.displayName
                                isEditingDisplayName = true
                            }
                        }

                        // Inline Bio Editing Row
                        if isEditingBio {
                            HStack(spacing: 8) {
                                TextField("介绍一下你自己…", text: $bioDraft)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 13, weight: .medium, design: .rounded))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(AppSurfaceTheme.sandSunken)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .stroke(AppSurfaceTheme.deepTeal.opacity(0.6), lineWidth: 1)
                                            )
                                    )
                                    .frame(maxWidth: 280)
                                    .onSubmit {
                                        Task {
                                            await saveBio()
                                            isEditingBio = false
                                        }
                                    }

                                Button {
                                    Task {
                                        await saveBio()
                                        isEditingBio = false
                                    }
                                } label: {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 17))
                                        .foregroundStyle(AppSurfaceTheme.deepTeal)
                                }
                                .buttonStyle(.plain)
                                .help("保存个人简介")

                                Button {
                                    isEditingBio = false
                                    syncBioDraft()
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 17))
                                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                                }
                                .buttonStyle(.plain)
                                .help("取消")
                            }
                        } else {
                            HStack(spacing: 6) {
                                Text(profile.bio.isEmpty ? "点击添加个人简介…" : profile.bio)
                                    .font(.system(size: 13, weight: .medium, design: .rounded))
                                    .foregroundStyle(profile.bio.isEmpty ? AppSurfaceTheme.tertiaryText : AppSurfaceTheme.secondaryText)
                                    .lineLimit(2)

                                Button {
                                    bioDraft = profile.bio
                                    isEditingBio = true
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                                }
                                .buttonStyle(.plain)
                                .help("点击编辑个人简介")
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                bioDraft = profile.bio
                                isEditingBio = true
                            }
                        }
                    }

                    Spacer()

                    Button("退出登录") {
                        viewModel.signOut()
                    }
                    .buttonStyle(AppGlassButtonStyle())
                }

                VStack(alignment: .leading, spacing: 16) {
                    Text("专注生涯")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    HStack(spacing: 16) {
                        statItem(value: "\(profile.totalVerifiedMinutes)", label: "有效专注分钟")
                        statItem(value: "\(AchievementBadge.allBadges.filter { $0.isUnlocked(profile: profile) }.count)", label: "获得徽章")
                        statItem(value: "\(profile.totalPenaltyCount)", label: "违规次数")
                    }
                }
                .padding(24)
                .background(AppCardSurface(style: .standard, cornerRadius: 28))

                personaWordCloudSection(profile)

                badgesSection(profile)
            }
            .padding(32)
        }
    }

    private func badgesSection(_ profile: UserPublicProfileRecord) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("成就徽章")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Spacer()

                let unlockedCount = AchievementBadge.allBadges.filter { $0.isUnlocked(profile: profile) }.count
                Text("已解锁 \(unlockedCount)/\(AchievementBadge.allBadges.count)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ForEach(AchievementBadge.allBadges) { badge in
                    let isUnlocked = badge.isUnlocked(profile: profile)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(badge.icon)
                                .font(.system(size: 24))
                                .grayscale(isUnlocked ? 0 : 1.0)
                                .opacity(isUnlocked ? 1.0 : 0.4)

                            Spacer()

                            Text(isUnlocked ? "已达成" : badge.progressText(profile: profile))
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(
                                    Capsule()
                                        .fill(isUnlocked ? Color.green.opacity(0.18) : Color.white.opacity(0.06))
                                )
                                .foregroundStyle(isUnlocked ? Color.green : AppSurfaceTheme.secondaryText)
                        }

                        Text(badge.title)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(isUnlocked ? AppSurfaceTheme.primaryText : AppSurfaceTheme.secondaryText)

                        Text(badge.description)
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText.opacity(0.8))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(isUnlocked ? Color.accentColor.opacity(0.08) : Color.white.opacity(0.03))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(isUnlocked ? Color.accentColor.opacity(0.3) : Color.white.opacity(0.06), lineWidth: 1)
                            )
                    )
                }
            }
        }
        .padding(24)
        .background(AppCardSurface(style: .standard, cornerRadius: 28))
    }

    private func statItem(value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)
            Text(label)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.secondaryText)
        }
        .frame(maxWidth: .infinity)
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(.orange)

            Text("登录失败")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            Text(message)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)

            Button("返回重试") {
                viewModel.dismissError()
            }
            .buttonStyle(AppGlassButtonStyle())
            .padding(.top, 8)
        }
        .padding(40)
        .frame(maxWidth: 380)
        .background(AppCardSurface(style: .elevated, cornerRadius: 22))
    }

    private func syncBioDraft() {
        guard !isSavingBio else { return }
        bioDraft = viewModel.currentProfile?.bio ?? ""
    }

    private func saveBio() async {
        isSavingBio = true
        defer { isSavingBio = false }

        do {
            try await viewModel.updateBio(bioDraft)
            bioMessage = "个人简介已保存"
        } catch {
            bioMessage = error.localizedDescription
        }
    }

    private func saveDisplayName() {
        let trimmed = displayNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            isEditingDisplayName = false
            return
        }
        Task {
            try? await viewModel.updateDisplayName(trimmed)
            isEditingDisplayName = false
        }
    }

    // MARK: - 专注特征词云 (Persona Word Cloud)
    private func personaWordCloudSection(_ profile: UserPublicProfileRecord) -> some View {
        let tags = computePersonaTags(profile: profile)

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(AppSurfaceTheme.coralText)

                        Text("专注特征词云")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                    }

                    Text("基于过往专注反思、分心频率、任务执行力与打卡记录动态生成")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                Spacer()

                HStack(spacing: 4) {
                    Circle()
                        .fill(AppSurfaceTheme.mintCeladonDark)
                        .frame(width: 6, height: 6)
                    Text("实时画像")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.mintText)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(AppSurfaceTheme.mintCeladon.opacity(0.18))
                )
            }

            FlowLayout(horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(tags) { tag in
                    PersonaTagView(tag: tag)
                }
            }
            .padding(.top, 4)
        }
        .padding(24)
        .background(AppCardSurface(style: .standard, cornerRadius: 28))
    }

    private func computePersonaTags(profile: UserPublicProfileRecord) -> [PersonaTag] {
        var tags: [PersonaTag] = []

        // 1. 分心与专注度分析
        let allRecords = effectiveAnalyticsViewModel.allCompletedRecords
        let distractedRecords = allRecords.filter { $0.mood == .distracted }
        let focusedRecords = allRecords.filter { $0.mood == .focused }
        let penaltyCount = profile.totalPenaltyCount

        if distractedRecords.count >= 2 || penaltyCount >= 2 {
            tags.append(PersonaTag(
                text: "注意力差",
                sentiment: .warning,
                weight: .large,
                reason: "历史存在多组分心或违规记录"
            ))
            tags.append(PersonaTag(
                text: "容易分心",
                sentiment: .warning,
                weight: .medium,
                reason: "专注过程中易受外界干扰"
            ))
            tags.append(PersonaTag(
                text: "心猿意马",
                sentiment: .warning,
                weight: .regular,
                reason: "单次专注深度需进一步提升"
            ))
        } else if focusedRecords.count >= 3 || (allRecords.count >= 2 && Double(focusedRecords.count) / Double(max(1, allRecords.count)) >= 0.6) {
            tags.append(PersonaTag(
                text: "深度专注",
                sentiment: .positive,
                weight: .large,
                reason: "反思评价中多次达到高度专注"
            ))
            tags.append(PersonaTag(
                text: "心流大师",
                sentiment: .gold,
                weight: .large,
                reason: "专注品质卓越，保持长时沉浸"
            ))
            tags.append(PersonaTag(
                text: "心无旁骛",
                sentiment: .positive,
                weight: .medium,
                reason: "自控力出色，几乎无分心干扰"
            ))
        } else {
            tags.append(PersonaTag(
                text: "状态平稳",
                sentiment: .neutral,
                weight: .medium,
                reason: "专注节奏良好，渐入佳境"
            ))
        }

        // 2. 任务完成与执行力分析
        let tasks = effectiveTasksViewModel.tasks
        let completedTasks = tasks.filter(\.isCompleted)
        let totalTasks = tasks.count

        if totalTasks >= 2 && completedTasks.isEmpty {
            tags.append(PersonaTag(
                text: "懒惰",
                sentiment: .warning,
                weight: .large,
                reason: "已建立多个任务但尚未完成"
            ))
            tags.append(PersonaTag(
                text: "拖延晚期",
                sentiment: .warning,
                weight: .medium,
                reason: "待办积压，需尽早迈出第一步"
            ))
            tags.append(PersonaTag(
                text: "行动力待提升",
                sentiment: .warning,
                weight: .regular,
                reason: "规划完备但执行滞后"
            ))
        } else if completedTasks.count >= 4 || (totalTasks >= 3 && Double(completedTasks.count) / Double(totalTasks) >= 0.7) {
            tags.append(PersonaTag(
                text: "高效执行",
                sentiment: .positive,
                weight: .large,
                reason: "任务完成率达 \(Int(Double(completedTasks.count)/Double(max(1, totalTasks))*100))%"
            ))
            tags.append(PersonaTag(
                text: "雷厉风行",
                sentiment: .gold,
                weight: .medium,
                reason: "行事果断，迅速扫清任务"
            ))
            tags.append(PersonaTag(
                text: "使命必达",
                sentiment: .positive,
                weight: .regular,
                reason: "高效达成清单每一项目标"
            ))
        } else if !completedTasks.isEmpty {
            tags.append(PersonaTag(
                text: "稳步推进",
                sentiment: .neutral,
                weight: .medium,
                reason: "已完成 \(completedTasks.count) 项任务"
            ))
            tags.append(PersonaTag(
                text: "行胜于言",
                sentiment: .positive,
                weight: .regular,
                reason: "保持实际行动"
            ))
        } else {
            tags.append(PersonaTag(
                text: "蓄势待发",
                sentiment: .neutral,
                weight: .medium,
                reason: "开启新任务以激发更多画像特征"
            ))
        }

        // 3. 专注时长与自律天数分析
        let totalMinutes = profile.totalVerifiedMinutes
        let streakDays = effectiveAnalyticsViewModel.focusStreakDays

        if totalMinutes >= 180 {
            tags.append(PersonaTag(
                text: "耐力超群",
                sentiment: .positive,
                weight: .medium,
                reason: "累计有效专注时间突破 3 小时"
            ))
        }

        if streakDays >= 3 {
            tags.append(PersonaTag(
                text: "自律标兵",
                sentiment: .gold,
                weight: .large,
                reason: "已连续打卡专注 \(streakDays) 天"
            ))
            tags.append(PersonaTag(
                text: "持之以恒",
                sentiment: .gold,
                weight: .medium,
                reason: "养成规律自律作息习惯"
            ))
        }

        if profile.totalVerifiedMinutes >= 120 {
            tags.append(PersonaTag(
                text: "沉浸旅人",
                sentiment: .gold,
                weight: .medium,
                reason: "累计有效专注 \(profile.totalVerifiedMinutes) 分钟"
            ))
        }

        if profile.totalPenaltyCount > 0 && !tags.contains(where: { $0.text == "注意力差" }) {
            tags.append(PersonaTag(
                text: "偶有走神",
                sentiment: .warning,
                weight: .regular,
                reason: "曾有退出或违规记录"
            ))
        }

        return tags
    }
}

// MARK: - 词云标签模型与样式组件
private enum TagSentiment {
    case warning
    case positive
    case gold
    case neutral
}

private enum TagWeight {
    case regular
    case medium
    case large
}

private struct PersonaTag: Identifiable, Hashable {
    let id = UUID()
    let text: String
    let sentiment: TagSentiment
    let weight: TagWeight
    let reason: String

    var fontSize: CGFloat {
        switch weight {
        case .regular: return 12.5
        case .medium: return 15.0
        case .large: return 18.5
        }
    }

    var horizontalPadding: CGFloat {
        switch weight {
        case .regular: return 10
        case .medium: return 13
        case .large: return 16
        }
    }

    var verticalPadding: CGFloat {
        switch weight {
        case .regular: return 5
        case .medium: return 7
        case .large: return 9
        }
    }

    var accentColor: Color {
        switch sentiment {
        case .warning: return AppSurfaceTheme.coralText
        case .positive: return AppSurfaceTheme.mintText
        case .gold: return AppSentimentPalette.goldAccent
        case .neutral: return AppSurfaceTheme.secondaryText
        }
    }

    var textColor: Color {
        switch sentiment {
        case .warning: return AppDangerPalette.text
        case .positive: return AppSurfaceTheme.mintText
        case .gold: return AppSentimentPalette.goldText
        case .neutral: return AppSurfaceTheme.primaryText
        }
    }

    var backgroundColor: Color {
        switch sentiment {
        case .warning: return AppDangerPalette.surface.opacity(0.85)
        case .positive: return AppFeedbackPalette.positiveSurface.opacity(0.85)
        case .gold: return AppSentimentPalette.goldSurface.opacity(0.85)
        case .neutral: return AppSurfaceTheme.sandRaised
        }
    }

    var borderColor: Color {
        switch sentiment {
        case .warning: return AppDangerPalette.border.opacity(0.5)
        case .positive: return AppSurfaceTheme.mintCeladonDark.opacity(0.35)
        case .gold: return AppSentimentPalette.goldBorder.opacity(0.6)
        case .neutral: return Color.black.opacity(0.08)
        }
    }

    var shadowColor: Color {
        switch sentiment {
        case .warning: return AppSurfaceTheme.coralClayDark.opacity(0.12)
        case .positive: return AppSurfaceTheme.mintCeladonDark.opacity(0.12)
        case .gold: return AppSentimentPalette.goldAccent.opacity(0.15)
        case .neutral: return Color.black.opacity(0.04)
        }
    }
}

private struct PersonaTagView: View {
    let tag: PersonaTag

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(tag.accentColor)
                .frame(width: tag.weight == .large ? 7 : 5, height: tag.weight == .large ? 7 : 5)

            Text(tag.text)
                .font(.system(size: tag.fontSize, weight: tag.weight == .large ? .bold : .semibold, design: .rounded))
                .foregroundStyle(tag.textColor)
        }
        .padding(.horizontal, tag.horizontalPadding)
        .padding(.vertical, tag.verticalPadding)
        .background(
            Capsule()
                .fill(tag.backgroundColor)
                .overlay(
                    Capsule()
                        .stroke(tag.borderColor, lineWidth: 1)
                )
                .shadow(color: tag.shadowColor, radius: 3, y: 1.5)
        )
        .help(tag.reason)
    }
}

// MARK: - 流式换行布局 (FlowLayout for Tag Cloud)
private struct FlowLayout: Layout {
    var horizontalSpacing: CGFloat = 10
    var verticalSpacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        var currentPoint = CGPoint.zero
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentPoint.x + size.width > width && currentPoint.x > 0 {
                currentPoint.x = 0
                currentPoint.y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            currentPoint.x += size.width + horizontalSpacing
            totalHeight = currentPoint.y + rowHeight
        }

        return CGSize(width: width, height: max(totalHeight, rowHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentPoint = CGPoint(x: bounds.minX, y: bounds.minY)
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentPoint.x + size.width > bounds.maxX && currentPoint.x > bounds.minX {
                currentPoint.x = bounds.minX
                currentPoint.y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: currentPoint, proposal: ProposedViewSize(size))
            rowHeight = max(rowHeight, size.height)
            currentPoint.x += size.width + horizontalSpacing
        }
    }
}
