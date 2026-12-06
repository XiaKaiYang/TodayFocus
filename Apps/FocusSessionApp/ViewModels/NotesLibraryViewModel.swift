import Foundation
import SwiftData
import FocusSessionCore

struct NotesLibraryEntry: Identifiable, Equatable {
    let id: UUID
    let title: String
    let body: String
    let preview: String
    let endedAtText: String
    let moodEmoji: String?
    let relativeEndedText: String
    let durationText: String?
    let endedAt: Date
    let mood: SessionReflectionMood?
    let isStandaloneNote: Bool

    init(
        record: FocusSessionRecord,
        referenceDate: Date,
        calendar: Calendar
    ) {
        let trimmedTitle = record.intention.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = (record.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let relativeFormatter = RelativeDateTimeFormatter()
        relativeFormatter.unitsStyle = .full

        id = record.id
        title = trimmedTitle.isEmpty ? AppText.tr("Untitled Session") : trimmedTitle
        body = trimmedBody
        preview = String(trimmedBody.prefix(140))
        endedAtText = Self.formatEndedAt(record.endedAt, calendar: calendar)
        moodEmoji = Self.moodEmoji(for: record.mood)
        relativeEndedText = relativeFormatter.localizedString(for: record.endedAt, relativeTo: referenceDate)
        if record.durationSeconds > 0 {
            let roundedMinutes = max(1, Int(ceil(Double(record.durationSeconds) / 60)))
            durationText = AppText.format("%d min", roundedMinutes)
            isStandaloneNote = false
        } else {
            durationText = nil
            isStandaloneNote = true
        }
        endedAt = record.endedAt
        mood = record.mood
    }

    private static func formatEndedAt(_ date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents(in: calendar.timeZone, from: date)
        return String(
            format: "%02d-%02d %02d:%02d",
            components.month ?? 0,
            components.day ?? 0,
            components.hour ?? 0,
            components.minute ?? 0
        )
    }

    private static func moodEmoji(for mood: SessionReflectionMood?) -> String? {
        switch mood {
        case .focused:
            return "🤩"
        case .neutral:
            return "😐"
        case .distracted:
            return "😞"
        case nil:
            return nil
        }
    }
}

enum NotesHeatmapRange: String, CaseIterable, Identifiable {
    case fullYear = "全年"
    case halfYear = "半年"

    var id: String { rawValue }

    var numberOfWeeks: Int {
        switch self {
        case .fullYear: return 52
        case .halfYear: return 24
        }
    }
}

struct NotesHeatmapDay: Identifiable, Equatable {
    let id: String
    let date: Date
    let count: Int
    let level: Int
    let isToday: Bool
    let isFuture: Bool
}

struct NotesHeatmapWeek: Identifiable, Equatable {
    let id: String
    let days: [NotesHeatmapDay]
    let monthLabel: String?
}

@MainActor
final class NotesLibraryViewModel: ObservableObject {
    @Published private(set) var entries: [NotesLibraryEntry] = []
    @Published var selectedEntryID: UUID?
    @Published private(set) var selectedScope: DashboardTimeScope
    @Published private(set) var referenceDate: Date
    @Published private(set) var timeStrip: DashboardTimeStrip
    @Published private(set) var referenceTitle: String
    @Published private(set) var errorMessage: String?
    @Published var isPresentingComposer: Bool = false
    @Published var editingEntryID: UUID? = nil
    @Published var draftTitle: String = ""
    @Published var draftBody: String = ""
    @Published var draftMood: SessionReflectionMood? = .focused
    @Published var draftDate: Date = Date()
    @Published private(set) var heatmapWeeks: [NotesHeatmapWeek] = []
    @Published private(set) var selectedHeatmapDate: Date? = nil
    @Published private(set) var isShowingAllNotes: Bool = false
    @Published private(set) var totalNotesCount: Int = 0
    @Published private(set) var activeDaysCount: Int = 0
    @Published private(set) var currentStreakDays: Int = 0
    @Published var heatmapRange: NotesHeatmapRange = .fullYear

    var isEditing: Bool {
        editingEntryID != nil
    }

    private let focusSessionRepository: FocusSessionRepository
    private let now: () -> Date
    private let calendar: Calendar
    private var allEntries: [NotesLibraryEntry] = []

    init(
        focusSessionRepository: FocusSessionRepository? = nil,
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = .autoupdatingCurrent,
        initialFilterAll: Bool = false
    ) {
        if let focusSessionRepository {
            self.focusSessionRepository = focusSessionRepository
        } else {
            self.focusSessionRepository = FocusSessionRepository(
                modelContext: ModelContext(FocusSessionModelContainer.shared)
            )
        }
        self.now = now
        self.calendar = calendar
        self.isShowingAllNotes = initialFilterAll
        let initialDate = calendar.startOfDay(for: now())
        selectedScope = .day
        referenceDate = initialDate
        timeStrip = DashboardTimeScope.day.timeStrip(
            for: initialDate,
            now: initialDate,
            calendar: calendar
        )
        referenceTitle = DashboardTimeScope.day.title(
            for: initialDate,
            now: initialDate,
            calendar: calendar
        )
        load()
    }

    var selectedEntry: NotesLibraryEntry? {
        guard let selectedEntryID else {
            return entries.first
        }
        return entries.first(where: { $0.id == selectedEntryID }) ?? entries.first
    }

    func load() {
        do {
            allEntries = try focusSessionRepository.fetchAll()
                .filter { record in
                    !(record.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
                .sorted { lhs, rhs in
                    lhs.endedAt > rhs.endedAt
                }
                .map { NotesLibraryEntry(record: $0, referenceDate: now(), calendar: calendar) }
            buildHeatmap()
            applyTimeWindow()
            errorMessage = nil
        } catch {
            allEntries = []
            entries = []
            heatmapWeeks = []
            totalNotesCount = 0
            activeDaysCount = 0
            currentStreakDays = 0
            selectedEntryID = nil
            timeStrip = selectedScope.timeStrip(
                for: referenceDate,
                now: now(),
                calendar: calendar
            )
            errorMessage = AppText.tr("Unable to load notes.")
        }
    }

    func selectEntry(_ entry: NotesLibraryEntry) {
        selectedEntryID = entry.id
    }

    func deleteSelectedEntry() {
        guard let selectedEntryID else {
            return
        }

        do {
            try focusSessionRepository.delete(id: selectedEntryID)
            load()
            errorMessage = nil
        } catch {
            errorMessage = AppText.tr("Unable to delete note.")
        }
    }

    func presentAddNote() {
        editingEntryID = nil
        draftTitle = ""
        draftBody = ""
        draftMood = .focused
        draftDate = selectedHeatmapDate ?? now()
        errorMessage = nil
        isPresentingComposer = true
    }

    func presentEditNote(_ entry: NotesLibraryEntry) {
        editingEntryID = entry.id
        draftTitle = entry.title == AppText.tr("Untitled Session") ? "" : entry.title
        draftBody = entry.body
        draftMood = entry.mood ?? .focused
        draftDate = entry.endedAt
        errorMessage = nil
        isPresentingComposer = true
    }

    func dismissComposer() {
        isPresentingComposer = false
        editingEntryID = nil
        draftTitle = ""
        draftBody = ""
    }

    func saveDraftNote() {
        let trimmedTitle = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = draftBody.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedTitle.isEmpty || !trimmedBody.isEmpty else {
            errorMessage = AppText.tr("Note cannot be empty.")
            return
        }

        let resolvedTitle = trimmedTitle.isEmpty ? AppText.tr("Untitled Session") : trimmedTitle

        do {
            if let editingID = editingEntryID {
                try focusSessionRepository.update(
                    id: editingID,
                    intention: resolvedTitle,
                    notes: trimmedBody,
                    mood: draftMood
                )
                selectedEntryID = editingID
            } else {
                let noteDate = draftDate
                let newRecord = FocusSessionRecord(
                    id: UUID(),
                    intention: resolvedTitle,
                    startedAt: noteDate,
                    endedAt: noteDate,
                    notes: trimmedBody,
                    mood: draftMood,
                    wasCompleted: true
                )
                try focusSessionRepository.save(newRecord)
                referenceDate = calendar.startOfDay(for: noteDate)
                selectedEntryID = newRecord.id
            }
            load()
            errorMessage = nil
            dismissComposer()
        } catch {
            errorMessage = AppText.tr("Unable to save note.")
        }
    }

    func setScope(_ scope: DashboardTimeScope) {
        guard selectedScope != scope else {
            return
        }
        selectedScope = scope
        selectedHeatmapDate = nil
        isShowingAllNotes = false
        applyTimeWindow()
    }

    func selectDate(_ date: Date) {
        referenceDate = calendar.startOfDay(for: date)
        selectedHeatmapDate = referenceDate
        isShowingAllNotes = false
        applyTimeWindow()
    }

    func moveBackward() {
        referenceDate = calendar.startOfDay(
            for: selectedScope.shiftedReferenceDate(
                from: referenceDate,
                direction: -1,
                calendar: calendar
            )
        )
        selectedHeatmapDate = nil
        isShowingAllNotes = false
        applyTimeWindow()
    }

    func moveForward() {
        referenceDate = calendar.startOfDay(
            for: selectedScope.shiftedReferenceDate(
                from: referenceDate,
                direction: 1,
                calendar: calendar
            )
        )
        selectedHeatmapDate = nil
        isShowingAllNotes = false
        applyTimeWindow()
    }

    func selectHeatmapDate(_ date: Date) {
        let dayStart = calendar.startOfDay(for: date)
        if let current = selectedHeatmapDate, calendar.isDate(current, inSameDayAs: dayStart) {
            selectedHeatmapDate = nil
            isShowingAllNotes = true
        } else {
            selectedHeatmapDate = dayStart
            isShowingAllNotes = false
        }
        applyTimeWindow()
    }

    func showAllNotes() {
        selectedHeatmapDate = nil
        isShowingAllNotes = true
        applyTimeWindow()
    }

    func clearDateFilter() {
        showAllNotes()
    }

    func isDateSelected(_ date: Date) -> Bool {
        guard let selected = selectedHeatmapDate else { return false }
        return calendar.isDate(selected, inSameDayAs: date)
    }

    func formattedHeatmapDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日"
        formatter.calendar = calendar
        return formatter.string(from: date)
    }

    var selectedHeatmapDateTitle: String? {
        guard let date = selectedHeatmapDate else { return nil }
        return formattedHeatmapDate(date)
    }

    func setHeatmapRange(_ range: NotesHeatmapRange) {
        guard heatmapRange != range else { return }
        heatmapRange = range
        buildHeatmap()
    }

    var emptyListTitle: String {
        if let selectedHeatmapDate {
            return AppText.format("%@暂无思考笔记", formattedHeatmapDate(selectedHeatmapDate))
        }
        if isShowingAllNotes {
            return AppText.tr("暂无思考笔记")
        }
        return selectedScope.noteListEmptyTitle
    }

    var emptyListMessage: String {
        if selectedHeatmapDate != nil {
            return AppText.tr("点击热力图右上角「全部」查看所有记录，或点击「记笔记」在此日补记思考。")
        }
        if isShowingAllNotes {
            return AppText.tr("随时点击右上角「记笔记」，写下你的灵感与复盘。")
        }
        return selectedScope.noteListEmptyMessage
    }

    var emptyDetailTitle: String {
        selectedScope.noteDetailEmptyTitle
    }

    var emptyDetailMessage: String {
        selectedScope.noteDetailEmptyMessage
    }

    private func buildHeatmap() {
        totalNotesCount = allEntries.count

        var countByDay: [Date: Int] = [:]
        for entry in allEntries {
            let dayStart = calendar.startOfDay(for: entry.endedAt)
            countByDay[dayStart, default: 0] += 1
        }
        activeDaysCount = countByDay.values.filter { $0 > 0 }.count

        let today = calendar.startOfDay(for: now())
        var streak = 0
        var checkDate = today
        if (countByDay[today] ?? 0) == 0 {
            if let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
               (countByDay[yesterday] ?? 0) > 0 {
                checkDate = yesterday
            }
        }
        while (countByDay[checkDate] ?? 0) > 0 {
            streak += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: checkDate) else { break }
            checkDate = prev
        }
        currentStreakDays = streak

        let weekday = calendar.component(.weekday, from: today)
        let daysSinceMonday = (weekday == 1) ? 6 : (weekday - 2)
        let currentWeekMonday = calendar.date(byAdding: .day, value: -daysSinceMonday, to: today) ?? today

        let numberOfWeeks = heatmapRange.numberOfWeeks
        guard let startMonday = calendar.date(byAdding: .day, value: -(numberOfWeeks - 1) * 7, to: currentWeekMonday) else {
            heatmapWeeks = []
            return
        }

        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        dateFormatter.calendar = calendar

        let monthFormatter = DateFormatter()
        monthFormatter.dateFormat = "M月"
        monthFormatter.calendar = calendar

        var weeks: [NotesHeatmapWeek] = []
        var lastLabelMonth: Int? = nil

        for weekOffset in 0..<numberOfWeeks {
            guard let weekMonday = calendar.date(byAdding: .day, value: weekOffset * 7, to: startMonday) else { continue }
            var days: [NotesHeatmapDay] = []
            var weekMonthLabel: String? = nil

            for dayOffset in 0..<7 {
                guard let dayDate = calendar.date(byAdding: .day, value: dayOffset, to: weekMonday) else { continue }
                let normalizedDay = calendar.startOfDay(for: dayDate)
                let count = countByDay[normalizedDay] ?? 0
                let isToday = calendar.isDate(normalizedDay, inSameDayAs: today)
                let isFuture = normalizedDay > today

                let level: Int
                if count == 0 {
                    level = 0
                } else if count == 1 {
                    level = 1
                } else if count == 2 {
                    level = 2
                } else {
                    level = 3
                }

                days.append(
                    NotesHeatmapDay(
                        id: dateFormatter.string(from: normalizedDay),
                        date: normalizedDay,
                        count: count,
                        level: level,
                        isToday: isToday,
                        isFuture: isFuture
                    )
                )

                let currentMonth = calendar.component(.month, from: normalizedDay)
                if lastLabelMonth != currentMonth {
                    lastLabelMonth = currentMonth
                    if weekMonthLabel == nil {
                        let currentYear = calendar.component(.year, from: normalizedDay)
                        let todayYear = calendar.component(.year, from: today)
                        if currentYear != todayYear && currentMonth == 1 {
                            weekMonthLabel = "\(currentYear % 100)年1月"
                        } else {
                            weekMonthLabel = monthFormatter.string(from: normalizedDay)
                        }
                    }
                }
            }

            let isCurrentWeek = (weekOffset == numberOfWeeks - 1)
            let weekId = isCurrentWeek ? "current-week" : "week-\(dateFormatter.string(from: weekMonday))"
            weeks.append(
                NotesHeatmapWeek(
                    id: weekId,
                    days: days,
                    monthLabel: weekMonthLabel
                )
            )
        }

        heatmapWeeks = weeks
    }

    private func applyTimeWindow() {
        let currentNow = now()

        referenceTitle = selectedScope.title(
            for: referenceDate,
            now: currentNow,
            calendar: calendar
        )
        timeStrip = selectedScope.timeStrip(
            for: referenceDate,
            now: currentNow,
            calendar: calendar
        )

        if isShowingAllNotes {
            entries = allEntries
        } else if let selectedHeatmapDate {
            let start = calendar.startOfDay(for: selectedHeatmapDate)
            let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
            entries = allEntries.filter { $0.endedAt >= start && $0.endedAt < end }
        } else {
            let window = selectedScope.timeWindow(containing: referenceDate, calendar: calendar)
            entries = allEntries.filter { entry in
                window.contains(entry.endedAt)
            }
        }

        if let selectedEntryID,
           entries.contains(where: { $0.id == selectedEntryID }) {
            return
        }

        self.selectedEntryID = entries.first?.id
    }
}
