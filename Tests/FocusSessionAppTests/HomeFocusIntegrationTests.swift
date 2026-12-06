import XCTest
import SwiftData
import FocusSessionCore
@testable import FocusSession

@MainActor
final class HomeFocusIntegrationTests: XCTestCase {
    func testSubmitReflectionEmitsOneReceiptMatchingSavedRecord() throws {
        var currentDate = Date(timeIntervalSince1970: 3_000_000)
        let harness = try makeHarness(now: { currentDate })
        let task = FocusTask(title: "深度工作", estimatedMinutes: 25)
        try harness.tasks.save(task)
        harness.session.reloadData()
        harness.session.selectTask(task)
        harness.session.setDurationMinutes(25)

        var receipts: [FocusSettlementReceipt] = []
        harness.session.onFocusSettled = { receipts.append($0) }

        harness.session.startSession()
        XCTAssertEqual(harness.session.sessionState.phase, .focusing)

        currentDate.addTimeInterval(125)
        harness.session.finishSession()
        XCTAssertEqual(harness.session.sessionState.phase, .reflecting)
        XCTAssertTrue(receipts.isEmpty)

        harness.session.selectReflectionMood(.focused)
        harness.session.submitReflection()

        XCTAssertEqual(harness.session.sessionState.phase, .completed)
        XCTAssertEqual(receipts.count, 1)

        let receipt = try XCTUnwrap(receipts.first)
        XCTAssertEqual(receipt.focusedMinutes, 2)
        XCTAssertEqual(receipt.intention, "深度工作")
        XCTAssertEqual(receipt.endedAt, currentDate)

        let records = try harness.focusRepository.fetchAll()
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.id, receipt.recordID)

        harness.session.submitReflection()
        XCTAssertEqual(receipts.count, 1)
    }

    func testAbandoningSessionEmitsNoReceipt() throws {
        var currentDate = Date(timeIntervalSince1970: 3_100_000)
        let harness = try makeHarness(now: { currentDate })
        let task = FocusTask(title: "会被放弃的任务", estimatedMinutes: 25)
        try harness.tasks.save(task)
        harness.session.reloadData()
        harness.session.selectTask(task)

        var receipts: [FocusSettlementReceipt] = []
        harness.session.onFocusSettled = { receipts.append($0) }

        harness.session.startSession()
        currentDate.addTimeInterval(60)
        harness.session.abandonSession()

        XCTAssertEqual(harness.session.sessionState.phase, .idle)
        XCTAssertTrue(receipts.isEmpty)
        XCTAssertTrue(try harness.focusRepository.fetchAll().isEmpty)
    }

    func testPausedMinutesDoNotCountTowardReceipt() throws {
        var currentDate = Date(timeIntervalSince1970: 3_200_000)
        let harness = try makeHarness(now: { currentDate })
        let task = FocusTask(title: "暂停也诚实", estimatedMinutes: 25)
        try harness.tasks.save(task)
        harness.session.reloadData()
        harness.session.selectTask(task)

        var receipts: [FocusSettlementReceipt] = []
        harness.session.onFocusSettled = { receipts.append($0) }

        harness.session.startSession()
        currentDate.addTimeInterval(60)
        harness.session.pauseSession()
        currentDate.addTimeInterval(300)
        harness.session.resumeSession()
        currentDate.addTimeInterval(65)
        harness.session.finishSession()
        harness.session.selectReflectionMood(.neutral)
        harness.session.submitReflection()

        let receipt = try XCTUnwrap(receipts.first)
        XCTAssertEqual(receipt.focusedMinutes, 2)
    }

    private func makeHarness(
        now: @escaping () -> Date
    ) throws -> (
        session: CurrentSessionViewModel,
        focusRepository: FocusSessionRepository,
        tasks: TasksRepository
    ) {
        let container = try FocusSessionModelContainer.makeInMemory()
        let context = ModelContext(container)
        let focusRepository = FocusSessionRepository(modelContext: context)
        let tasksRepository = TasksRepository(modelContext: context)
        let session = CurrentSessionViewModel(
            snapshotStore: nil,
            focusSessionRepository: focusRepository,
            tasksRepository: tasksRepository,
            now: now
        )
        return (session, focusRepository, tasksRepository)
    }
}
