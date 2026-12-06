import AppKit
import Combine
import Foundation
import SwiftUI
@preconcurrency import UserNotifications

// MARK: - Health Reminder Types & Records

enum HealthReminderType: String, Codable, CaseIterable, Identifiable {
    case kegel
    case water

    var id: String { rawValue }

    var title: String {
        switch self {
        case .kegel: return "提肛健康提醒"
        case .water: return "喝水健康提醒"
        }
    }

    var icon: String {
        switch self {
        case .kegel: return "💪"
        case .water: return "💧"
        }
    }

    var completeActionTitle: String {
        switch self {
        case .kegel: return "已经提纲"
        case .water: return "已经喝水"
        }
    }

    var defaultBody: String {
        switch self {
        case .kegel: return "久坐容易导致盆底肌疲劳，跟着节奏收缩放松 10~15 次吧！"
        case .water: return "喝一杯温水，促进新陈代谢，让思维更清晰、专注更持久！"
        }
    }
}

enum HealthReminderAction: String, Codable {
    case completed
    case snoozed
    case skipped
}

struct HealthReminderRecord: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var type: HealthReminderType
    var action: HealthReminderAction
    var timestamp: Date
    var scheduledIntervalMinutes: Int
    var actualElapsedMinutes: Int?
    var snoozeCount: Int
}

struct HealthReminderPrompt: Identifiable, Equatable {
    var id: UUID = UUID()
    var type: HealthReminderType
    var fireDate: Date
    var snoozeCount: Int
    var habitInsightText: String
    var bodyText: String
}

// MARK: - Health Reminder Manager

@MainActor
final class HealthReminderManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {

    // MARK: - Notification Identifiers

    private enum NotificationID {
        static let kegel = "health.kegel"
        static let water = "health.water"
    }

    private enum NotificationCategory {
        static let kegel = "HEALTH_REMINDER_KEGEL"
        static let water = "HEALTH_REMINDER_WATER"
    }

    private enum NotificationAction {
        static let completeKegel = "ACTION_COMPLETE_KEGEL"
        static let completeWater = "ACTION_COMPLETE_WATER"
        static let snooze = "ACTION_SNOOZE"
    }

    // MARK: - Published State

    @Published private(set) var notificationPermissionGranted = false
    @Published private(set) var promptQueue: [HealthReminderPrompt] = []
    @Published private(set) var records: [HealthReminderRecord] = []
    @Published private(set) var nextKegelFireDate: Date? = nil
    @Published private(set) var nextWaterFireDate: Date? = nil

    var activePrompt: HealthReminderPrompt? {
        promptQueue.first
    }

    // MARK: - Private State

    private let preferencesStore: AppPreferencesStore
    private var cancellables = Set<AnyCancellable>()
    private var tickerTimer: Timer?

    // MARK: - Init

    init(preferencesStore: AppPreferencesStore) {
        self.preferencesStore = preferencesStore
        super.init()

        loadRecords()
        setupNotificationCenter()
        startTicker()
        requestPermissionIfNeeded()

        preferencesStore.$preferences
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] prefs in
                self?.syncSchedules(with: prefs)
            }
            .store(in: &cancellables)
    }

    // MARK: - Setup & Permissions

    private func setupNotificationCenter() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let completeKegelAction = UNNotificationAction(
            identifier: NotificationAction.completeKegel,
            title: "已经提纲",
            options: [.foreground]
        )
        let completeWaterAction = UNNotificationAction(
            identifier: NotificationAction.completeWater,
            title: "已经喝水",
            options: [.foreground]
        )
        let snoozeAction = UNNotificationAction(
            identifier: NotificationAction.snooze,
            title: "稍后 5 分钟",
            options: []
        )

        let kegelCategory = UNNotificationCategory(
            identifier: NotificationCategory.kegel,
            actions: [completeKegelAction, snoozeAction],
            intentIdentifiers: [],
            options: []
        )
        let waterCategory = UNNotificationCategory(
            identifier: NotificationCategory.water,
            actions: [completeWaterAction, snoozeAction],
            intentIdentifiers: [],
            options: []
        )

        center.setNotificationCategories([kegelCategory, waterCategory])
    }

    nonisolated func requestPermissionIfNeeded() {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            Task { @MainActor [weak self] in
                switch settings.authorizationStatus {
                case .notDetermined:
                    let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
                    self?.notificationPermissionGranted = granted
                    if granted, let prefs = self?.preferencesStore.preferences {
                        self?.syncSchedules(with: prefs)
                    }
                case .authorized, .provisional:
                    self?.notificationPermissionGranted = true
                    if let prefs = self?.preferencesStore.preferences {
                        self?.syncSchedules(with: prefs)
                    }
                default:
                    self?.notificationPermissionGranted = false
                }
            }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge, .list])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let actionId = response.actionIdentifier
        let categoryId = response.notification.request.content.categoryIdentifier
        Task { @MainActor in
            self.handleNotificationResponse(categoryId: categoryId, actionId: actionId)
        }
        completionHandler()
    }

    private func handleNotificationResponse(categoryId: String, actionId: String) {
        if actionId == NotificationAction.completeKegel || (categoryId == NotificationCategory.kegel && actionId == UNNotificationDefaultActionIdentifier) {
            recordCompletion(type: .kegel, snoozeCount: 0)
        } else if actionId == NotificationAction.completeWater || (categoryId == NotificationCategory.water && actionId == UNNotificationDefaultActionIdentifier) {
            recordCompletion(type: .water, snoozeCount: 0)
        } else if actionId == NotificationAction.snooze {
            if categoryId == NotificationCategory.kegel {
                snooze(type: .kegel, snoozeCount: 1)
            } else {
                snooze(type: .water, snoozeCount: 1)
            }
        }
    }

    // MARK: - Ticker Engine

    private func startTicker() {
        tickerTimer?.invalidate()
        let timer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleTick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        tickerTimer = timer
    }

    private func handleTick() {
        let now = Date()

        if preferencesStore.preferences.kegelReminderEnabled,
           let fireDate = nextKegelFireDate,
           now >= fireDate {
            nextKegelFireDate = nil
            preferencesStore.updateNextKegelFireTimestamp(nil)
            fireKegelReminder()
        }

        if preferencesStore.preferences.waterReminderEnabled,
           let fireDate = nextWaterFireDate,
           now >= fireDate {
            nextWaterFireDate = nil
            preferencesStore.updateNextWaterFireTimestamp(nil)
            fireWaterReminder()
        }
    }

    // MARK: - Scheduling

    private func computeNextFireDate(
        type: HealthReminderType,
        baseIntervalMinutes: Int,
        savedTimestamp: Double?,
        initialGraceSeconds: TimeInterval
    ) -> Date {
        let now = Date()

        // 1. If we have a saved scheduled fire date from previous session
        if let savedTimestamp {
            let savedDate = Date(timeIntervalSince1970: savedTimestamp)
            if savedDate <= now {
                // Due in the past while app was closed or overdue -> trigger shortly after launch!
                return now.addingTimeInterval(initialGraceSeconds)
            } else {
                return savedDate
            }
        }

        // 2. Check last completion date
        let targetInterval = adaptiveIntervalMinutes(for: type)
        if let lastCompletion = lastCompletionDate(for: type) {
            let elapsedMinutes = now.timeIntervalSince(lastCompletion) / 60.0
            if elapsedMinutes >= Double(targetInterval) {
                // Overdue since last completion -> trigger shortly after launch!
                return now.addingTimeInterval(initialGraceSeconds)
            } else {
                let remainingSeconds = Double(targetInterval * 60) - now.timeIntervalSince(lastCompletion)
                return now.addingTimeInterval(max(initialGraceSeconds, remainingSeconds))
            }
        }

        // 3. First time / no completions today:
        // "即使没有进行专注，只要软件打开就要进行提肛运动和喝水提醒"
        if todayCount(for: type) == 0 {
            return now.addingTimeInterval(initialGraceSeconds)
        } else {
            return now.addingTimeInterval(TimeInterval(targetInterval * 60))
        }
    }

    func syncSchedules(with prefs: AppPreferences) {
        if prefs.kegelReminderEnabled {
            if nextKegelFireDate == nil {
                let date = computeNextFireDate(
                    type: .kegel,
                    baseIntervalMinutes: prefs.kegelReminderIntervalMinutes,
                    savedTimestamp: prefs.nextKegelFireTimestamp,
                    initialGraceSeconds: 12.0
                )
                nextKegelFireDate = date
                let ts = date.timeIntervalSince1970
                if prefs.nextKegelFireTimestamp != ts {
                    preferencesStore.updateNextKegelFireTimestamp(ts)
                }
            }
        } else {
            nextKegelFireDate = nil
            if prefs.nextKegelFireTimestamp != nil {
                preferencesStore.updateNextKegelFireTimestamp(nil)
            }
            promptQueue.removeAll { $0.type == .kegel }
        }

        if prefs.waterReminderEnabled {
            if nextWaterFireDate == nil {
                let date = computeNextFireDate(
                    type: .water,
                    baseIntervalMinutes: prefs.waterReminderIntervalMinutes,
                    savedTimestamp: prefs.nextWaterFireTimestamp,
                    initialGraceSeconds: 3.0
                )
                nextWaterFireDate = date
                let ts = date.timeIntervalSince1970
                if prefs.nextWaterFireTimestamp != ts {
                    preferencesStore.updateNextWaterFireTimestamp(ts)
                }
            }
        } else {
            nextWaterFireDate = nil
            if prefs.nextWaterFireTimestamp != nil {
                preferencesStore.updateNextWaterFireTimestamp(nil)
            }
            promptQueue.removeAll { $0.type == .water }
        }
    }

    // MARK: - Fire Reminders

    private func ensureAppVisibleAndFront() {
        NSApp.requestUserAttention(.criticalRequest)
        for window in NSApp.windows where window.canBecomeMain {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            window.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    private func fireKegelReminder(snoozeCount: Int = 0) {
        playChime()
        ensureAppVisibleAndFront()
        deliverNotification(
            identifier: NotificationID.kegel,
            category: NotificationCategory.kegel,
            title: "💪 提肛健康提醒",
            body: HealthReminderType.kegel.defaultBody
        )
        let prompt = HealthReminderPrompt(
            type: .kegel,
            fireDate: Date(),
            snoozeCount: snoozeCount,
            habitInsightText: habitSummaryText(for: .kegel),
            bodyText: HealthReminderType.kegel.defaultBody
        )
        if !promptQueue.contains(where: { $0.type == .kegel }) {
            promptQueue.append(prompt)
        }
    }

    private func fireWaterReminder(snoozeCount: Int = 0) {
        playChime()
        ensureAppVisibleAndFront()
        deliverNotification(
            identifier: NotificationID.water,
            category: NotificationCategory.water,
            title: "💧 喝水健康提醒",
            body: HealthReminderType.water.defaultBody
        )
        let prompt = HealthReminderPrompt(
            type: .water,
            fireDate: Date(),
            snoozeCount: snoozeCount,
            habitInsightText: habitSummaryText(for: .water),
            bodyText: HealthReminderType.water.defaultBody
        )
        if !promptQueue.contains(where: { $0.type == .water }) {
            promptQueue.append(prompt)
        }
    }

    func triggerTestReminder(type: HealthReminderType) {
        if type == .kegel {
            fireKegelReminder(snoozeCount: 0)
        } else {
            fireWaterReminder(snoozeCount: 0)
        }
    }

    private func playChime() {
        if let sound = NSSound(named: "Glass") {
            sound.play()
        } else {
            NSSound.beep()
        }
    }

    private func deliverNotification(identifier: String, category: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = category
        content.sound = .default

        let requestID = "\(identifier).\(Int(Date().timeIntervalSince1970))"
        let request = UNNotificationRequest(identifier: requestID, content: content, trigger: nil)

        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                print("[HealthReminderManager] Notification delivery failed: \(error)")
            }
        }
    }

    // MARK: - User Action Handling & Habit Memory

    func recordCompletion(type: HealthReminderType, snoozeCount: Int) {
        let previousCompletion = lastCompletionDate(for: type)
        let elapsedMinutes: Int? = previousCompletion.map {
            max(1, Int(Date().timeIntervalSince($0) / 60))
        }

        let baseInterval = type == .kegel
            ? preferencesStore.preferences.kegelReminderIntervalMinutes
            : preferencesStore.preferences.waterReminderIntervalMinutes

        let record = HealthReminderRecord(
            type: type,
            action: .completed,
            timestamp: Date(),
            scheduledIntervalMinutes: baseInterval,
            actualElapsedMinutes: elapsedMinutes,
            snoozeCount: snoozeCount
        )

        addRecord(record)

        // Reschedule next reminder starting from THIS moment (habit-adaptive interval)
        let nextInterval = adaptiveIntervalMinutes(for: type)
        let fireDate = Date().addingTimeInterval(TimeInterval(nextInterval * 60))
        if type == .kegel {
            nextKegelFireDate = fireDate
            preferencesStore.updateNextKegelFireTimestamp(fireDate.timeIntervalSince1970)
        } else {
            nextWaterFireDate = fireDate
            preferencesStore.updateNextWaterFireTimestamp(fireDate.timeIntervalSince1970)
        }

        promptQueue.removeAll { $0.type == type }
    }

    func snooze(type: HealthReminderType, snoozeCount: Int, minutes: Int = 5) {
        let baseInterval = type == .kegel
            ? preferencesStore.preferences.kegelReminderIntervalMinutes
            : preferencesStore.preferences.waterReminderIntervalMinutes

        let record = HealthReminderRecord(
            type: type,
            action: .snoozed,
            timestamp: Date(),
            scheduledIntervalMinutes: baseInterval,
            actualElapsedMinutes: nil,
            snoozeCount: snoozeCount + 1
        )
        addRecord(record)

        let fireDate = Date().addingTimeInterval(TimeInterval(minutes * 60))
        if type == .kegel {
            nextKegelFireDate = fireDate
            preferencesStore.updateNextKegelFireTimestamp(fireDate.timeIntervalSince1970)
        } else {
            nextWaterFireDate = fireDate
            preferencesStore.updateNextWaterFireTimestamp(fireDate.timeIntervalSince1970)
        }

        promptQueue.removeAll { $0.type == type }
    }

    func skip(type: HealthReminderType) {
        let nextInterval = adaptiveIntervalMinutes(for: type)
        let fireDate = Date().addingTimeInterval(TimeInterval(nextInterval * 60))
        if type == .kegel {
            nextKegelFireDate = fireDate
            preferencesStore.updateNextKegelFireTimestamp(fireDate.timeIntervalSince1970)
        } else {
            nextWaterFireDate = fireDate
            preferencesStore.updateNextWaterFireTimestamp(fireDate.timeIntervalSince1970)
        }

        promptQueue.removeAll { $0.type == type }
    }

    // MARK: - Habit Learning & Statistics

    func todayCount(for type: HealthReminderType) -> Int {
        let calendar = Calendar.current
        return records.filter {
            $0.type == type && $0.action == .completed && calendar.isDateInToday($0.timestamp)
        }.count
    }

    func lastCompletionDate(for type: HealthReminderType) -> Date? {
        records.filter { $0.type == type && $0.action == .completed }
            .sorted { $0.timestamp > $1.timestamp }
            .first?.timestamp
    }

    func averageIntervalMinutes(for type: HealthReminderType) -> Int? {
        let completions = records.filter { $0.type == type && $0.action == .completed }
        let elapsed = completions.compactMap { $0.actualElapsedMinutes }
        guard !elapsed.isEmpty else { return nil }
        return elapsed.reduce(0, +) / elapsed.count
    }

    func adaptiveIntervalMinutes(for type: HealthReminderType) -> Int {
        let base = type == .kegel
            ? preferencesStore.preferences.kegelReminderIntervalMinutes
            : preferencesStore.preferences.waterReminderIntervalMinutes

        guard preferencesStore.preferences.healthReminderAdaptiveEnabled else {
            return base
        }

        let completions = records.filter { $0.type == type && $0.action == .completed }
        guard !completions.isEmpty else {
            return base
        }

        let recent = Array(completions.suffix(8))
        let elapsed = recent.compactMap { $0.actualElapsedMinutes }
        let recentSnoozes = recent.map { $0.snoozeCount }
        let avgSnooze = Double(recentSnoozes.reduce(0, +)) / Double(recent.count)

        var targetInterval = Double(base)
        if !elapsed.isEmpty {
            let avgElapsed = Double(elapsed.reduce(0, +)) / Double(elapsed.count)
            // Weight 60% baseline user preference, 40% user habit
            targetInterval = (Double(base) * 0.6) + (avgElapsed * 0.4)
        }

        if avgSnooze > 0.5 {
            targetInterval += min(15.0, avgSnooze * 5.0)
        }

        let rounded = Int(round(targetInterval))
        return min(max(rounded, 15), 120)
    }

    func habitSummaryText(for type: HealthReminderType) -> String {
        let count = todayCount(for: type)
        let suggested = adaptiveIntervalMinutes(for: type)
        if count == 0 {
            return "今日首次提醒 · 建议间隔 \(suggested) 分钟"
        } else {
            let name = type == .kegel ? "提肛" : "喝水"
            return "今日已\(name) \(count) 次 · 习惯推荐下次间隔 \(suggested) 分钟"
        }
    }

    func nextFireDateFormatted(for type: HealthReminderType) -> String? {
        let fireDate = type == .kegel ? nextKegelFireDate : nextWaterFireDate
        guard let fireDate else { return nil }

        let secondsRemaining = max(0, fireDate.timeIntervalSince(Date()))
        let minutesRemaining = Int(ceil(secondsRemaining / 60))

        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let timeStr = formatter.string(from: fireDate)

        if minutesRemaining <= 1 {
            return "即将提醒 (\(timeStr))"
        } else {
            return "约 \(minutesRemaining) 分钟后 (\(timeStr))"
        }
    }

    // MARK: - Persistence

    private func addRecord(_ record: HealthReminderRecord) {
        records.append(record)
        if records.count > 200 {
            records.removeFirst(records.count - 200)
        }
        persistRecords()
    }

    private func persistRecords() {
        if let data = try? JSONEncoder().encode(records),
           let json = String(data: data, encoding: .utf8) {
            preferencesStore.updateHealthReminderHistoryJSON(json)
        }
    }

    private func loadRecords() {
        let json = preferencesStore.preferences.healthReminderHistoryJSON
        guard let data = json.data(using: .utf8),
              let loaded = try? JSONDecoder().decode([HealthReminderRecord].self, from: data) else {
            records = []
            return
        }
        records = loaded
    }
}

// MARK: - Health Reminder Popup Modal View

struct HealthReminderPopupCard: View {
    let prompt: HealthReminderPrompt
    @ObservedObject var manager: HealthReminderManager

    private let textPrimary = AppOverlayPalette.textPrimary
    private let textSecondary = AppOverlayPalette.textSecondary
    private let textMuted = AppOverlayPalette.textMuted

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(prompt.type == .kegel ? Color.green.opacity(0.2) : Color.blue.opacity(0.2))
                        .frame(width: 38, height: 38)
                    Text(prompt.type.icon)
                        .font(.system(size: 20))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(prompt.type.title)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.invertedText)

                    Text(prompt.type == .kegel ? "盆底肌收缩与放松训练" : "补充水分，让思维更清醒")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(textMuted)
                }

                Spacer()

                Button {
                    manager.skip(type: prompt.type)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(textMuted)
                        .padding(6)
                        .background(Circle().fill(Color.black.opacity(0.25)))
                }
                .buttonStyle(.plain)
            }

            // Body
            Text(prompt.bodyText)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(textPrimary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            // Habit Memory Insight Badge
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(prompt.type == .kegel ? Color.green : Color.blue)

                Text(prompt.habitInsightText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(textSecondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.black.opacity(0.26))
            )

            // Actions
            HStack(spacing: 8) {
                // Primary: 已经提纲 / 已经喝水
                Button {
                    manager.recordCompletion(type: prompt.type, snoozeCount: prompt.snoozeCount)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .bold))
                        Text(prompt.type.completeActionTitle)
                            .font(.system(size: 13, weight: .bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(prompt.type == .kegel ? AppFeedbackPalette.positive : AppOverlayPalette.actionBlue)
                    )
                    .foregroundStyle(AppSurfaceTheme.invertedText)
                }
                .buttonStyle(.plain)

                // Secondary: 稍后 5 分钟
                Button {
                    manager.snooze(type: prompt.type, snoozeCount: prompt.snoozeCount)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 11))
                        Text("稍后 5 分钟")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.black.opacity(0.28))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                    )
                    .foregroundStyle(textSecondary)
                }
                .buttonStyle(.plain)

                // Tertiary: 忽略
                Button {
                    manager.skip(type: prompt.type)
                } label: {
                    Text("忽略")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .foregroundStyle(textMuted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .frame(width: 440)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AppOverlayPalette.surface.opacity(0.96))
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(
                            prompt.type == .kegel
                                ? Color.green.opacity(0.28)
                                : Color.blue.opacity(0.28),
                            lineWidth: 1.2
                        )
                )
                .shadow(color: Color.black.opacity(0.38), radius: 24, x: 0, y: 12)
        )
    }
}
