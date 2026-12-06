import Foundation
import Combine
#if os(macOS)
import CoreGraphics
import AppKit
import ImageIO
#endif

@MainActor
final class AIVisionCoordinator: ObservableObject {
    static let shared = AIVisionCoordinator()

    @Published var localConnectionState: AIConnectionState = .idle
    @Published var cloudConnectionState: AIConnectionState = .idle
    @Published var discoveredLocalModels: [String] = []
    @Published var latestVerdict: FocusVerdict?
    @Published var isAuditingRunning: Bool = false
    @Published var consecutiveDistractionCount: Int = 0
    @Published var currentExcludedAppActive: String? = nil

    @Published var auditHistory: [FocusVerdict] = []
    @Published var pendingQueueCount: Int = 0

    /// 视觉误判边界集样本库（第1章 1.3 节 边界集 + 第7章 7.5.3 节）
    @Published private(set) var boundaryCases: [AIVisionBoundaryCase] = []

    /// 快慢路径与 Pass^k 可观测性指标（第6章 6.6 节 & 第7章 7.2.2/7.8 节）
    @Published private(set) var fastPathCacheHits: Int = 0
    @Published private(set) var vlmRemoteCalls: Int = 0

    private var auditLoopTask: Task<Void, Never>?
    private var sleepTask: Task<Void, Never>?
    private var workspaceSwitchObserver: NSObjectProtocol?
    private var lastAppSwitchWakeAt: Date = .distantPast
    var secondsSinceLastAppSwitch: TimeInterval { Date().timeIntervalSince(lastAppSwitchWakeAt) }
    private var consecutiveFailureCount: Int = 0
    private var lastFrameFingerprint: UInt64? = nil
    private var lastFrontmostAppName: String? = nil
    private var unsavedSnapshotCount: Int = 0
    private var activeTargetGoal: String = ""

    private let storageFileName = "ai_vision_audit_history.json"
    private let appendOnlyLogFileName = "ai_vision_audit_history.jsonl"
    private let correctionsLogFileName = "ai_vision_corrections.jsonl"
    private let boundaryCasesFileName = "ai_vision_boundary_cases.jsonl"

    private var appSupportDir: URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = appSupport.appendingPathComponent("TodayFocus", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var storageURL: URL? {
        appSupportDir?.appendingPathComponent(storageFileName)
    }

    private init() {
        loadPersistedHistory()
        loadBoundaryCases()
    }

    private func loadPersistedHistory() {
        let decoder = JSONDecoder()
        if let jsonlURL = appSupportDir?.appendingPathComponent(appendOnlyLogFileName),
           let raw = try? String(contentsOf: jsonlURL, encoding: .utf8) {
            let replayed = raw
                .split(separator: "\n")
                .compactMap { line -> FocusVerdict? in
                    guard let d = line.data(using: .utf8) else { return nil }
                    return try? decoder.decode(FocusVerdict.self, from: d)
                }
            if !replayed.isEmpty {
                auditHistory = Array(replayed.suffix(2000))
            }
        }
        if auditHistory.isEmpty,
           let url = storageURL,
           let data = try? Data(contentsOf: url),
           let loaded = try? decoder.decode([FocusVerdict].self, from: data) {
            auditHistory = loaded
        }

        // 叠加只增不改的人工纠偏事件，保持原始 VLM 审计流纯洁不可篡改
        if let corrURL = appSupportDir?.appendingPathComponent(correctionsLogFileName),
           let corrRaw = try? String(contentsOf: corrURL, encoding: .utf8) {
            for line in corrRaw.split(separator: "\n") {
                guard let d = line.data(using: .utf8),
                      let corrected = try? decoder.decode(FocusVerdict.self, from: d),
                      let idx = auditHistory.lastIndex(where: { $0.id == corrected.id }) else { continue }
                auditHistory[idx] = corrected
            }
        }
        latestVerdict = auditHistory.last
    }

    private func loadBoundaryCases() {
        guard let url = appSupportDir?.appendingPathComponent(boundaryCasesFileName),
              let raw = try? String(contentsOf: url, encoding: .utf8) else { return }
        let decoder = JSONDecoder()
        boundaryCases = raw
            .split(separator: "\n")
            .compactMap { line -> AIVisionBoundaryCase? in
                guard let d = line.data(using: .utf8) else { return nil }
                return try? decoder.decode(AIVisionBoundaryCase.self, from: d)
            }
    }

    private func savePersistedHistory() {
        guard let url = storageURL else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        if let data = try? encoder.encode(auditHistory) {
            try? data.write(to: url, options: .atomic)
        }
        unsavedSnapshotCount = 0
    }

    /// 只增不改（Append-only）O(1) 追加单条审计结果到 JSONL 日志，避免每 3 秒重写整个 2000 条大文件
    private func appendVerdictToJSONL(_ verdict: FocusVerdict) {
        guard let url = appSupportDir?.appendingPathComponent(appendOnlyLogFileName),
              let lineData = try? JSONEncoder().encode(verdict),
              var lineStr = String(data: lineData, encoding: .utf8) else { return }
        lineStr += "\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            if let d = lineStr.data(using: .utf8) {
                try? handle.write(contentsOf: d)
            }
        } else {
            try? lineStr.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    // MARK: - 快路径帧指纹与滑窗 `<agent_status>` 构建（第2章 2.6 节 & 第6章 6.6 节）

    /// 计算屏幕图像 64-bit 像素级差异感知指纹（9x8 灰度 dHash，抗轻微像素/压缩抖动；非图像字节自动降级到分桶均值哈希）
    nonisolated static func computeFrameFingerprint(_ data: Data) -> UInt64 {
        #if os(macOS)
        if let dHash = computePixelDHash(data) {
            return dHash
        }
        #endif
        guard data.count >= 128 else { return UInt64(data.count) }
        var bucketSums = [Int](repeating: 0, count: 64)
        let strideStep = max(1, data.count / 512)
        var sampleIdx = 0
        data.withUnsafeBytes { rawBuffer in
            let bytes = rawBuffer.bindMemory(to: UInt8.self)
            var i = 0
            while i < bytes.count {
                bucketSums[sampleIdx % 64] += Int(bytes[i])
                sampleIdx += 1
                i += strideStep
            }
        }
        let avg = bucketSums.reduce(0, +) / 64
        var hash: UInt64 = 0
        for b in 0..<64 {
            if bucketSums[b] >= avg {
                hash |= (1 << UInt64(b))
            }
        }
        return hash
    }

    #if os(macOS)
    /// 使用 CoreGraphics + ImageIO 将截图缩放到 9x8 灰度矩阵并计算相邻像素横向梯度比较（标准 64-bit dHash）
    nonisolated private static func computePixelDHash(_ data: Data) -> UInt64? {
        guard data.count >= 16 else { return nil }
        let prefix = Array(data.prefix(12))
        let isKnownImageFormat =
            (prefix[0] == 0xFF && prefix[1] == 0xD8 && prefix[2] == 0xFF) || // JPEG
            (prefix[0] == 0x89 && prefix[1] == 0x50 && prefix[2] == 0x4E && prefix[3] == 0x47) || // PNG
            (prefix[0] == 0x47 && prefix[1] == 0x49 && prefix[2] == 0x46) || // GIF
            (prefix[0] == 0x42 && prefix[1] == 0x4D) || // BMP
            (prefix[0] == 0x49 && prefix[1] == 0x49) || // TIFF LE
            (prefix[0] == 0x4D && prefix[1] == 0x4D) || // TIFF BE
            (prefix[0] == 0x52 && prefix[1] == 0x49 && prefix[2] == 0x46 && prefix[3] == 0x46) || // WebP
            (prefix[4] == 0x66 && prefix[5] == 0x74 && prefix[6] == 0x79 && prefix[7] == 0x70) // HEIC/AVIF ftyp
        guard isKnownImageFormat,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        let width = 9
        let height = 8
        var pixels = [UInt8](repeating: 0, count: width * height)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return nil
        }
        context.interpolationQuality = .low
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var hash: UInt64 = 0
        var bitIndex: UInt64 = 0
        for y in 0..<height {
            let rowOffset = y * width
            for x in 0..<(width - 1) {
                if pixels[rowOffset + x] > pixels[rowOffset + x + 1] {
                    hash |= (1 << bitIndex)
                }
                bitIndex += 1
            }
        }
        return hash
    }
    #endif

    /// 两个 64-bit 帧指纹之间的汉明距离（0~64）
    nonisolated static func frameFingerprintDistance(_ lhs: UInt64, _ rhs: UInt64) -> Int {
        (lhs ^ rhs).nonzeroBitCount
    }

    /// 从近期用户误判纠偏样本（Boundary Set）提炼动态行为准则，反馈回实时 `<agent_status>`（第9章 9.2.2 节 将经验写成规则）
    func buildBoundaryGuidanceRules(for targetGoal: String = "", frontAppName: String = "", limit: Int = 3) -> String {
        guard !boundaryCases.isEmpty else { return "" }
        let goalTokens = Set(ExamMemoryStore.tokenizeForBM25("\(targetGoal) \(frontAppName)"))
        let scored = boundaryCases.enumerated().map { idx, item -> (item: AIVisionBoundaryCase, score: Int) in
            if goalTokens.isEmpty {
                return (item, idx)
            }
            let itemTokens = Set(ExamMemoryStore.tokenizeForBM25("\(item.targetGoal) \(item.originalActivity) \(item.userCorrectionNote)"))
            let overlap = goalTokens.intersection(itemTokens).count
            return (item, overlap * 100 + idx)
        }
        let topCases = scored.sorted { $0.score > $1.score }.prefix(max(1, limit)).map(\.item)
        let ruleLines = topCases.map { bCase in
            "- 当活动类似「\(bCase.originalActivity)」时参考用户确认规则：\(bCase.userCorrectionNote)"
        }.joined(separator: "\n")
        return "已沉淀边界放行规则:\n\(ruleLines)"
    }

    /// 构建最近 N 个时间片的滑窗轨迹状态栏 `<agent_status>`（含近期时间片 + 从 Boundary Set 提炼的经验规则，降低重复误判）
    func buildRecentTrajectoryStatus(limit: Int = 3, targetGoal: String = "", frontAppName: String = "") -> String {
        let recent = auditHistory.suffix(max(1, limit))
        var parts: [String] = []
        if !recent.isEmpty {
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm:ss"
            let slices = recent.map { v -> String in
                let t = formatter.string(from: v.timestamp)
                let state = v.isFocused ? "专注" : "偏离"
                return "[\(t) \(state): \(v.currentActivity)]"
            }.joined(separator: " -> ")
            parts.append("近期连续轨迹: \(slices) | 连续偏离计数: \(consecutiveDistractionCount)")
        }
        let learnedRules = buildBoundaryGuidanceRules(for: targetGoal, frontAppName: frontAppName)
        if !learnedRules.isEmpty {
            parts.append(learnedRules)
        }
        return parts.joined(separator: "\n")
    }

    // MARK: - 第7章 7.2.2 业务可靠性指标 Pass^k 与误判边界集回流

    /// 计算业务连续可靠性 Pass^k（连续 k 个时间片均保持专注的概率/比例，区别于单次能力上限 Pass@k）
    nonisolated static func computePassPowerK(verdicts: [FocusVerdict], k: Int = 5) -> Double {
        guard !verdicts.isEmpty, k >= 1 else { return 1.0 }
        let p = Double(verdicts.filter(\.isFocused).count) / Double(verdicts.count)
        return pow(p, Double(k))
    }

    var observabilityMetrics: AIVisionObservabilityMetrics {
        let total = auditHistory.count
        let p = total > 0 ? Double(auditHistory.filter(\.isFocused).count) / Double(total) : 1.0
        return AIVisionObservabilityMetrics(
            totalEvaluations: total,
            fastPathCacheHits: fastPathCacheHits,
            vlmRemoteCalls: vlmRemoteCalls,
            falsePositiveCorrections: boundaryCases.count,
            singleStepFocusRate: p,
            passPower5Reliability: Self.computePassPowerK(verdicts: auditHistory, k: 5)
        )
    }

    /// 用户点击“误判纠偏 / 我在查资料”时，修正当前切片并追加至边界集（Boundary Set）
    func recordFalsePositiveCorrection(for verdictId: UUID? = nil, userNote: String = "正常查阅目标相关资料") {
        let targetId = verdictId ?? latestVerdict?.id
        guard let id = targetId,
              let idx = auditHistory.lastIndex(where: { $0.id == id }) else {
            consecutiveDistractionCount = 0
            return
        }
        let original = auditHistory[idx]
        let corrected = FocusVerdict(
            id: original.id,
            isFocused: true,
            confidence: 1.0,
            currentActivity: original.currentActivity,
            reasoning: "用户纠偏确认专注：\(userNote)（原判定：\(original.reasoning)）",
            timestamp: original.timestamp,
            periodStartDate: original.periodStartDate,
            periodEndDate: original.periodEndDate,
            durationSeconds: original.durationSeconds
        )
        auditHistory[idx] = corrected
        if latestVerdict?.id == id {
            latestVerdict = corrected
        }
        consecutiveDistractionCount = 0
        savePersistedHistory()

        // 将纠偏作为独立只增不改事件追加到 corrections 日志，绝不改写原始 VLM 审计 JSONL
        if let corrURL = appSupportDir?.appendingPathComponent(correctionsLogFileName),
           let lineData = try? JSONEncoder().encode(corrected),
           var lineStr = String(data: lineData, encoding: .utf8) {
            lineStr += "\n"
            if let handle = try? FileHandle(forWritingTo: corrURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                if let d = lineStr.data(using: .utf8) {
                    try? handle.write(contentsOf: d)
                }
            } else {
                try? lineStr.write(to: corrURL, atomically: true, encoding: .utf8)
            }
        }

        let boundaryCase = AIVisionBoundaryCase(
            verdictId: original.id,
            targetGoal: activeTargetGoal.isEmpty ? "保持目标专注" : activeTargetGoal,
            originalActivity: original.currentActivity,
            originalReasoning: original.reasoning,
            userCorrectionNote: userNote,
            expectedIsFocused: true
        )
        boundaryCases.append(boundaryCase)
        if let url = appSupportDir?.appendingPathComponent(boundaryCasesFileName),
           let lineData = try? JSONEncoder().encode(boundaryCase),
           var lineStr = String(data: lineData, encoding: .utf8) {
            lineStr += "\n"
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                if let d = lineStr.data(using: .utf8) {
                    try? handle.write(contentsOf: d)
                }
            } else {
                try? lineStr.write(to: url, atomically: true, encoding: .utf8)
            }
        }
    }

    func verdicts(in interval: DateInterval) -> [FocusVerdict] {
        auditHistory.filter { verdict in
            verdict.timestamp >= interval.start && verdict.timestamp < interval.end
        }
    }

    /// 测试本地 Ollama 连通性并拉取模型列表
    func testLocalConnection(hostURLString: String) async {
        guard let url = URL(string: hostURLString) else {
            localConnectionState = .failure(message: "无效的服务地址格式")
            return
        }
        localConnectionState = .checking
        let evaluator = OllamaVisionEvaluator(hostURL: url, modelName: "")
        do {
            let models = try await evaluator.fetchAvailableModels()
            discoveredLocalModels = models
            if models.isEmpty {
                localConnectionState = .success(message: "已连接到 Ollama，但暂未发现模型 (可运行 `ollama run qwen2.5-vl:7b`)")
            } else {
                localConnectionState = .success(message: "已成功连通，检测到 \(models.count) 个可用模型")
            }
        } catch {
            localConnectionState = .failure(message: "连接失败: \(error.localizedDescription)")
        }
    }

    /// 测试云端服务端点与 API Key 验证
    func testCloudConnection(baseURLString: String, apiKey: String, modelName: String) async {
        guard let url = URL(string: baseURLString) else {
            cloudConnectionState = .failure(message: "无效的 API 地址格式")
            return
        }
        cloudConnectionState = .checking
        let evaluator = CloudVisionEvaluator(baseURL: url, apiKey: apiKey, modelName: modelName)
        do {
            _ = try await evaluator.checkHealth()
            cloudConnectionState = .success(message: "连接成功，配置已自动保存并就绪")
        } catch {
            cloudConnectionState = .failure(message: "验证失败: \(error.localizedDescription)")
        }
    }

    /// 启动专注期间的视觉审计（自适应连续时间片承接架构，100% 完整覆盖无盲区）
    func startAuditing(
        preferences: AppPreferences,
        targetGoal: String,
        onDistractionDetected: (@Sendable (FocusVerdict) -> Void)? = nil,
        onFocusRestored: (@Sendable () -> Void)? = nil
    ) {
        stopAuditing()
        guard preferences.aiVisionEnabled else { return }
        #if os(macOS)
        guard CGPreflightScreenCaptureAccess() else {
            _ = CGRequestScreenCaptureAccess()
            return
        }
        #endif

        isAuditingRunning = true
        consecutiveDistractionCount = 0
        consecutiveFailureCount = 0
        activeTargetGoal = targetGoal
        lastFrameFingerprint = nil
        lastFrontmostAppName = nil

        #if os(macOS)
        // 事件驱动唤醒：前台应用切换时立即打断休眠重新评估（节流 >= 1.2s，第6章 6.2 节）
        workspaceSwitchObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isAuditingRunning else { return }
                let now = Date()
                guard now.timeIntervalSince(self.lastAppSwitchWakeAt) >= 1.2 else { return }
                self.lastAppSwitchWakeAt = now
                self.sleepTask?.cancel()
            }
        }
        #endif

        auditLoopTask = Task { [weak self] in
            var periodStart = Date()

            while !Task.isCancelled {
                guard let self else { break }

                let snapshotTime = Date()
                let excludedApps = preferences.aiVisionExcludedApps
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }

                let captureResult = await AIVisionScreenCapturer.captureOptimizedJPEG(
                    maxDimension: 960,
                    excludedAppNames: excludedApps
                )

                guard !Task.isCancelled else { break }

                switch captureResult {
                case .permissionDenied:
                    await self.handlePermissionDenied()
                    return

                case .excludedApp(let appName):
                    let periodEnd = Date()
                    let duration = max(periodEnd.timeIntervalSince(periodStart), 1.0)
                    let spanVerdict = FocusVerdict(
                        isFocused: true,
                        confidence: 1.0,
                        currentActivity: "隐私白名单应用 (\(appName))",
                        reasoning: "属于用户配置的隐私排除名单，自动视为正常心流",
                        timestamp: snapshotTime,
                        periodStartDate: periodStart,
                        periodEndDate: periodEnd,
                        durationSeconds: duration
                    )
                    await self.recordSpanVerdict(
                        spanVerdict,
                        onDistractionDetected: onDistractionDetected,
                        onFocusRestored: onFocusRestored,
                        preferences: preferences
                    )
                    periodStart = periodEnd

                    let interval = max(preferences.aiVisionSamplingIntervalSeconds, 1.0)
                    try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                    continue

                case .failed:
                    let shouldStop = await self.recordFailureAndShouldStop()
                    if shouldStop { return }
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    continue

                case .success(let jpegData):
                    await self.resetFailureCount()

                    // 第6章 6.6 快慢分离：Tier 1 本地帧指纹 + 前台应用状态快路径（0 Token 零延迟）
                    let currFingerprint = Self.computeFrameFingerprint(jpegData)
                    #if os(macOS)
                    let frontAppName = NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
                    #else
                    let frontAppName = ""
                    #endif
                    let isEntertainment = PerceptionExclusionManager.shared.isLikelyEntertainment(
                        appName: frontAppName,
                        windowTitle: "",
                        url: nil
                    )

                    if let prevFP = self.lastFrameFingerprint,
                       let prevVerdict = self.latestVerdict,
                       prevVerdict.isFocused,
                       !isEntertainment,
                       self.lastFrontmostAppName == frontAppName,
                       Self.frameFingerprintDistance(prevFP, currFingerprint) <= 4 {
                        self.fastPathCacheHits += 1
                        let periodEnd = Date()
                        let duration = max(periodEnd.timeIntervalSince(periodStart), 1.0)
                        let fastVerdict = FocusVerdict(
                            isFocused: true,
                            confidence: prevVerdict.confidence,
                            currentActivity: prevVerdict.currentActivity,
                            reasoning: "\(prevVerdict.reasoning) [快路径帧差复用]",
                            timestamp: snapshotTime,
                            periodStartDate: periodStart,
                            periodEndDate: periodEnd,
                            durationSeconds: duration
                        )
                        await self.recordSpanVerdict(
                            fastVerdict,
                            onDistractionDetected: onDistractionDetected,
                            onFocusRestored: onFocusRestored,
                            preferences: preferences
                        )
                        periodStart = periodEnd
                        let configuredInterval = max(preferences.aiVisionSamplingIntervalSeconds, 1.0)
                        await self.interruptibleSleep(seconds: configuredInterval)
                        continue
                    }

                    guard let evaluator = await self.makeEvaluator(preferences: preferences) else {
                        await self.interruptibleSleep(seconds: 2.0)
                        continue
                    }

                    do {
                        self.vlmRemoteCalls += 1
                        let trajectoryStatus = self.buildRecentTrajectoryStatus(
                            limit: 3,
                            targetGoal: targetGoal,
                            frontAppName: frontAppName
                        )
                        var verdict = try await evaluator.evaluate(
                            screenshotJPEG: jpegData,
                            targetGoal: targetGoal,
                            timestamp: snapshotTime,
                            recentTrajectoryStatus: trajectoryStatus
                        )

                        guard !Task.isCancelled else { break }

                        self.lastFrameFingerprint = currFingerprint
                        self.lastFrontmostAppName = frontAppName

                        // 关键：时间片无缝连续承接，完整覆盖这期间所有耗时（100% 连贯，无盲区丢失）
                        let periodEnd = Date()
                        let duration = max(periodEnd.timeIntervalSince(periodStart), 1.0)
                        verdict.periodStartDate = periodStart
                        verdict.periodEndDate = periodEnd
                        verdict.durationSeconds = duration

                        await self.recordSpanVerdict(
                            verdict,
                            onDistractionDetected: onDistractionDetected,
                            onFocusRestored: onFocusRestored,
                            preferences: preferences
                        )

                        // 推进时间片起点为当前结束点
                        periodStart = periodEnd

                        // 节流保护 + 本地调度器让步倍率：当参谋实时对话等高优任务排队时拉长采样休眠避免争抢
                        let configuredInterval = max(preferences.aiVisionSamplingIntervalSeconds, 1.0)
                        let endpointURL: URL? = preferences.aiVisionEngineType == "cloud"
                            ? URL(string: preferences.aiVisionCloudBaseURL)
                            : URL(string: preferences.aiVisionLocalHost)
                        let multiplier = await LocalModelScheduler.shared.recommendedLowPriorityIntervalMultiplier(for: endpointURL)
                        let targetInterval = configuredInterval * multiplier
                        if duration < targetInterval {
                            let sleepRemaining = targetInterval - duration
                            await self.interruptibleSleep(seconds: sleepRemaining)
                        }
                    } catch {
                        print("[AIVisionCoordinator] ❌ 研判请求异常: \(error)")
                        await self.interruptibleSleep(seconds: 2.0)
                    }
                }
            }
        }
    }

    private func interruptibleSleep(seconds: TimeInterval) async {
        guard seconds > 0, !Task.isCancelled else { return }
        let task: Task<Void, Never> = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        }
        sleepTask = task
        await task.value
        if sleepTask == task {
            sleepTask = nil
        }
    }

    /// 停止审计循环并清理状态
    func stopAuditing() {
        sleepTask?.cancel()
        sleepTask = nil
        auditLoopTask?.cancel()
        auditLoopTask = nil
        #if os(macOS)
        if let observer = workspaceSwitchObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            workspaceSwitchObserver = nil
        }
        #endif

        if unsavedSnapshotCount > 0 {
            savePersistedHistory()
        }

        isAuditingRunning = false
        pendingQueueCount = 0
        consecutiveDistractionCount = 0
        consecutiveFailureCount = 0
        currentExcludedAppActive = nil
        lastFrameFingerprint = nil
        lastFrontmostAppName = nil
    }

    private func recordSpanVerdict(
        _ verdict: FocusVerdict,
        onDistractionDetected: (@Sendable (FocusVerdict) -> Void)?,
        onFocusRestored: (@Sendable () -> Void)?,
        preferences: AppPreferences
    ) {
        latestVerdict = verdict
        currentExcludedAppActive = nil
        auditHistory.append(verdict)
        if auditHistory.count > 2000 {
            auditHistory.removeFirst(auditHistory.count - 2000)
        }

        // 只增不改 O(1) 追加单条 JSONL，快照文件按阈值或状态跳变节流写入
        appendVerdictToJSONL(verdict)
        unsavedSnapshotCount += 1
        if unsavedSnapshotCount >= 5 || !verdict.isFocused {
            savePersistedHistory()
        }

        let startStr = verdict.periodStartDate?.formatted(date: .omitted, time: .standard) ?? ""
        let endStr = verdict.periodEndDate?.formatted(date: .omitted, time: .standard) ?? ""
        let durationSec = Int(verdict.durationSeconds ?? 0)
        print("[AIVisionCoordinator] ⏱️ 连续时间片 [\(startStr) - \(endStr) (\(durationSec)s)]: isFocused=\(verdict.isFocused), activity=\(verdict.currentActivity)")

        if !verdict.isFocused {
            consecutiveDistractionCount += 1
            if consecutiveDistractionCount >= preferences.aiVisionDebounceThreshold {
                onDistractionDetected?(verdict)
            }
        } else {
            let wasDistracted = consecutiveDistractionCount >= preferences.aiVisionDebounceThreshold
            consecutiveDistractionCount = 0
            if wasDistracted {
                onFocusRestored?()
            }
        }
    }

    private func handlePermissionDenied() {
        stopAuditing()
    }

    private func recordFailureAndShouldStop() -> Bool {
        consecutiveFailureCount += 1
        if consecutiveFailureCount >= 3 {
            stopAuditing()
            return true
        }
        return false
    }

    private func resetFailureCount() {
        consecutiveFailureCount = 0
    }

    private func makeEvaluator(preferences: AppPreferences) -> (any FocusVisionEvaluator)? {
        if preferences.aiVisionEngineType == "cloud" {
            guard let url = URL(string: preferences.aiVisionCloudBaseURL) else { return nil }
            return CloudVisionEvaluator(
                baseURL: url,
                apiKey: preferences.aiVisionCloudAPIKey,
                modelName: preferences.aiVisionCloudModel
            )
        } else {
            guard let url = URL(string: preferences.aiVisionLocalHost) else { return nil }
            return OllamaVisionEvaluator(
                hostURL: url,
                modelName: preferences.aiVisionLocalModel
            )
        }
    }
}
