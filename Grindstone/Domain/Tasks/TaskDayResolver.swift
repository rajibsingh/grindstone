import Foundation

/// Visual/behavioral state of a task occurrence resolved for a specific viewed day.
enum DayTaskStatus: Equatable, Hashable, Sendable {
    /// Scheduled for the viewed day (Today or an editable future one-off task).
    case due
    /// Rolled over onto Today from an earlier missed scheduled/due date.
    case overdue(originalDate: Date)
    /// Past day: originally due/scheduled on this past day and not completed yet (retroactively checkable).
    case incomplete
    /// Future day: projected recurring occurrence (displayed as read-only preview).
    case upcomingReadOnly
}

/// Immutable active task entry resolved for the currently viewed Planner day.
struct ResolvedActiveTask: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let task: TaskItemRecord
    let area: AreaDescriptor
    let scheduledDate: Date
    let status: DayTaskStatus

    var isEditable: Bool {
        status != .upcomingReadOnly
    }

    var isCompletable: Bool {
        status != .upcomingReadOnly
    }

    var isOverdue: Bool {
        if case .overdue = status { return true }
        return false
    }
}

/// Immutable completed task entry resolved for a specific completion date.
struct ResolvedCompletedTask: Identifiable, Equatable, Hashable, Sendable {
    let completion: TaskCompletionRecord
    let areaName: String
    let areaColorRGBA: RGBAColor
    let sourceTask: TaskItemRecord?

    var id: UUID { completion.id }
}

/// Immutable projection of a task owned by a Manual Time Block (either planned/open or completed).
struct ManualBlockOwnedTask: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let taskID: UUID
    let completionID: UUID?
    let name: String
    let details: String
    let areaName: String
    let areaColorRGBA: RGBAColor
    let wasRecurring: Bool

    var isCompleted: Bool {
        completionID != nil
    }
}

/// Combined active + completed task resolution for a single viewed day.
struct ResolvedDayTasks: Equatable, Sendable {
    let viewedDay: Date
    let activeTasks: [ResolvedActiveTask]
    let completedTasks: [ResolvedCompletedTask]
}

/// Pure, unit-testable day-resolution engine for one-off and recurring tasks.
/// Handles rollover, overdue vs. incomplete labeling, future read-only recurring projections,
/// retroactive completion checks, and initial Area-grouped + manual ordering.
enum TaskDayResolver {
    static func resolve(
        forDay date: Date,
        today now: Date = Date(),
        tasks: [TaskItemRecord],
        completions: [TaskCompletionRecord],
        areasByID: [UUID: AreaDescriptor],
        defaultArea: AreaDescriptor,
        calendar: Calendar = .current
    ) -> ResolvedDayTasks {
        let viewedDay = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: now)
        let tasksByID = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })

        // Index completions for fast O(1) lookups.
        var completedOneOffTaskIDs = Set<UUID>()
        var completedRecurringKeys = Set<RecurringCompletionKey>()
        var dayCompletions: [TaskCompletionRecord] = []

        for completion in completions {
            if calendar.isDate(completion.completedDate, inSameDayAs: viewedDay) {
                dayCompletions.append(completion)
            }
            if completion.wasRecurring {
                let normalizedScheduled = calendar.startOfDay(for: completion.scheduledDate)
                completedRecurringKeys.insert(RecurringCompletionKey(taskID: completion.taskID, scheduledDay: normalizedScheduled))
            } else {
                completedOneOffTaskIDs.insert(completion.taskID)
            }
        }

        let resolvedCompleted: [ResolvedCompletedTask] = dayCompletions
            .sorted { lhs, rhs in
                if lhs.completedAt != rhs.completedAt {
                    return lhs.completedAt < rhs.completedAt
                }
                return lhs.taskNameSnapshot.localizedCaseInsensitiveCompare(rhs.taskNameSnapshot) == .orderedAscending
            }
            .map { completion in
                ResolvedCompletedTask(
                    completion: completion,
                    areaName: completion.resolvedAreaName(areasByID: areasByID),
                    areaColorRGBA: completion.resolvedColorRGBA(areasByID: areasByID),
                    sourceTask: tasksByID[completion.taskID]
                )
            }

        var active: [ResolvedActiveTask] = []
        active.reserveCapacity(tasks.count)

        for task in tasks {
            let area = areasByID[task.areaID] ?? defaultArea
            if task.isRecurring {
                if let resolved = resolveRecurringTask(
                    task,
                    area: area,
                    viewedDay: viewedDay,
                    today: today,
                    completedKeys: completedRecurringKeys,
                    calendar: calendar
                ) {
                    active.append(resolved)
                }
            } else {
                if let resolved = resolveOneOffTask(
                    task,
                    area: area,
                    viewedDay: viewedDay,
                    today: today,
                    completedOneOffTaskIDs: completedOneOffTaskIDs,
                    calendar: calendar
                ) {
                    active.append(resolved)
                }
            }
        }

        let sortedActive = sortActiveTasks(active)

        return ResolvedDayTasks(
            viewedDay: viewedDay,
            activeTasks: sortedActive,
            completedTasks: resolvedCompleted
        )
    }

    // MARK: - Private Resolution Helpers

    private struct RecurringCompletionKey: Hashable {
        let taskID: UUID
        let scheduledDay: Date
    }

    private static func resolveOneOffTask(
        _ task: TaskItemRecord,
        area: AreaDescriptor,
        viewedDay: Date,
        today: Date,
        completedOneOffTaskIDs: Set<UUID>,
        calendar: Calendar
    ) -> ResolvedActiveTask? {
        // Completed one-off tasks live solely in the Completed section of their completion date.
        guard !task.isCompleted, !completedOneOffTaskIDs.contains(task.id) else { return nil }

        let dueDay = calendar.startOfDay(for: task.dueDate ?? task.createdAt)

        if viewedDay == today {
            if dueDay == today {
                return makeResolved(task: task, area: area, scheduledDate: dueDay, status: .due)
            }
            if dueDay < today {
                return makeResolved(task: task, area: area, scheduledDate: dueDay, status: .overdue(originalDate: dueDay))
            }
            return nil
        } else if viewedDay < today {
            if dueDay == viewedDay {
                return makeResolved(task: task, area: area, scheduledDate: dueDay, status: .incomplete)
            }
            return nil
        } else {
            // Future day: editable scheduled one-off task due on that future date.
            if dueDay == viewedDay {
                return makeResolved(task: task, area: area, scheduledDate: dueDay, status: .due)
            }
            return nil
        }
    }

    private static func resolveRecurringTask(
        _ task: TaskItemRecord,
        area: AreaDescriptor,
        viewedDay: Date,
        today: Date,
        completedKeys: Set<RecurringCompletionKey>,
        calendar: Calendar
    ) -> ResolvedActiveTask? {
        guard let recurrence = task.recurrence else { return nil }
        let startDay = calendar.startOfDay(for: task.recurrenceStartDate)
        let archivedDay = task.archivedOnDay.map { calendar.startOfDay(for: $0) }

        if let archivedDay, viewedDay >= archivedDay {
            return nil
        }

        if viewedDay > today {
            // Future day: read-only upcoming preview if it matches the recurrence schedule.
            guard viewedDay >= startDay, recurrence.matches(day: viewedDay, calendar: calendar) else {
                return nil
            }
            return makeResolved(task: task, area: area, scheduledDate: viewedDay, status: .upcomingReadOnly)
        }

        if viewedDay == today {
            guard today >= startDay else { return nil }
            if recurrence.matches(day: today, calendar: calendar) {
                // Today itself has a scheduled occurrence; any previous missed occurrence stays
                // marked Incomplete on its own past day and does not roll over onto Today.
                let todayKey = RecurringCompletionKey(taskID: task.id, scheduledDay: today)
                guard !completedKeys.contains(todayKey) else { return nil }
                return makeResolved(task: task, area: area, scheduledDate: today, status: .due)
            }

            // No recurrence scheduled for Today: roll over the most recent missed occurrence, if uncompleted.
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
                  let mostRecent = recurrence.mostRecentOccurrence(
                    onOrBefore: yesterday,
                    notBefore: startDay,
                    calendar: calendar
                  ) else {
                return nil
            }
            let recentKey = RecurringCompletionKey(taskID: task.id, scheduledDay: mostRecent)
            guard !completedKeys.contains(recentKey) else { return nil }
            return makeResolved(task: task, area: area, scheduledDate: mostRecent, status: .overdue(originalDate: mostRecent))
        }

        // Past day (`viewedDay < today`): show as Incomplete if scheduled that day and not completed.
        guard viewedDay >= startDay, recurrence.matches(day: viewedDay, calendar: calendar) else {
            return nil
        }
        let pastKey = RecurringCompletionKey(taskID: task.id, scheduledDay: viewedDay)
        guard !completedKeys.contains(pastKey) else { return nil }
        return makeResolved(task: task, area: area, scheduledDate: viewedDay, status: .incomplete)
    }

    private static func makeResolved(
        task: TaskItemRecord,
        area: AreaDescriptor,
        scheduledDate: Date,
        status: DayTaskStatus
    ) -> ResolvedActiveTask {
        ResolvedActiveTask(
            id: "\(task.id.uuidString)-\(Int(scheduledDate.timeIntervalSince1970))",
            task: task,
            area: area,
            scheduledDate: scheduledDate,
            status: status
        )
    }

    /// Sorts active tasks alphabetically by Area initially, while preserving any user-defined
    /// manual drag order and naturally grouping newly added tasks alongside their Area.
    private static func sortActiveTasks(_ items: [ResolvedActiveTask]) -> [ResolvedActiveTask] {
        let byAreaComparator: (ResolvedActiveTask, ResolvedActiveTask) -> Bool = { lhs, rhs in
            let areaOrder = lhs.area.name.localizedCaseInsensitiveCompare(rhs.area.name)
            if areaOrder != .orderedSame {
                return areaOrder == .orderedAscending
            }
            if lhs.task.createdAt != rhs.task.createdAt {
                return lhs.task.createdAt < rhs.task.createdAt
            }
            return lhs.task.id.uuidString < rhs.task.id.uuidString
        }

        let ordered = items.filter { $0.task.manualSortOrder != nil }
        if ordered.isEmpty {
            return items.sorted(by: byAreaComparator)
        }

        var result = ordered.sorted { lhs, rhs in
            let lhsOrder = lhs.task.manualSortOrder ?? Int.max
            let rhsOrder = rhs.task.manualSortOrder ?? Int.max
            if lhsOrder != rhsOrder {
                return lhsOrder < rhsOrder
            }
            return byAreaComparator(lhs, rhs)
        }

        let unordered = items
            .filter { $0.task.manualSortOrder == nil }
            .sorted(by: byAreaComparator)

        for item in unordered {
            if let lastSameAreaIndex = result.lastIndex(where: { $0.area.id == item.area.id }) {
                result.insert(item, at: lastSameAreaIndex + 1)
            } else {
                result.append(item)
            }
        }

        return result
    }
}
