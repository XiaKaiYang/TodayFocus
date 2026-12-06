import SwiftUI
#if os(macOS)
import AppKit
import CoreGraphics
#endif

struct AIVisionSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @StateObject private var coordinator = AIVisionCoordinator.shared

    @State private var isAPIKeyVisible: Bool = false

    private var preferences: AppPreferences {
        viewModel.preferences
    }

    private var hasScreenCapturePermission: Bool {
        #if os(macOS)
        return CGPreflightScreenCaptureAccess()
        #else
        return false
        #endif
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                masterToggleCard

                if preferences.aiVisionEnabled && !hasScreenCapturePermission {
                    permissionWarningCard
                }

                engineSelectorCard

                if preferences.aiVisionEngineType == "cloud" {
                    cloudEngineCard
                } else {
                    localEngineCard
                }

                samplingSensitivityCard

                AgentObservabilityDashboardView(compact: true)
            }
            .padding(28)
        }
        .onAppear {
            if preferences.aiVisionEngineType == "local" && coordinator.discoveredLocalModels.isEmpty {
                Task {
                    await coordinator.testLocalConnection(hostURLString: preferences.aiVisionLocalHost)
                }
            }
        }
    }

    // MARK: - 1. 主开关卡片

    private var masterToggleCard: some View {
        HStack(alignment: .center, spacing: 16) {
            ZStack {
                Circle()
                    .fill(preferences.aiVisionEnabled ? AppSurfaceTheme.mintCeladon.opacity(0.2) : Color.black.opacity(0.04))
                    .frame(width: 48, height: 48)

                Image(systemName: "sparkles")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(preferences.aiVisionEnabled ? AppSurfaceTheme.deepTeal : AppSurfaceTheme.secondaryText)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("AI 屏幕专注实时审计")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Text("在专注进行时，由多模态视觉大模型根据屏幕画面研判是否处于目标心流状态。")
                    .font(.subheadline)
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { preferences.aiVisionEnabled },
                set: { enabled in
                    viewModel.setAIVisionEnabled(enabled)
                    if enabled {
                        #if os(macOS)
                        if !CGPreflightScreenCaptureAccess() {
                            _ = CGRequestScreenCaptureAccess()
                        }
                        #endif
                    }
                }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
        }
        .padding(20)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    // MARK: - 权限提醒卡片

    private var permissionWarningCard: some View {
        HStack(alignment: .center, spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.orange.opacity(0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.orange)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("需要授予屏幕录制权限")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Text("macOS 隐私机制要求为 TodayFocus 授予屏幕录制权限，AI 才能在专注中研判屏幕画面。")
                    .font(.subheadline)
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }

            Spacer()

            Button {
                #if os(macOS)
                _ = CGRequestScreenCaptureAccess()
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                    NSWorkspace.shared.open(url)
                }
                #endif
            } label: {
                Text("去系统设置授权")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppSurfaceTheme.invertedText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.orange)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.orange.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.orange.opacity(0.25), lineWidth: 1)
                )
        )
    }

    // MARK: - 2. 引擎模式选择器

    private var engineSelectorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("推理引擎模式")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            HStack(spacing: 12) {
                engineModeButton(
                    type: "local",
                    title: "🖥️ 本地部署 (推荐)",
                    subtitle: "Ollama / vLLM / 100% 离线隐私 / 0费用"
                )

                engineModeButton(
                    type: "cloud",
                    title: "☁️ 云端 API",
                    subtitle: "OpenAI / Qwen / 高精度 / 免显存占用"
                )
            }
        }
        .padding(20)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    private func engineModeButton(type: String, title: String, subtitle: String) -> some View {
        let isSelected = preferences.aiVisionEngineType == type

        return Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                viewModel.updateAIVisionEngineType(type)
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(isSelected ? AppSurfaceTheme.deepTeal : AppSurfaceTheme.primaryText)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(AppSurfaceTheme.deepTeal)
                    }
                }

                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                    .lineLimit(2)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? AppSurfaceTheme.mintCeladon.opacity(0.16) : Color.white.opacity(0.6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isSelected ? AppSurfaceTheme.deepTeal.opacity(0.4) : Color.black.opacity(0.08), lineWidth: isSelected ? 1.5 : 0.5)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 3A. 本地部署配置卡片

    private var localEngineCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("本地 Ollama 服务配置")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text("直接与本机后台的 Ollama 进程通信，所有屏幕画面均留在本地内存。")
                        .font(.subheadline)
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                Spacer()
                connectionStateBadge(state: coordinator.localConnectionState)
            }

            Divider().opacity(0.4)

            // 服务端点
            VStack(alignment: .leading, spacing: 6) {
                Text("服务地址 (Host)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                HStack(spacing: 8) {
                    TextField("http://127.0.0.1:11434", text: Binding(
                        get: { preferences.aiVisionLocalHost },
                        set: { viewModel.updateAIVisionLocalHost($0) }
                    ))
                    .textFieldStyle(.roundedBorder)

                    Button("测试连接与拉取模型") {
                        Task {
                            await coordinator.testLocalConnection(hostURLString: preferences.aiVisionLocalHost)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppSurfaceTheme.deepTeal)
                }
            }

            // 模型选择
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("视觉模型 (Vision Model)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                    Spacer()
                    if !coordinator.discoveredLocalModels.isEmpty {
                        Text("已探测到 \(coordinator.discoveredLocalModels.count) 个本地模型")
                            .font(.caption)
                            .foregroundStyle(AppSurfaceTheme.mintText)
                    }
                }

                if coordinator.discoveredLocalModels.isEmpty {
                    TextField("例如: qwen2.5-vl:7b 或 minicpm-v", text: Binding(
                        get: { preferences.aiVisionLocalModel },
                        set: { viewModel.updateAIVisionLocalModel($0) }
                    ))
                    .textFieldStyle(.roundedBorder)
                } else {
                    Picker("", selection: Binding(
                        get: { preferences.aiVisionLocalModel },
                        set: { viewModel.updateAIVisionLocalModel($0) }
                    )) {
                        ForEach(coordinator.discoveredLocalModels, id: \.self) { model in
                            Text(model).tag(model)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }

            // 提示横幅
            HStack(spacing: 8) {
                Image(systemName: "shield.lefthalf.filled")
                    .foregroundStyle(AppSurfaceTheme.deepTeal)
                Text("安全提示：建议配备统一内存 16GB 以上的 Apple Silicon Mac。截屏数据 100% 离线计算，绝不上传至任何云端。")
                    .font(.caption)
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(AppSurfaceTheme.mintCeladon.opacity(0.12))
            )
        }
        .padding(20)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    // MARK: - 3B. 云端 API 配置卡片

    private var cloudEngineCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("云端多模态 API 配置")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text("兼容 OpenAI Vision 格式，支持 OpenAI、通义千问、SiliconFlow 等各大平台。")
                        .font(.subheadline)
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                Spacer()
                connectionStateBadge(state: coordinator.cloudConnectionState)
            }

            Divider().opacity(0.4)

            // API 端点
            VStack(alignment: .leading, spacing: 6) {
                Text("API Base URL (接口基础地址)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                TextField("https://api.openai.com/v1", text: Binding(
                    get: { preferences.aiVisionCloudBaseURL },
                    set: { viewModel.updateAIVisionCloudBaseURL($0) }
                ))
                .textFieldStyle(.roundedBorder)
            }

            // API Key
            VStack(alignment: .leading, spacing: 6) {
                Text("API Key (密钥)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                HStack(spacing: 8) {
                    if isAPIKeyVisible {
                        TextField("sk-...", text: Binding(
                            get: { preferences.aiVisionCloudAPIKey },
                            set: { viewModel.updateAIVisionCloudAPIKey($0) }
                        ))
                        .textFieldStyle(.roundedBorder)
                    } else {
                        SecureField("sk-...", text: Binding(
                            get: { preferences.aiVisionCloudAPIKey },
                            set: { viewModel.updateAIVisionCloudAPIKey($0) }
                        ))
                        .textFieldStyle(.roundedBorder)
                    }

                    Button {
                        isAPIKeyVisible.toggle()
                    } label: {
                        Image(systemName: isAPIKeyVisible ? "eye.slash" : "eye")
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    }
                    .buttonStyle(.plain)

                    Button("验证连接并保存") {
                        Task {
                            viewModel.updateAIVisionCloudBaseURL(preferences.aiVisionCloudBaseURL)
                            viewModel.updateAIVisionCloudAPIKey(preferences.aiVisionCloudAPIKey)
                            viewModel.updateAIVisionCloudModel(preferences.aiVisionCloudModel)
                            await coordinator.testCloudConnection(
                                baseURLString: preferences.aiVisionCloudBaseURL,
                                apiKey: preferences.aiVisionCloudAPIKey,
                                modelName: preferences.aiVisionCloudModel
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppSurfaceTheme.deepTeal)
                }
            }

            // 模型名称
            VStack(alignment: .leading, spacing: 6) {
                Text("模型标识 (Model ID)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                TextField("如 gpt-4o-mini 或 qwen-vl-plus", text: Binding(
                    get: { preferences.aiVisionCloudModel },
                    set: { viewModel.updateAIVisionCloudModel($0) }
                ))
                .textFieldStyle(.roundedBorder)
            }

            // 费用保护提示
            HStack(spacing: 8) {
                Image(systemName: "creditcard")
                    .foregroundStyle(AppSurfaceTheme.coralClay)
                Text("计费优化：请求强制采用 low 模式降采样，单次仅消耗约 65~85 Tokens。配合右下方灵敏度设置，可有效控制调用开销。")
                    .font(.caption)
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(AppSurfaceTheme.coralClay.opacity(0.12))
            )
        }
        .padding(20)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    // MARK: - 4. 采样频率与防抖灵敏度

    private var samplingSensitivityCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("采样频率与灵敏度")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                Text("平衡监控的即时性与系统资源/调用成本。")
                    .font(.subheadline)
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }

            Divider().opacity(0.4)

            // 采样间隔
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("屏幕采样间隔")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Spacer()
                    Text(String(format: "每 %.1f 秒截屏判定一次", preferences.aiVisionSamplingIntervalSeconds))
                        .font(.subheadline.bold())
                        .foregroundStyle(AppSurfaceTheme.deepTeal)
                }

                Slider(
                    value: Binding(
                        get: { preferences.aiVisionSamplingIntervalSeconds },
                        set: { viewModel.updateAIVisionSamplingIntervalSeconds($0) }
                    ),
                    in: 1.0...15.0,
                    step: 0.5
                )
                .tint(AppSurfaceTheme.deepTeal)

                HStack {
                    Text("1 秒 (本地模式超灵敏)")
                        .font(.caption2)
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                    Spacer()
                    Text("5~8 秒 (云端推荐)")
                        .font(.caption2)
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                    Spacer()
                    Text("15 秒 (轻量节能)")
                        .font(.caption2)
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
            }

            // 防抖阈值（下拉选择框，1~3 次）
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("走神判定防抖 (Debounce)")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                        Text("连续检测到偏离专注目标多少次后才触发提醒。")
                            .font(.caption)
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    }

                    Spacer()

                    Menu {
                        Button("1 次 (即时提醒，无防抖)") {
                            viewModel.updateAIVisionDebounceThreshold(1)
                        }
                        Button("2 次 (推荐，过滤偶发切屏)") {
                            viewModel.updateAIVisionDebounceThreshold(2)
                        }
                        Button("3 次 (平缓，允许短时查阅)") {
                            viewModel.updateAIVisionDebounceThreshold(3)
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Text(debounceOptionTitle(for: preferences.aiVisionDebounceThreshold))
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)

                            Spacer()

                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.white.opacity(0.96))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color.black.opacity(0.12), lineWidth: 0.8)
                        )
                        .shadow(color: Color.black.opacity(0.03), radius: 2, y: 1)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(width: 230)
                }

                // 时间戳全量队列提示
                HStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(AppSurfaceTheme.deepTeal)
                    Text("时间节点队列：所有截图均打上精确时间戳（如 14:05:22）全量排队判定，绝不因网络波动丢帧，完整追溯走神行为。")
                        .font(.caption2)
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                .padding(.top, 2)
            }
        }
        .padding(20)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    // MARK: - 辅助组件

    @ViewBuilder
    private func connectionStateBadge(state: AIConnectionState) -> some View {
        switch state {
        case .idle:
            EmptyView()
        case .checking:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text("正在检测...")
                    .font(.caption)
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }
        case .success(let message):
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        case .failure(let message):
            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.red)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(1)
            }
        }
    }

    private func debounceOptionTitle(for count: Int) -> String {
        switch count {
        case 1:
            return "1 次 (即时提醒，无防抖)"
        case 2:
            return "2 次 (推荐，过滤偶发切屏)"
        case 3:
            return "3 次 (平缓，允许短时查阅)"
        default:
            return "2 次 (推荐，过滤偶发切屏)"
        }
    }
}

// MARK: - Agent 可观测性看板视图（第7章 7.2.2/7.8 节 + 第9章 睡眠学习状态）

struct AgentObservabilityDashboardView: View {
    var compact: Bool = false

    @ObservedObject private var vision = AIVisionCoordinator.shared
    @ObservedObject private var briefing = AIWorkspaceBriefingService.shared
    @ObservedObject private var memoryStore = ExamMemoryStore.shared
    @ObservedObject private var proactiveRules = ProactiveRuleEngine.shared
    @ObservedObject private var regressionEvaluator = AgentRegressionEvaluator.shared
    @State private var sleepActionNotice: String? = nil
    @State private var replayResult: EventReplayResult? = nil

    private var visionMetrics: AIVisionObservabilityMetrics {
        vision.observabilityMetrics
    }

    private var fastPathHitRatePercent: Int {
        let totalAttempts = visionMetrics.fastPathCacheHits + visionMetrics.vlmRemoteCalls
        guard totalAttempts > 0 else { return 0 }
        return Int((Double(visionMetrics.fastPathCacheHits) / Double(totalAttempts)) * 100.0)
    }

    private var avgLLMLatencyMs: Int {
        let items = briefing.recentLLMTelemetry
        guard !items.isEmpty else { return 0 }
        return items.reduce(0) { $0 + $1.latencyMs } / items.count
    }

    private var prefixStabilityRatioPercent: Int {
        let items = briefing.recentLLMTelemetry
        guard items.count > 1 else { return items.first?.prefixStableAgainstPrevious == true ? 100 : 0 }
        let stableCount = items.filter(\.prefixStableAgainstPrevious).count
        return Int((Double(stableCount) / Double(items.count)) * 100.0)
    }

    private var reportedCachedTokensDisplay: String {
        let reported = briefing.recentLLMTelemetry.compactMap(\.cachedTokens)
        guard !reported.isEmpty else { return "API 未上报" }
        let totalCached = reported.reduce(0, +)
        return "\(totalCached) tok"
    }

    private var jsonSuccessRatioPercent: Int {
        let items = briefing.recentLLMTelemetry
        guard !items.isEmpty else { return 100 }
        let ok = items.filter(\.jsonParseSucceeded).count
        return Int((Double(ok) / Double(items.count)) * 100.0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            visionObservabilityCard

            if !compact {
                llmTelemetryCard
                regressionGateCard
                memorySleepLearningCard
            }
        }
    }

    private var visionObservabilityCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("视觉专注可观测性与 Pass^5 可靠性")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text("量化快慢路径节省比例、连续专注可靠性与误判边界集回流规模")
                        .font(.caption)
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                Spacer()
                Text("总切片 \(visionMetrics.totalEvaluations)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppSurfaceTheme.deepTeal)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(AppSurfaceTheme.mintCeladon.opacity(0.2)))
            }

            HStack(spacing: 10) {
                kpiTile(
                    title: "快路径命中率",
                    value: "\(fastPathHitRatePercent)%",
                    caption: "命中 \(visionMetrics.fastPathCacheHits) / VLM \(visionMetrics.vlmRemoteCalls)"
                )
                kpiTile(
                    title: "Pass^5 可靠性",
                    value: "\(Int(visionMetrics.passPower5Reliability * 100))%",
                    caption: "单步专注率 \(Int(visionMetrics.singleStepFocusRate * 100))%"
                )
                kpiTile(
                    title: "边界集纠偏样本",
                    value: "\(visionMetrics.falsePositiveCorrections)",
                    caption: "来自「我在查资料」反馈"
                )
            }

            if !compact && !vision.boundaryCases.isEmpty {
                Divider().opacity(0.35)
                VStack(alignment: .leading, spacing: 6) {
                    Text("近期误判边界集（Boundary Set）")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                    ForEach(vision.boundaryCases.suffix(4).reversed()) { item in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.caption)
                                .foregroundStyle(AppSurfaceTheme.deepTeal)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("目标「\(item.targetGoal)」· 活动：\(item.originalActivity)")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(AppSurfaceTheme.primaryText)
                                Text("纠偏：\(item.userCorrectionNote)")
                                    .font(.caption2)
                                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                            }
                            Spacer()
                        }
                    }
                }
            }
        }
        .padding(20)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    private var llmTelemetryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("参谋与简报 LLM 调用遥测")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text("真实统计 SHA-256 前缀一致性、服务端 cached_tokens 用量、耗时与结构化解析率（已持久化）")
                        .font(.caption)
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                Spacer()
                Text("近期 \(briefing.recentLLMTelemetry.count) 次")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }

            HStack(spacing: 10) {
                kpiTile(
                    title: "平均延迟",
                    value: "\(avgLLMLatencyMs) ms",
                    caption: "端到端推理耗时"
                )
                kpiTile(
                    title: "前缀哈希稳定度",
                    value: "\(prefixStabilityRatioPercent)%",
                    caption: "KV 缓存实测：\(reportedCachedTokensDisplay)"
                )
                kpiTile(
                    title: "JSON 解析率",
                    value: "\(jsonSuccessRatioPercent)%",
                    caption: "结构化输出校验"
                )
            }

            if briefing.recentLLMTelemetry.isEmpty {
                Text("当前尚无持久化调用流水；发起参谋对话或刷新早晚报后将真实写入前缀哈希、Token 用量与延迟记录。")
                    .font(.caption)
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                    .padding(.top, 4)
            } else {
                Divider().opacity(0.35)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(briefing.recentLLMTelemetry.prefix(6)) { item in
                        HStack(spacing: 8) {
                            Text(item.caller)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppSurfaceTheme.deepTeal)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(AppSurfaceTheme.mintCeladon.opacity(0.2)))

                            Text(item.modelName)
                                .font(.caption)
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                                .lineLimit(1)

                            if !item.prefixHash.isEmpty {
                                Text("#\(item.prefixHash.prefix(6))\(item.prefixStableAgainstPrevious ? " ✓" : "")")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(item.prefixStableAgainstPrevious ? .green : AppSurfaceTheme.secondaryText)
                            }

                            if item.usedNativeTools {
                                Text("Tools")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.blue)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.blue.opacity(0.12)))
                            }

                            Spacer()

                            let tokText = item.promptTokens != nil
                                ? "\(item.promptTokens!)p/\(item.cachedTokens ?? 0)c · "
                                : ""
                            Text("\(tokText)\(item.promptChars)→\(item.responseChars)字 · \(item.latencyMs)ms")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                        }
                    }
                }
            }
        }
        .padding(20)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    private var regressionGateCard: some View {
        let report = regressionEvaluator.lastReport

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("自动化回归验证门禁（Boundary Set + Retention Set）")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text("以真实误判纠偏样本为边界集、正常专注与检索为保留集，睡眠学习提交前自动验收")
                        .font(.caption)
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                Spacer()
                if let report {
                    Text(report.passedAllGates ? "门禁通过" : "存在失败项")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(report.passedAllGates ? .green : .red)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill((report.passedAllGates ? Color.green : Color.red).opacity(0.14)))
                }
            }

            if let report {
                HStack(spacing: 10) {
                    kpiTile(
                        title: "边界集 (Boundary)",
                        value: "\(report.boundaryPassed)/\(report.boundaryTotal)",
                        caption: "防误判与纠偏保持"
                    )
                    kpiTile(
                        title: "保留集 (Retention)",
                        value: "\(report.retentionPassed)/\(report.retentionTotal)",
                        caption: "核心能力零退化"
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(report.results.prefix(6)) { r in
                        HStack(spacing: 8) {
                            Image(systemName: r.passed ? "checkmark.circle.fill" : "xmark.octagon.fill")
                                .font(.caption)
                                .foregroundStyle(r.passed ? .green : .red)
                            Text(r.name)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                                .lineLimit(1)
                            Spacer()
                            Text(r.detail)
                                .font(.caption2)
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                                .lineLimit(1)
                        }
                    }
                }
            } else {
                Text("点击下方按钮可立即在内存隔离环境中执行一次全量 Boundary + Retention 回归套件。")
                    .font(.caption)
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }

            Button("立即运行 Boundary + Retention 回归门禁") {
                _ = regressionEvaluator.runFullSuite(persistReport: true)
            }
            .buttonStyle(.borderedProminent)
            .tint(AppSurfaceTheme.deepTeal)
        }
        .padding(20)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    private var memorySleepLearningCard: some View {
        let archivedCount = memoryStore.entityLifecycleRegistry.values.filter { $0 == .archived || $0 == .rejected }.count

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("长期记忆演化、事件溯源与多版本回滚")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text("单次改动持久化快照（跨重启有效）、只增不改事件日志与重放校验")
                        .font(.caption)
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                Spacer()
                Text("可回滚版本 \(memoryStore.mutationRevisions.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppSurfaceTheme.deepTeal)
            }

            HStack(spacing: 10) {
                kpiTile(
                    title: "记忆文档",
                    value: "\(memoryStore.documents.count)",
                    caption: "支持 BM25 混合检索"
                )
                kpiTile(
                    title: "已归档屏蔽实体",
                    value: "\(archivedCount)",
                    caption: "通用状态机驱动"
                )
                kpiTile(
                    title: "只增不改事件流",
                    value: "\(memoryStore.eventLog.count)",
                    caption: "待审 \(memoryStore.pendingMemoryReviews.count) · 已撤回指纹 \(memoryStore.revokedContentHashes.count)"
                )
            }

            if let report = memoryStore.lastSleepReport {
                Text("上次整理（\(report.snapshotVersionId)）：合并 \(report.mergedDuplicatesCount) · 过期视图隐藏 \(report.hiddenExpiredCount) · 门禁 \(report.regressionGatePassed ? "通过" : "拦截")（\(report.gateMessage)）")
                    .font(.caption)
                    .foregroundStyle(report.regressionGatePassed ? AppSurfaceTheme.secondaryText : .red)
            }

            if !proactiveRules.rules.isEmpty {
                Divider().opacity(0.35)
                VStack(alignment: .leading, spacing: 6) {
                    Text("受治主动触达规则（已撤回指纹 \(proactiveRules.revokedRuleFingerprints.count) 条 · 人工锁定不受自动晋升覆盖）")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                    ForEach(proactiveRules.rules.prefix(6)) { rule in
                        HStack(spacing: 8) {
                            Text(rule.editedByHuman ? "人工锁定" : "Dreaming晋升")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill((rule.editedByHuman ? AppSurfaceTheme.deepTeal : Color.orange).opacity(0.16)))
                                .foregroundStyle(rule.editedByHuman ? AppSurfaceTheme.deepTeal : .orange)
                            Text(rule.formattedSummary)
                                .font(.caption)
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                                .lineLimit(1)
                            Spacer()
                            Button("撤回防再提") {
                                proactiveRules.revokeRule(id: rule.id)
                                sleepActionNotice = "已撤回规则「\(rule.category)」并永久记入防重提黑名单"
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
            }

            if let replayResult {
                Text("事件重放校验：\(replayResult.detail)")
                    .font(.caption)
                    .foregroundStyle(replayResult.isConsistentWithLiveState ? .green : .orange)
            }

            if let notice = sleepActionNotice {
                Text(notice)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppSurfaceTheme.deepTeal)
            }

            if !memoryStore.mutationRevisions.isEmpty {
                Divider().opacity(0.35)
                VStack(alignment: .leading, spacing: 6) {
                    Text("持久化历史版本点（支持按单次改动精准回滚）")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                    ForEach(memoryStore.mutationRevisions.prefix(5)) { rev in
                        HStack(spacing: 8) {
                            Text(rev.operation)
                                .font(.caption2.monospaced())
                                .foregroundStyle(AppSurfaceTheme.deepTeal)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(AppSurfaceTheme.mintCeladon.opacity(0.18)))
                            Text(rev.summary)
                                .font(.caption)
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                                .lineLimit(1)
                            Spacer()
                            Button("回滚至此版本") {
                                let ok = memoryStore.rollbackToRevision(id: rev.revisionId)
                                sleepActionNotice = ok ? "已精确回滚至版本 \(rev.revisionId)" : "回滚失败"
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                Button("立即执行睡眠学习整理") {
                    let report = memoryStore.performSleepLearningConsolidation()
                    sleepActionNotice = report.gateMessage
                }
                .buttonStyle(.borderedProminent)
                .tint(AppSurfaceTheme.deepTeal)

                Button("回滚最近一次整理") {
                    let ok = memoryStore.rollbackLastConsolidation()
                    sleepActionNotice = ok ? "已回滚至最近一次睡眠整理前快照" : "暂无可回滚快照"
                }
                .buttonStyle(.bordered)

                Button("事件流重放一致性校验") {
                    replayResult = memoryStore.verifyEventLogConsistency()
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(20)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    private func kpiTile(title: String, value: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(AppSurfaceTheme.secondaryText)
            Text(value)
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(AppSurfaceTheme.secondaryText)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.62))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.black.opacity(0.06), lineWidth: 0.8)
                )
        )
    }
}

// MARK: - 标准 MCP 工具生态与动态发现管理视图（第4章 4.3/4.4 节）

struct MCPServersSettingsView: View {
    @ObservedObject private var hub = MCPClientHub.shared

    @State private var newServerName: String = ""
    @State private var newServerURL: String = ""
    @State private var newServerToken: String = ""
    @State private var newServerReadOnly: Bool = true
    @State private var isRefreshingAll: Bool = false

    private var enabledServerCount: Int {
        hub.servers.filter(\.isEnabled).count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            overviewHeaderCard
            serversListCard
            addHTTPServerCard

            if !hub.lastCallLog.isEmpty {
                recentToolCallsCard
            }
        }
    }

    private var overviewHeaderCard: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("标准 MCP 工具发现与路由中心")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                Text("基于 JSON-RPC 2.0（initialize / tools/list / tools/call），已启用 \(enabledServerCount) 个 Server，共发现 \(hub.discoveredTools.count) 个工具并自动按相关性暴露给参谋 Agent。")
                    .font(.caption)
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }
            Spacer()
            Button {
                isRefreshingAll = true
                Task {
                    await hub.discoverAllEnabledServers()
                    isRefreshingAll = false
                }
            } label: {
                HStack(spacing: 6) {
                    if isRefreshingAll {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    }
                    Text("刷新发现")
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(AppSurfaceTheme.deepTeal)
            .disabled(isRefreshingAll)
        }
        .padding(20)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    private var serversListCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("已接入 MCP Server 与动态发现工具")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            ForEach(hub.servers) { server in
                let tools = hub.discoveredTools.filter { $0.serverId == server.id }
                let status = hub.serverStatuses[server.id] ?? .idle

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(server.name)
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundStyle(AppSurfaceTheme.primaryText)

                                Text(server.transport == .builtinAdapter ? "内置适配器" : "Streamable HTTP")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppSurfaceTheme.deepTeal)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(AppSurfaceTheme.mintCeladon.opacity(0.2)))

                                if server.isReadOnly {
                                    Text("只读护栏")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.orange)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Color.orange.opacity(0.14)))
                                }
                            }

                            Text(server.endpointURL)
                                .font(.caption2.monospaced())
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                                .lineLimit(1)
                        }

                        Spacer()

                        statusPill(status)

                        Toggle("", isOn: Binding(
                            get: { server.isEnabled },
                            set: { enabled in
                                hub.toggleServer(id: server.id, enabled: enabled)
                                if enabled {
                                    Task { await hub.discoverTools(for: server.id) }
                                }
                            }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()

                        if server.transport == .streamableHTTP {
                            Button {
                                Task { await hub.discoverTools(for: server.id) }
                            } label: {
                                Image(systemName: "arrow.clockwise")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)

                            Button(role: .destructive) {
                                hub.removeServer(id: server.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                        }
                    }

                    if !tools.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(tools) { tool in
                                HStack(alignment: .top, spacing: 8) {
                                    Text(tool.name)
                                        .font(.caption.monospaced().weight(.semibold))
                                        .foregroundStyle(AppSurfaceTheme.deepTeal)
                                    Text(tool.description)
                                        .font(.caption2)
                                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                                        .lineLimit(2)
                                    Spacer()
                                    Text(tool.riskLevel)
                                        .font(.caption2)
                                        .foregroundStyle(tool.riskLevel == "high" ? .red : AppSurfaceTheme.secondaryText)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color.white.opacity(0.58))
                                )
                            }
                        }
                    }
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.black.opacity(0.06), lineWidth: 0.8)
                        )
                )
            }
        }
        .padding(20)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    private var addHTTPServerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("新增外部标准 MCP Server（HTTP JSON-RPC 2.0）")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            HStack(spacing: 10) {
                TextField("名称（如 Notion MCP / Zotero MCP）", text: $newServerName)
                    .textFieldStyle(.roundedBorder)
                TextField("Endpoint URL（如 http://127.0.0.1:8080/mcp）", text: $newServerURL)
                    .textFieldStyle(.roundedBorder)
            }

            HStack(spacing: 12) {
                SecureField("可选 Bearer Token（留空则免鉴权）", text: $newServerToken)
                    .textFieldStyle(.roundedBorder)

                Toggle("只读安全护栏（推荐）", isOn: $newServerReadOnly)
                    .font(.caption)

                Button("添加并发现工具") {
                    let created = hub.addHTTPServer(
                        name: newServerName,
                        endpointURL: newServerURL,
                        authToken: newServerToken,
                        isReadOnly: newServerReadOnly
                    )
                    newServerName = ""
                    newServerURL = ""
                    newServerToken = ""
                    Task {
                        await hub.discoverTools(for: created.id)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(AppSurfaceTheme.deepTeal)
                .disabled(newServerURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    private var recentToolCallsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("近期 MCP 工具执行轨迹")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            ForEach(Array(hub.lastCallLog.prefix(5).enumerated()), id: \.offset) { _, log in
                HStack(spacing: 8) {
                    Image(systemName: log.isError ? "xmark.circle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(log.isError ? .red : .green)
                        .font(.caption)
                    Text("\(log.toolName) (\(log.serverId))")
                        .font(.caption.monospaced().weight(.medium))
                    Spacer()
                    Text("\(log.latencyMs) ms")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
            }
        }
        .padding(20)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    @ViewBuilder
    private func statusPill(_ status: MCPServerConnectionStatus) -> some View {
        switch status {
        case .idle:
            Text("未启用")
                .font(.caption2)
                .foregroundStyle(AppSurfaceTheme.secondaryText)
        case .connecting:
            HStack(spacing: 4) {
                ProgressView().controlSize(.mini)
                Text("发现中").font(.caption2)
            }
        case .connected(let count):
            Text("已发现 \(count) 工具")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.green)
        case .error(let msg):
            Text(msg)
                .font(.caption2)
                .foregroundStyle(.red)
                .lineLimit(1)
        }
    }
}

