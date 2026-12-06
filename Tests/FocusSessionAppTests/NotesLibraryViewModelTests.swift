import XCTest
import SwiftData
import FocusSessionCore
@testable import FocusSession

@MainActor
final class NotesLibraryViewModelTests: XCTestCase {
    func testLoadShowsMostRecentNonEmptyNotesFirst() throws {
        let container = try FocusSessionModelContainer.makeInMemory()
        let repository = FocusSessionRepository(modelContext: ModelContext(container))
        try repository.save(
            FocusSessionRecord(
                intention: "Newest note",
                startedAt: Date(timeIntervalSince1970: 300),
                endedAt: Date(timeIntervalSince1970: 360),
                notes: "Newest body",
                wasCompleted: true
            )
        )
        try repository.save(
            FocusSessionRecord(
                intention: "No note",
                startedAt: Date(timeIntervalSince1970: 200),
                endedAt: Date(timeIntervalSince1970: 240),
                notes: nil,
                wasCompleted: true
            )
        )
        try repository.save(
            FocusSessionRecord(
                intention: "Older note",
                startedAt: Date(timeIntervalSince1970: 100),
                endedAt: Date(timeIntervalSince1970: 160),
                notes: "Older body",
                wasCompleted: true
            )
        )

        let viewModel = NotesLibraryViewModel(
            focusSessionRepository: repository,
            now: { Date(timeIntervalSince1970: 400) }
        )

        XCTAssertEqual(viewModel.entries.map(\.title), ["Newest note", "Older note"])
        XCTAssertEqual(viewModel.selectedEntry?.title, "Newest note")
        XCTAssertEqual(viewModel.selectedEntry?.body, "Newest body")
    }

    func testDeleteSelectedEntryRemovesItAndSelectsTheNextOne() throws {
        let container = try FocusSessionModelContainer.makeInMemory()
        let repository = FocusSessionRepository(modelContext: ModelContext(container))
        let newestRecord = FocusSessionRecord(
            intention: "Newest note",
            startedAt: Date(timeIntervalSince1970: 300),
            endedAt: Date(timeIntervalSince1970: 360),
            notes: "Newest body",
            wasCompleted: true
        )
        let olderRecord = FocusSessionRecord(
            intention: "Older note",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: Date(timeIntervalSince1970: 160),
            notes: "Older body",
            wasCompleted: true
        )
        try repository.save(newestRecord)
        try repository.save(olderRecord)

        let viewModel = NotesLibraryViewModel(
            focusSessionRepository: repository,
            now: { Date(timeIntervalSince1970: 400) }
        )

        viewModel.deleteSelectedEntry()

        XCTAssertEqual(viewModel.entries.map(\.title), ["Older note"])
        XCTAssertEqual(viewModel.selectedEntry?.title, "Older note")
        XCTAssertNil(viewModel.errorMessage)
    }

    func testPresentAddNoteAndSaveDraftNoteCreatesNewEntryAndSelectsIt() throws {
        let container = try FocusSessionModelContainer.makeInMemory()
        let repository = FocusSessionRepository(modelContext: ModelContext(container))
        let viewModel = NotesLibraryViewModel(
            focusSessionRepository: repository,
            now: { Date(timeIntervalSince1970: 500) }
        )

        XCTAssertTrue(viewModel.entries.isEmpty)
        XCTAssertFalse(viewModel.isPresentingComposer)

        viewModel.presentAddNote()
        XCTAssertTrue(viewModel.isPresentingComposer)
        XCTAssertFalse(viewModel.isEditing)

        viewModel.draftTitle = "Personal Reflection"
        viewModel.draftBody = "Insights from deep coding session."
        viewModel.draftMood = .focused
        viewModel.draftDate = Date(timeIntervalSince1970: 500)

        viewModel.saveDraftNote()

        XCTAssertFalse(viewModel.isPresentingComposer)
        XCTAssertEqual(viewModel.entries.count, 1)
        XCTAssertEqual(viewModel.selectedEntry?.title, "Personal Reflection")
        XCTAssertEqual(viewModel.selectedEntry?.body, "Insights from deep coding session.")
        XCTAssertEqual(viewModel.selectedEntry?.mood, .focused)
        XCTAssertEqual(viewModel.selectedEntry?.moodEmoji, "🤩")
        XCTAssertEqual(viewModel.selectedEntry?.isStandaloneNote, true)
        XCTAssertNil(viewModel.selectedEntry?.durationText)
        XCTAssertNil(viewModel.errorMessage)

        let savedRecords = try repository.fetchAll()
        XCTAssertEqual(savedRecords.count, 1)
        XCTAssertEqual(savedRecords.first?.durationSeconds, 0)
    }

    func testPresentEditNoteAndSaveUpdatesExistingEntry() throws {
        let container = try FocusSessionModelContainer.makeInMemory()
        let repository = FocusSessionRepository(modelContext: ModelContext(container))
        let initialRecord = FocusSessionRecord(
            intention: "Initial Note",
            startedAt: Date(timeIntervalSince1970: 200),
            endedAt: Date(timeIntervalSince1970: 300),
            notes: "Initial body text",
            mood: .neutral,
            wasCompleted: true
        )
        try repository.save(initialRecord)

        let viewModel = NotesLibraryViewModel(
            focusSessionRepository: repository,
            now: { Date(timeIntervalSince1970: 400) }
        )

        guard let entry = viewModel.selectedEntry else {
            return XCTFail("Expected entry to be selected")
        }

        viewModel.presentEditNote(entry)
        XCTAssertTrue(viewModel.isPresentingComposer)
        XCTAssertTrue(viewModel.isEditing)
        XCTAssertEqual(viewModel.draftTitle, "Initial Note")
        XCTAssertEqual(viewModel.draftBody, "Initial body text")

        viewModel.draftTitle = "Updated Note Title"
        viewModel.draftBody = "Updated body text with fresh insights."
        viewModel.draftMood = .focused

        viewModel.saveDraftNote()

        XCTAssertFalse(viewModel.isPresentingComposer)
        XCTAssertEqual(viewModel.selectedEntry?.title, "Updated Note Title")
        XCTAssertEqual(viewModel.selectedEntry?.body, "Updated body text with fresh insights.")
        XCTAssertEqual(viewModel.selectedEntry?.mood, .focused)
        XCTAssertNil(viewModel.errorMessage)
    }

    func testLoadExposesEndedTimeAndMoodEmojiMetadata() throws {
        let container = try FocusSessionModelContainer.makeInMemory()
        let repository = FocusSessionRepository(modelContext: ModelContext(container))
        try repository.save(
            FocusSessionRecord(
                intention: "Mood note",
                startedAt: Date(timeIntervalSince1970: 300),
                endedAt: Date(timeIntervalSince1970: 390),
                notes: "Captured after a strong block.",
                mood: .focused,
                wasCompleted: true
            )
        )
        try repository.save(
            FocusSessionRecord(
                intention: "No mood note",
                startedAt: Date(timeIntervalSince1970: 100),
                endedAt: Date(timeIntervalSince1970: 160),
                notes: "Still worth keeping.",
                mood: nil,
                wasCompleted: true
            )
        )
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt

        let viewModel = NotesLibraryViewModel(
            focusSessionRepository: repository,
            now: { Date(timeIntervalSince1970: 500) },
            calendar: calendar
        )
        let firstEntry = try XCTUnwrap(viewModel.entries.first)
        let firstMetadata: [String: String] = Dictionary(
            uniqueKeysWithValues: Mirror(reflecting: firstEntry).children.compactMap { child in
                guard let label = child.label else {
                    return nil
                }
                return (label, String(describing: child.value))
            }
        )
        let lastEntry = try XCTUnwrap(viewModel.entries.last)
        let lastMetadata: [String: String] = Dictionary(
            uniqueKeysWithValues: Mirror(reflecting: lastEntry).children.compactMap { child in
                guard let label = child.label else {
                    return nil
                }
                return (label, String(describing: child.value))
            }
        )

        XCTAssertEqual(viewModel.entries.first?.title, "Mood note")
        XCTAssertEqual(firstMetadata["moodEmoji"], "Optional(\"🤩\")")
        XCTAssertEqual(lastMetadata["moodEmoji"], "nil")
        XCTAssertEqual(firstMetadata["endedAtText"], "01-01 00:06")
    }

    func testScopeFilteringUsesEndedAtForDayWeekAndMonth() throws {
        let calendar = makeCalendar()
        let container = try FocusSessionModelContainer.makeInMemory()
        let repository = FocusSessionRepository(modelContext: ModelContext(container))
        try repository.save(
            FocusSessionRecord(
                intention: "Cross midnight",
                startedAt: makeDate(year: 2026, month: 3, day: 11, hour: 23, minute: 50, calendar: calendar),
                endedAt: makeDate(year: 2026, month: 3, day: 12, hour: 0, minute: 10, calendar: calendar),
                notes: "Finished after midnight.",
                wasCompleted: true
            )
        )
        try repository.save(
            FocusSessionRecord(
                intention: "Today note",
                startedAt: makeDate(year: 2026, month: 3, day: 12, hour: 9, minute: 0, calendar: calendar),
                endedAt: makeDate(year: 2026, month: 3, day: 12, hour: 9, minute: 30, calendar: calendar),
                notes: "Today body.",
                wasCompleted: true
            )
        )
        try repository.save(
            FocusSessionRecord(
                intention: "This week note",
                startedAt: makeDate(year: 2026, month: 3, day: 10, hour: 15, minute: 0, calendar: calendar),
                endedAt: makeDate(year: 2026, month: 3, day: 10, hour: 15, minute: 20, calendar: calendar),
                notes: "Still this week.",
                wasCompleted: true
            )
        )
        try repository.save(
            FocusSessionRecord(
                intention: "This month note",
                startedAt: makeDate(year: 2026, month: 3, day: 2, hour: 8, minute: 0, calendar: calendar),
                endedAt: makeDate(year: 2026, month: 3, day: 2, hour: 8, minute: 25, calendar: calendar),
                notes: "Earlier this month.",
                wasCompleted: true
            )
        )
        try repository.save(
            FocusSessionRecord(
                intention: "Last month note",
                startedAt: makeDate(year: 2026, month: 2, day: 27, hour: 8, minute: 0, calendar: calendar),
                endedAt: makeDate(year: 2026, month: 2, day: 27, hour: 8, minute: 20, calendar: calendar),
                notes: "Previous month.",
                wasCompleted: true
            )
        )

        let viewModel = NotesLibraryViewModel(
            focusSessionRepository: repository,
            now: { self.makeDate(year: 2026, month: 3, day: 12, hour: 12, minute: 0, calendar: calendar) },
            calendar: calendar
        )

        XCTAssertEqual(viewModel.selectedScope, .day)
        XCTAssertEqual(viewModel.entries.map(\.title), ["Today note", "Cross midnight"])

        viewModel.setScope(.week)

        XCTAssertEqual(viewModel.entries.map(\.title), ["Today note", "Cross midnight", "This week note"])

        viewModel.setScope(.month)

        XCTAssertEqual(
            viewModel.entries.map(\.title),
            ["Today note", "Cross midnight", "This week note", "This month note"]
        )
    }

    func testChangingVisibleWindowFallsBackToFirstVisibleEntry() throws {
        let calendar = makeCalendar()
        let container = try FocusSessionModelContainer.makeInMemory()
        let repository = FocusSessionRepository(modelContext: ModelContext(container))
        try repository.save(
            FocusSessionRecord(
                intention: "March 12 note",
                startedAt: makeDate(year: 2026, month: 3, day: 12, hour: 9, minute: 0, calendar: calendar),
                endedAt: makeDate(year: 2026, month: 3, day: 12, hour: 9, minute: 30, calendar: calendar),
                notes: "Current day.",
                wasCompleted: true
            )
        )
        try repository.save(
            FocusSessionRecord(
                intention: "March 11 note",
                startedAt: makeDate(year: 2026, month: 3, day: 11, hour: 9, minute: 0, calendar: calendar),
                endedAt: makeDate(year: 2026, month: 3, day: 11, hour: 9, minute: 25, calendar: calendar),
                notes: "Previous day.",
                wasCompleted: true
            )
        )

        let viewModel = NotesLibraryViewModel(
            focusSessionRepository: repository,
            now: { self.makeDate(year: 2026, month: 3, day: 12, hour: 12, minute: 0, calendar: calendar) },
            calendar: calendar
        )

        viewModel.setScope(.week)
        let previousDay = try XCTUnwrap(viewModel.entries.last)
        viewModel.selectEntry(previousDay)

        XCTAssertEqual(viewModel.selectedEntry?.title, "March 11 note")

        viewModel.setScope(.day)

        XCTAssertEqual(viewModel.entries.map(\.title), ["March 12 note"])
        XCTAssertEqual(viewModel.selectedEntry?.title, "March 12 note")
        guard case let .days(days) = viewModel.timeStrip else {
            return XCTFail("Day scope should expose a seven-day strip.")
        }
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(
            days.first(where: \.isSelected)?.date,
            makeDate(year: 2026, month: 3, day: 12, hour: 0, minute: 0, calendar: calendar)
        )
    }

    func testWeekAndMonthScopesExposeFiveCardNavigationStrips() throws {
        let calendar = makeCalendar()
        let container = try FocusSessionModelContainer.makeInMemory()
        let repository = FocusSessionRepository(modelContext: ModelContext(container))
        try repository.save(
            FocusSessionRecord(
                intention: "Current week note",
                startedAt: makeDate(year: 2026, month: 3, day: 12, hour: 9, minute: 0, calendar: calendar),
                endedAt: makeDate(year: 2026, month: 3, day: 12, hour: 9, minute: 30, calendar: calendar),
                notes: "Current week body.",
                wasCompleted: true
            )
        )

        let now = makeDate(year: 2026, month: 3, day: 12, hour: 12, minute: 0, calendar: calendar)
        let viewModel = NotesLibraryViewModel(
            focusSessionRepository: repository,
            now: { now },
            calendar: calendar
        )

        XCTAssertEqual(viewModel.referenceTitle, "今日")

        viewModel.setScope(.week)

        XCTAssertEqual(viewModel.referenceTitle, "本周")
        guard case let .weeks(weeks) = viewModel.timeStrip else {
            return XCTFail("Week scope should expose a five-card week strip.")
        }
        XCTAssertEqual(weeks.count, 5)
        XCTAssertEqual(weeks.map(\.startDate), [
            makeDate(year: 2026, month: 2, day: 23, hour: 0, minute: 0, calendar: calendar),
            makeDate(year: 2026, month: 3, day: 2, hour: 0, minute: 0, calendar: calendar),
            makeDate(year: 2026, month: 3, day: 9, hour: 0, minute: 0, calendar: calendar),
            makeDate(year: 2026, month: 3, day: 16, hour: 0, minute: 0, calendar: calendar),
            makeDate(year: 2026, month: 3, day: 23, hour: 0, minute: 0, calendar: calendar)
        ])
        XCTAssertEqual(weeks.firstIndex(where: \.isSelected), 2)

        viewModel.setScope(.month)

        XCTAssertEqual(viewModel.referenceTitle, "本月")
        guard case let .months(months) = viewModel.timeStrip else {
            return XCTFail("Month scope should expose a five-card month strip.")
        }
        XCTAssertEqual(months.count, 5)
        XCTAssertEqual(months.map(\.date), [
            makeDate(year: 2026, month: 1, day: 1, hour: 0, minute: 0, calendar: calendar),
            makeDate(year: 2026, month: 2, day: 1, hour: 0, minute: 0, calendar: calendar),
            makeDate(year: 2026, month: 3, day: 1, hour: 0, minute: 0, calendar: calendar),
            makeDate(year: 2026, month: 4, day: 1, hour: 0, minute: 0, calendar: calendar),
            makeDate(year: 2026, month: 5, day: 1, hour: 0, minute: 0, calendar: calendar)
        ])
        XCTAssertEqual(months.firstIndex(where: \.isSelected), 2)
    }

    func testHeatmapBuildsGridAndFiltersByDate() throws {
        let calendar = makeCalendar()
        let container = try FocusSessionModelContainer.makeInMemory()
        let repository = FocusSessionRepository(modelContext: ModelContext(container))

        let march12 = makeDate(year: 2026, month: 3, day: 12, hour: 10, minute: 0, calendar: calendar)
        let march11 = makeDate(year: 2026, month: 3, day: 11, hour: 15, minute: 0, calendar: calendar)

        try repository.save(
            FocusSessionRecord(
                intention: "Note 1",
                startedAt: march12,
                endedAt: march12,
                notes: "Insight 1",
                wasCompleted: true
            )
        )
        try repository.save(
            FocusSessionRecord(
                intention: "Note 2",
                startedAt: march12,
                endedAt: march12,
                notes: "Insight 2",
                wasCompleted: true
            )
        )
        try repository.save(
            FocusSessionRecord(
                intention: "Note 3",
                startedAt: march11,
                endedAt: march11,
                notes: "Insight 3",
                wasCompleted: true
            )
        )

        let viewModel = NotesLibraryViewModel(
            focusSessionRepository: repository,
            now: { march12 },
            calendar: calendar,
            initialFilterAll: true
        )

        XCTAssertEqual(viewModel.totalNotesCount, 3)
        XCTAssertEqual(viewModel.activeDaysCount, 2)
        XCTAssertEqual(viewModel.currentStreakDays, 2)
        XCTAssertEqual(viewModel.heatmapWeeks.count, 52)
        XCTAssertEqual(viewModel.heatmapRange, .fullYear)

        // Toggle range to half year
        viewModel.setHeatmapRange(.halfYear)
        XCTAssertEqual(viewModel.heatmapWeeks.count, 24)
        XCTAssertEqual(viewModel.heatmapRange, .halfYear)

        // Toggle back to full year
        viewModel.setHeatmapRange(.fullYear)
        XCTAssertEqual(viewModel.heatmapWeeks.count, 52)

        XCTAssertTrue(viewModel.isShowingAllNotes)
        XCTAssertEqual(viewModel.entries.count, 3)

        // Filter by March 12
        viewModel.selectHeatmapDate(march12)
        XCTAssertFalse(viewModel.isShowingAllNotes)
        XCTAssertEqual(viewModel.selectedHeatmapDate, calendar.startOfDay(for: march12))
        XCTAssertEqual(viewModel.entries.count, 2)
        XCTAssertEqual(viewModel.entries.map(\.title), ["Note 1", "Note 2"])

        // Toggle date off -> show all
        viewModel.selectHeatmapDate(march12)
        XCTAssertTrue(viewModel.isShowingAllNotes)
        XCTAssertEqual(viewModel.entries.count, 3)

        // Filter by March 11
        viewModel.selectHeatmapDate(march11)
        XCTAssertEqual(viewModel.entries.count, 1)
        XCTAssertEqual(viewModel.entries.first?.title, "Note 3")

        // Call showAllNotes
        viewModel.showAllNotes()
        XCTAssertTrue(viewModel.isShowingAllNotes)
        XCTAssertEqual(viewModel.entries.count, 3)
    }

    private func makeCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        calendar.firstWeekday = 2
        return calendar
    }

    private func makeDate(
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int,
        calendar: Calendar
    ) -> Date {
        let components = DateComponents(
            calendar: calendar,
            timeZone: TimeZone(secondsFromGMT: 0),
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        )
        return components.date ?? Date(timeIntervalSince1970: 0)
    }
}
