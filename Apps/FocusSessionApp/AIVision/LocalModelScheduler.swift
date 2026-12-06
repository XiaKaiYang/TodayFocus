import Foundation

/// 单端点 LLM 调用优先级（借鉴 Linger Model Scheduling 抢占队列与软上限预留设计）
public enum ModelWorkPriority: Int, Comparable, Sendable, CaseIterable {
    case toolApproval = 0
    case interactiveChat = 1
    case visionAudit = 2
    case briefingScan = 3
    case backgroundMaintenance = 4

    public static func < (lhs: ModelWorkPriority, rhs: ModelWorkPriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var isInteractiveFastLane: Bool {
        self <= .interactiveChat
    }
}

/// 单个推理端点的自适应并发与拥塞快照
public struct EndpointSchedulerSnapshot: Sendable, Equatable {
    public var endpointKey: String
    public var hardLimit: Int
    public var softLimit: Int
    public var activeCount: Int
    public var waitingCount: Int
    public var totalCompleted: Int
    public var totalTimeoutsOrOverloads: Int
    public var lastLatencyMs: Int
}

/// 统一的本地与云端 LLM 请求调度器（优先级队列 + AIMD 自适应并发 + 软上限快速通道 + 排队不计入超时）
public actor LocalModelScheduler {
    public static let shared = LocalModelScheduler()

    private struct Waiter {
        let id: UUID
        let priority: ModelWorkPriority
        let enqueueSeq: UInt64
        let continuation: CheckedContinuation<Void, Error>
    }

    private struct EndpointState {
        var isLocal: Bool
        var hardLimit: Int
        var maxLimit: Int
        var activeCount: Int = 0
        var activePriorities: [UUID: ModelWorkPriority] = [:]
        var waiters: [Waiter] = []
        var baselineMsPerCall: Double? = nil
        var consecutiveFastCompletions: Int = 0
        var lastBackoffAt: Date = .distantPast
        var cooldownSeconds: TimeInterval = 60
        var lastBlockedRaiseLimit: Int? = nil
        var blockedRaiseCooldownUntil: Date = .distantPast
        var totalCompleted: Int = 0
        var totalOverloads: Int = 0
        var lastLatencyMs: Int = 0

        var softLimit: Int {
            isLocal ? max(1, hardLimit - 1) : hardLimit
        }
    }

    private var endpoints: [String: EndpointState] = [:]
    private var nextSeq: UInt64 = 0

    public init() {}

    /// 归一化端点 Key（同 host:port 共享同一队列与显存预算）
    public static func endpointKey(for url: URL?) -> String {
        guard let url else { return "default-local" }
        let scheme = (url.scheme ?? "http").lowercased()
        let host = (url.host ?? "127.0.0.1").lowercased()
        if let port = url.port {
            return "\(scheme)://\(host):\(port)"
        }
        return "\(scheme)://\(host)"
    }

    public static func isLocalEndpoint(_ endpointKey: String) -> Bool {
        let lower = endpointKey.lowercased()
        return lower.contains("127.0.0.1") ||
            lower.contains("localhost") ||
            lower.contains("[::1]") ||
            lower.contains(".local")
    }

    private func ensureState(for key: String) -> EndpointState {
        if let existing = endpoints[key] {
            return existing
        }
        let local = Self.isLocalEndpoint(key)
        // 本地模型受统一内存与 GPU 并发约束，默认起步 hardLimit=2（保留 1 个互动快车道），上限 3；云端上限 6
        let state = EndpointState(
            isLocal: local,
            hardLimit: local ? 2 : 4,
            maxLimit: local ? 3 : 6
        )
        endpoints[key] = state
        return state
    }

    /// 申请执行槽位（按优先级与入队序号排队，等待时间不计入后续 URLRequest 超时）
    public func acquireSlot(endpointKey: String, priority: ModelWorkPriority) async throws -> UUID {
        try Task.checkCancellation()
        var state = ensureState(for: endpointKey)

        if canStart(priority: priority, in: state) {
            let token = UUID()
            state.activeCount += 1
            state.activePriorities[token] = priority
            endpoints[endpointKey] = state
            return token
        }

        let waiterID = UUID()
        nextSeq += 1
        let seq = nextSeq

        do {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    var current = self.ensureState(for: endpointKey)
                    if self.canStart(priority: priority, in: current) {
                        current.activeCount += 1
                        current.activePriorities[waiterID] = priority
                        self.endpoints[endpointKey] = current
                        continuation.resume()
                        return
                    }
                    current.waiters.append(
                        Waiter(id: waiterID, priority: priority, enqueueSeq: seq, continuation: continuation)
                    )
                    self.endpoints[endpointKey] = current
                }
            } onCancel: {
                Task {
                    await self.cancelWaiter(endpointKey: endpointKey, waiterID: waiterID)
                }
            }
        } catch {
            releaseIfClaimedOnCancel(endpointKey: endpointKey, token: waiterID)
            throw error
        }

        return waiterID
    }

    private func cancelWaiter(endpointKey: String, waiterID: UUID) {
        guard var state = endpoints[endpointKey],
              let idx = state.waiters.firstIndex(where: { $0.id == waiterID }) else { return }
        let removed = state.waiters.remove(at: idx)
        endpoints[endpointKey] = state
        removed.continuation.resume(throwing: CancellationError())
    }

    private func releaseIfClaimedOnCancel(endpointKey: String, token: UUID) {
        guard var state = endpoints[endpointKey],
              state.activePriorities.removeValue(forKey: token) != nil else { return }
        state.activeCount = max(0, state.activeCount - 1)
        wakeEligibleWaiters(endpointKey: endpointKey, state: &state)
    }

    /// 归还执行槽位并记录真实耗时与拥塞信号（触发 AIMD 自适应升降与高优唤醒）
    public func releaseSlot(
        endpointKey: String,
        token: UUID,
        latencyMs: Int,
        overloadedOrTimedOut: Bool
    ) {
        var state = ensureState(for: endpointKey)
        if state.activePriorities.removeValue(forKey: token) != nil {
            state.activeCount = max(0, state.activeCount - 1)
        }
        state.lastLatencyMs = max(0, latencyMs)
        state.totalCompleted += 1

        let now = Date()
        if overloadedOrTimedOut {
            state.totalOverloads += 1
            state.consecutiveFastCompletions = 0
            let prevLimit = state.hardLimit
            state.hardLimit = max(1, state.hardLimit / 2)
            state.lastBackoffAt = now
            state.lastBlockedRaiseLimit = prevLimit
            state.blockedRaiseCooldownUntil = now.addingTimeInterval(min(1800, state.cooldownSeconds))
            state.cooldownSeconds = min(1800, state.cooldownSeconds * 2)
        } else if latencyMs > 0 {
            let lat = Double(latencyMs)
            if let base = state.baselineMsPerCall {
                state.baselineMsPerCall = base * 0.8 + lat * 0.2
                if state.isLocal && lat > base * 2.2 && state.hardLimit > 1 {
                    state.hardLimit = max(1, state.hardLimit - 1)
                    state.consecutiveFastCompletions = 0
                } else if lat <= base * 1.35 && state.hardLimit < state.maxLimit {
                    state.consecutiveFastCompletions += 1
                    let blockedLimit = state.lastBlockedRaiseLimit
                    let canProbeNext = blockedLimit == nil ||
                        (state.hardLimit + 1) < blockedLimit! ||
                        now >= state.blockedRaiseCooldownUntil
                    if state.consecutiveFastCompletions >= 4 &&
                        canProbeNext &&
                        now.timeIntervalSince(state.lastBackoffAt) >= 60 {
                        state.hardLimit = min(state.maxLimit, state.hardLimit + 1)
                        state.consecutiveFastCompletions = 0
                    }
                }
            } else {
                state.baselineMsPerCall = lat
            }
        }

        wakeEligibleWaiters(endpointKey: endpointKey, state: &state)
    }

    private func wakeEligibleWaiters(endpointKey: String, state: inout EndpointState) {
        var toResume: [CheckedContinuation<Void, Error>] = []
        while !state.waiters.isEmpty {
            let sortedIndices = state.waiters.indices.sorted { lhs, rhs in
                let a = state.waiters[lhs]
                let b = state.waiters[rhs]
                if a.priority != b.priority {
                    return a.priority < b.priority
                }
                return a.enqueueSeq < b.enqueueSeq
            }
            guard let bestIdx = sortedIndices.first else { break }
            let candidate = state.waiters[bestIdx]
            guard canStart(priority: candidate.priority, in: state) else { break }
            state.waiters.remove(at: bestIdx)
            state.activeCount += 1
            state.activePriorities[candidate.id] = candidate.priority
            toResume.append(candidate.continuation)
        }
        endpoints[endpointKey] = state
        for cont in toResume {
            cont.resume()
        }
    }

    private func canStart(priority: ModelWorkPriority, in state: EndpointState) -> Bool {
        if priority.isInteractiveFastLane {
            return state.activeCount < state.hardLimit
        }
        // 非互动低优任务受 softLimit 限制；一旦有高优互动请求在排队，本地低优请求自动让步
        let interactiveWaiting = state.waiters.contains { $0.priority.isInteractiveFastLane }
        if interactiveWaiting && state.isLocal {
            return false
        }
        return state.activeCount < state.softLimit
    }

    /// 供视觉周期巡检等低优方查询当前是否存在高优交互正在占用/等待本地模型
    public func hasPendingInteractiveWork(for url: URL?) -> Bool {
        let key = Self.endpointKey(for: url)
        guard let state = endpoints[key] else { return false }
        let waiterInteractive = state.waiters.contains { $0.priority.isInteractiveFastLane }
        let activeInteractive = state.activePriorities.values.contains { $0.isInteractiveFastLane }
        return waiterInteractive || activeInteractive
    }

    /// 返回推荐的低优采样倍率（当本地拥塞/退避时适当降频，防止堆积）
    public func recommendedLowPriorityIntervalMultiplier(for url: URL?) -> Double {
        let key = Self.endpointKey(for: url)
        guard let state = endpoints[key], state.isLocal else { return 1.0 }
        if hasPendingInteractiveWork(for: url) {
            return 2.5
        }
        if Date() < state.blockedRaiseCooldownUntil && state.hardLimit == 1 {
            return 1.5
        }
        return 1.0
    }

    public func snapshot(for url: URL?) -> EndpointSchedulerSnapshot {
        let key = Self.endpointKey(for: url)
        let s = ensureState(for: key)
        return EndpointSchedulerSnapshot(
            endpointKey: key,
            hardLimit: s.hardLimit,
            softLimit: s.softLimit,
            activeCount: s.activeCount,
            waitingCount: s.waiters.count,
            totalCompleted: s.totalCompleted,
            totalTimeoutsOrOverloads: s.totalOverloads,
            lastLatencyMs: s.lastLatencyMs
        )
    }

    /// 统一调度并执行带退避重试的 LLM HTTP 请求（排队时长不消耗超时预算）
    public func performURLRequest(
        _ request: URLRequest,
        priority: ModelWorkPriority = .briefingScan,
        maxRetries: Int = 2,
        session: URLSession = .shared
    ) async throws -> (Data, URLResponse) {
        let key = Self.endpointKey(for: request.url)
        let token = try await acquireSlot(endpointKey: key, priority: priority)
        let execStart = Date()
        var hitOverload = false
        var attempt = 0

        do {
            while true {
                do {
                    let (data, response) = try await session.data(for: request)
                    if let http = response as? HTTPURLResponse,
                       [429, 502, 503, 504].contains(http.statusCode) {
                        hitOverload = true
                        if attempt < maxRetries {
                            attempt += 1
                            let backoffNs = UInt64(pow(2.0, Double(attempt - 1)) * 700_000_000)
                            try await Task.sleep(nanoseconds: backoffNs)
                            continue
                        }
                    }
                    let latencyMs = Int(Date().timeIntervalSince(execStart) * 1000)
                    releaseSlot(endpointKey: key, token: token, latencyMs: latencyMs, overloadedOrTimedOut: hitOverload)
                    return (data, response)
                } catch let err as URLError where
                    (err.code == .timedOut || err.code == .networkConnectionLost || err.code == .cannotConnectToHost) {
                    hitOverload = true
                    if attempt < maxRetries {
                        attempt += 1
                        let backoffNs = UInt64(pow(2.0, Double(attempt - 1)) * 600_000_000)
                        try await Task.sleep(nanoseconds: backoffNs)
                        continue
                    }
                    throw err
                }
            }
        } catch {
            let latencyMs = Int(Date().timeIntervalSince(execStart) * 1000)
            releaseSlot(endpointKey: key, token: token, latencyMs: latencyMs, overloadedOrTimedOut: true)
            throw error
        }
    }
}
