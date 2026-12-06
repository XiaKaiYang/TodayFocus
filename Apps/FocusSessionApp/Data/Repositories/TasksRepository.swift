import Foundation
import SwiftData

enum LinkedTaskSettlementCoordinatorError: LocalizedError, Equatable {
    case settledSubtaskMissing
    case settledSubtaskNoLongerSupportsLinking

    var errorDescription: String? {
        switch self {
        case .settledSubtaskMissing:
            "This linked subtask no longer exists, so the task can't be restored."
        case .settledSubtaskNoLongerSupportsLinking:
            "This linked subtask no longer supports task linking, so the task can't be restored."
        }
    }
}

@MainActor
final class LinkedTaskSettlementCoordinator {
    private let tasksRepository: TasksRepository
    private let planGoalsRepository: PlanGoalsRepository

    init(
        tasksRepository: TasksRepository? = nil,
        planGoalsRepository: PlanGoalsRepository? = nil
    ) {
        let resolvedTasksRepository = tasksRepository ?? TasksRepository(
            modelContext: ModelContext(FocusSessionModelContainer.shared)
        )
        self.tasksRepository = resolvedTasksRepository
        self.planGoalsRepository = planGoalsRepository ?? PlanGoalsRepository(
            modelContext: resolvedTasksRepository.modelContext
        )
    }

    func completeTask(
        id: UUID,
        completedAt: Date,
        calendar: Calendar = .autoupdatingCurrent
    ) throws {
        guard let task = try tasksRepository.task(id: id), task.isCompleted == false else {
            return
        }

        guard
            shouldSettleLinkedContributionOnCompletion(for: task),
            let linkedSubtaskID = task.linkedSubtaskID,
            let goalAndIndex = try goalAndSubtaskIndex(for: linkedSubtaskID),
            goalAndIndex.goal.subtasks[goalAndIndex.index].trackingMode == .quantified
        else {
            try tasksRepository.completeTask(id: id, completedAt: completedAt, calendar: calendar)
            return
        }

        var updatedGoal = goalAndIndex.goal
        updatedGoal.subtasks[goalAndIndex.index].baselineValue += task.contributionValue ?? 0
        try planGoalsRepository.update(updatedGoal)

        var updatedTask = task
        updatedTask.isCompleted = true
        updatedTask.completedAt = completedAt
        updatedTask.settledLinkedSubtaskID = linkedSubtaskID
        updatedTask.settledContributionValue = task.contributionValue
        updatedTask.linkedSubtaskID = nil
        updatedTask.contributionValue = nil
        try tasksRepository.update(updatedTask)
    }

    @discardableResult
    func completeSubtask(
        taskID: UUID,
        subtaskID: UUID,
        completedAt: Date,
        calendar: Calendar = .autoupdatingCurrent
    ) throws -> Bool {
        guard var task = try tasksRepository.task(id: taskID), task.isCompleted == false else {
            return false
        }
        guard let subtaskIndex = task.subtasks.firstIndex(where: { $0.id == subtaskID }) else {
            return false
        }
        guard task.subtasks[subtaskIndex].isCompleted == false else {
            return false
        }

        task.subtasks[subtaskIndex].isCompleted = true
        try tasksRepository.update(task)

        guard task.areAllSubtasksCompleted else {
            return false
        }

        try completeTask(
            id: taskID,
            completedAt: completedAt,
            calendar: calendar
        )
        return true
    }

    func restoreTask(id: UUID) throws {
        guard let task = try tasksRepository.task(id: id), task.isCompleted else {
            return
        }

        if let settledLinkedSubtaskID = task.settledLinkedSubtaskID {
            guard let goalAndIndex = try goalAndSubtaskIndex(for: settledLinkedSubtaskID) else {
                throw LinkedTaskSettlementCoordinatorError.settledSubtaskMissing
            }
            guard goalAndIndex.goal.subtasks[goalAndIndex.index].trackingMode == .quantified else {
                throw LinkedTaskSettlementCoordinatorError.settledSubtaskNoLongerSupportsLinking
            }

            var updatedGoal = goalAndIndex.goal
            updatedGoal.subtasks[goalAndIndex.index].baselineValue -= task.settledContributionValue ?? 0
            try planGoalsRepository.update(updatedGoal)

            var updatedTask = task
            updatedTask.isCompleted = false
            updatedTask.completedAt = nil
            updatedTask.linkedSubtaskID = settledLinkedSubtaskID
            updatedTask.contributionValue = task.settledContributionValue
            updatedTask.settledLinkedSubtaskID = nil
            updatedTask.settledContributionValue = nil
            try tasksRepository.update(updatedTask)

            if let recurrenceSeriesID = task.recurrenceSeriesID {
                try tasksRepository.cleanupUncompletedRecurringSuccessors(for: recurrenceSeriesID, except: id)
            }
        } else {
            try tasksRepository.restoreTask(id: id)
        }
    }

    private func shouldSettleLinkedContributionOnCompletion(for task: FocusTask) -> Bool {
        guard task.linkedSubtaskID != nil else {
            return false
        }

        switch task.repeatRule {
        case .none:
            return true
        case .daily, .weekly:
            guard task.repeatTotalCount != nil else {
                return false
            }
            let remainingCount = task.repeatRemainingCount ?? task.repeatTotalCount ?? 0
            return remainingCount <= 1
        }
    }

    private func goalAndSubtaskIndex(for subtaskID: UUID) throws -> (goal: PlanGoal, index: Int)? {
        for goal in try planGoalsRepository.fetchAll() {
            if let index = goal.subtasks.firstIndex(where: { $0.id == subtaskID }) {
                return (goal, index)
            }
        }

        return nil
    }
}

extension Notification.Name {
    static let focusTasksDidChange = Notification.Name("FocusSession.focusTasksDidChange")
}

@MainActor
final class TasksRepository {
    let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    private func notifyTasksChanged() {
        NotificationCenter.default.post(name: .focusTasksDidChange, object: nil)
    }

    func save(_ task: FocusTask) throws {
        modelContext.insert(StoredTask(task: task))
        try modelContext.save()
        notifyTasksChanged()
    }

    func update(_ task: FocusTask) throws {
        let taskID = task.id
        let descriptor = FetchDescriptor<StoredTask>(
            predicate: #Predicate<StoredTask> { $0.id == taskID }
        )
        if let storedTask = try modelContext.fetch(descriptor).first {
            storedTask.update(from: task)
            try modelContext.save()
            notifyTasksChanged()
            return
        }

        modelContext.insert(StoredTask(task: task))
        try modelContext.save()
        notifyTasksChanged()
    }

    func updateRecurringInstance(
        _ task: FocusTask,
        previousSeriesID: UUID? = nil
    ) throws {
        let storedTasks = try modelContext.fetch(FetchDescriptor<StoredTask>())

        if let storedTask = storedTasks.first(where: { $0.id == task.id }) {
            storedTask.update(from: task)
        } else {
            modelContext.insert(StoredTask(task: task))
        }

        let activeSeriesIDs = Set([previousSeriesID, task.recurrenceSeriesID].compactMap { $0 })
        if !activeSeriesIDs.isEmpty {
            storedTasks
                .filter { storedTask in
                    storedTask.id != task.id &&
                    storedTask.isCompleted == false &&
                    activeSeriesIDs.contains(storedTask.recurrenceSeriesID ?? UUID())
                }
                .forEach(modelContext.delete)
        }

        try modelContext.save()
        notifyTasksChanged()
    }

    func unlinkRecurringSeries(representedBy task: FocusTask) throws {
        guard let recurrenceSeriesID = task.recurrenceSeriesID else {
            var updatedTask = task
            updatedTask.linkedSubtaskID = nil
            updatedTask.contributionValue = nil
            try update(updatedTask)
            return
        }

        let storedTasks = try modelContext.fetch(FetchDescriptor<StoredTask>())
        storedTasks
            .filter { storedTask in
                storedTask.isCompleted == false &&
                storedTask.recurrenceSeriesID == recurrenceSeriesID
            }
            .forEach { storedTask in
                var updatedTask = storedTask.domainModel
                updatedTask.linkedSubtaskID = nil
                updatedTask.contributionValue = nil
                storedTask.update(from: updatedTask)
            }

        try modelContext.save()
        notifyTasksChanged()
    }

    func task(id: UUID) throws -> FocusTask? {
        let taskID = id
        let descriptor = FetchDescriptor<StoredTask>(
            predicate: #Predicate<StoredTask> { $0.id == taskID }
        )
        return try modelContext.fetch(descriptor).first?.domainModel
    }

    func completeTask(
        id: UUID,
        completedAt: Date,
        calendar: Calendar = .autoupdatingCurrent
    ) throws {
        let taskID = id
        let descriptor = FetchDescriptor<StoredTask>(
            predicate: #Predicate<StoredTask> { $0.id == taskID }
        )
        guard let storedTask = try modelContext.fetch(descriptor).first else {
            return
        }

        let currentTask = storedTask.domainModel
        guard currentTask.isCompleted == false else {
            return
        }

        var updatedTask = currentTask
        updatedTask.isCompleted = true
        updatedTask.completedAt = completedAt
        storedTask.update(from: updatedTask)

        if let successor = recurringSuccessor(for: updatedTask, calendar: calendar) {
            modelContext.insert(StoredTask(task: successor))
        }

        try modelContext.save()
        notifyTasksChanged()
    }

    func restoreTask(id: UUID) throws {
        let taskID = id
        let descriptor = FetchDescriptor<StoredTask>(
            predicate: #Predicate<StoredTask> { $0.id == taskID }
        )
        guard let storedTask = try modelContext.fetch(descriptor).first else {
            return
        }

        let currentTask = storedTask.domainModel
        guard currentTask.isCompleted else {
            return
        }

        var updatedTask = currentTask
        updatedTask.isCompleted = false
        updatedTask.completedAt = nil
        storedTask.update(from: updatedTask)

        if let recurrenceSeriesID = currentTask.recurrenceSeriesID {
            try cleanupUncompletedRecurringSuccessors(for: recurrenceSeriesID, except: taskID)
        } else {
            try modelContext.save()
            notifyTasksChanged()
        }
    }

    func cleanupUncompletedRecurringSuccessors(for recurrenceSeriesID: UUID, except preservedID: UUID) throws {
        let allStored = try modelContext.fetch(FetchDescriptor<StoredTask>())
        allStored
            .filter { stored in
                stored.id != preservedID &&
                stored.isCompleted == false &&
                stored.recurrenceSeriesID == recurrenceSeriesID
            }
            .forEach(modelContext.delete)
        try modelContext.save()
        notifyTasksChanged()
    }

    func delete(id: UUID) throws {
        let taskID = id
        let descriptor = FetchDescriptor<StoredTask>(
            predicate: #Predicate<StoredTask> { $0.id == taskID }
        )
        if let storedTask = try modelContext.fetch(descriptor).first {
            modelContext.delete(storedTask)
            try modelContext.save()
            notifyTasksChanged()
        }
    }

    func fetchAll() throws -> [FocusTask] {
        let descriptor = FetchDescriptor<StoredTask>()
        return try modelContext.fetch(descriptor).map { $0.domainModel }
    }

    func deleteCompleted() throws {
        let descriptor = FetchDescriptor<StoredTask>()
        try modelContext.fetch(descriptor)
            .filter(\.isCompleted)
            .forEach(modelContext.delete)
        try modelContext.save()
        notifyTasksChanged()
    }

    func deleteAll() throws {
        let descriptor = FetchDescriptor<StoredTask>()
        try modelContext.fetch(descriptor).forEach(modelContext.delete)
        try modelContext.save()
        notifyTasksChanged()
    }

    private func recurringSuccessor(
        for task: FocusTask,
        calendar: Calendar
    ) -> FocusTask? {
        guard task.repeatRule != .none else {
            return nil
        }
        guard let completedAt = task.completedAt else {
            return nil
        }
        let currentRemainingCount = task.repeatRemainingCount ?? task.repeatTotalCount
        if let currentRemainingCount, currentRemainingCount <= 1 {
            return nil
        }
        guard let visibleFrom = nextVisibleDate(for: task, after: completedAt, calendar: calendar) else {
            return nil
        }

        return FocusTask(
            title: task.title,
            details: task.details,
            estimatedMinutes: task.estimatedMinutes,
            priority: task.priority,
            isCountUp: task.isCountUp,
            subtasks: task.resettingSubtasks(),
            createdAt: visibleFrom,
            linkedSubtaskID: task.linkedSubtaskID,
            contributionValue: task.contributionValue,
            repeatRule: task.repeatRule,
            repeatWeekday: task.repeatWeekday,
            repeatTotalCount: task.repeatTotalCount,
            repeatRemainingCount: currentRemainingCount.map { $0 - 1 },
            visibleFrom: visibleFrom,
            recurrenceSeriesID: task.recurrenceSeriesID ?? UUID(),
            displayOrder: task.displayOrder
        )
    }

    private func nextVisibleDate(
        for task: FocusTask,
        after completionDate: Date,
        calendar: Calendar
    ) -> Date? {
        switch task.repeatRule {
        case .none:
            return nil
        case .daily:
            let nextDay = calendar.date(byAdding: .day, value: 1, to: completionDate) ?? completionDate
            return dateAtSixAM(on: nextDay, calendar: calendar)
        case .weekly:
            guard let repeatWeekday = task.repeatWeekday else {
                return nil
            }
            var components = DateComponents()
            components.weekday = repeatWeekday.calendarWeekday
            components.hour = 6
            components.minute = 0
            components.second = 0
            return calendar.nextDate(
                after: completionDate,
                matching: components,
                matchingPolicy: .nextTime,
                direction: .forward
            )
        }
    }

    private func dateAtSixAM(on date: Date, calendar: Calendar) -> Date? {
        var components = calendar.dateComponents([.year, .month, .day], from: date)
        components.hour = 6
        components.minute = 0
        components.second = 0
        return calendar.date(from: components)
    }
}
