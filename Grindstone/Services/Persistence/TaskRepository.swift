import Foundation
import SwiftData

@MainActor
final class TaskRepository {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    /// Fetches only tasks that can appear in an active day list (all recurring tasks plus
    /// uncompleted one-off tasks), avoiding loading historical completed one-off rows into memory.
    func fetchActiveCandidateTasks() -> [TaskItem] {
        let predicate = #Predicate<TaskItem> { item in
            item.isRecurring || !item.isCompleted
        }
        let descriptor = FetchDescriptor<TaskItem>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    func task(byID id: UUID) -> TaskItem? {
        let predicate = #Predicate<TaskItem> { $0.id == id }
        var descriptor = FetchDescriptor<TaskItem>(predicate: predicate)
        descriptor.fetchLimit = 1
        return (try? modelContext.fetch(descriptor))?.first
    }

    /// Bounded query fetching only the `TaskCompletion` rows required to resolve `viewedDay`
    /// relative to `today`:
    /// - Completions whose `completedDate` falls on `viewedDay` (for the Completed section)
    /// - For recurring tasks on Today: `scheduledDate` within `[today - 7d, today + 1d)`
    /// - For recurring tasks on a past day: `scheduledDate` on `viewedDay`
    /// - For future days: no recurring completions needed
    func fetchRelevantCompletions(
        forViewedDay viewedDay: Date,
        today: Date,
        calendar: Calendar = .current
    ) -> [TaskCompletion] {
        let viewedBounds = calendar.dayBounds(for: viewedDay)
        let viewedStart = viewedBounds.start
        let viewedEnd = viewedBounds.end
        let todayStart = calendar.startOfDay(for: today)

        let predicate: Predicate<TaskCompletion>
        if viewedStart == todayStart {
            let lookbackStart = calendar.date(byAdding: .day, value: -7, to: todayStart) ?? todayStart
            predicate = #Predicate<TaskCompletion> { completion in
                (completion.completedDate >= viewedStart && completion.completedDate < viewedEnd)
                    || (completion.wasRecurring && completion.scheduledDate >= lookbackStart && completion.scheduledDate < viewedEnd)
            }
        } else if viewedStart < todayStart {
            predicate = #Predicate<TaskCompletion> { completion in
                (completion.completedDate >= viewedStart && completion.completedDate < viewedEnd)
                    || (completion.wasRecurring && completion.scheduledDate >= viewedStart && completion.scheduledDate < viewedEnd)
            }
        } else {
            predicate = #Predicate<TaskCompletion> { completion in
                completion.completedDate >= viewedStart && completion.completedDate < viewedEnd
            }
        }

        let descriptor = FetchDescriptor<TaskCompletion>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.completedAt, order: .forward)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    func fetchCompletions(onDay date: Date, calendar: Calendar = .current) -> [TaskCompletion] {
        let bounds = calendar.dayBounds(for: date)
        let start = bounds.start
        let end = bounds.end
        let predicate = #Predicate<TaskCompletion> { completion in
            completion.completedDate >= start && completion.completedDate < end
        }
        let descriptor = FetchDescriptor<TaskCompletion>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.completedAt, order: .forward)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    func completion(byID id: UUID) -> TaskCompletion? {
        let predicate = #Predicate<TaskCompletion> { $0.id == id }
        var descriptor = FetchDescriptor<TaskCompletion>(predicate: predicate)
        descriptor.fetchLimit = 1
        return (try? modelContext.fetch(descriptor))?.first
    }

    private func hasAnyCompletion(forTaskID taskID: UUID) -> Bool {
        let predicate = #Predicate<TaskCompletion> { $0.taskID == taskID }
        var descriptor = FetchDescriptor<TaskCompletion>(predicate: predicate)
        descriptor.fetchLimit = 1
        return ((try? modelContext.fetch(descriptor))?.isEmpty == false)
    }

    @discardableResult
    func createTask(
        name: String,
        details: String = "",
        areaID: UUID,
        dueDate: Date?,
        isRecurring: Bool,
        recurrence: TaskRecurrence?,
        durationMinutes: Int = TaskItemRecord.defaultDurationMinutes,
        today: Date = Date(),
        calendar: Calendar = .current
    ) -> TaskItem {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDetails = details.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedToday = calendar.startOfDay(for: today)
        let normalizedDue = isRecurring ? nil : calendar.startOfDay(for: dueDate ?? today)

        let item = TaskItem(
            name: trimmedName.isEmpty ? "Untitled Task" : trimmedName,
            details: trimmedDetails,
            areaID: areaID,
            dueDate: normalizedDue,
            isRecurring: isRecurring,
            recurrence: isRecurring ? (recurrence ?? .daily) : nil,
            recurrenceStartDate: normalizedToday,
            durationMinutes: durationMinutes
        )
        modelContext.insert(item)
        saveContext()
        return item
    }

    @discardableResult
    func updateTask(
        id: UUID,
        name: String,
        details: String,
        areaID: UUID,
        dueDate: Date?,
        isRecurring: Bool,
        recurrence: TaskRecurrence?,
        durationMinutes: Int? = nil,
        effectiveFromDay today: Date = Date(),
        calendar: Calendar = .current
    ) -> TaskItem? {
        guard let item = task(byID: id) else { return nil }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDetails = details.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedToday = calendar.startOfDay(for: today)

        let recurrenceChanged = (item.isRecurring != isRecurring)
            || (isRecurring && item.recurrence != (recurrence ?? .daily))

        item.name = trimmedName.isEmpty ? item.name : trimmedName
        item.details = trimmedDetails
        item.areaID = areaID
        item.isRecurring = isRecurring
        item.dueDate = isRecurring ? nil : calendar.startOfDay(for: dueDate ?? item.dueDate ?? today)
        item.recurrence = isRecurring ? (recurrence ?? .daily) : nil
        if let durationMinutes {
            item.durationMinutes = TaskItemRecord.normalizedDurationMinutes(durationMinutes)
        }
        if isRecurring {
            item.isCompleted = false
        }

        // When recurrence settings change, take effect from today forward without fabricating
        // missed occurrences on past days (all past completion records stay intact).
        if recurrenceChanged {
            item.recurrenceStartDate = normalizedToday
        }

        saveContext()
        return item
    }

    /// Deletes a task. For recurring tasks with historical records, archives from `today` forward
    /// so past records remain intact while disappearing from today and future days.
    func deleteTask(id: UUID, today: Date = Date(), calendar: Calendar = .current) {
        guard let item = task(byID: id) else { return }
        if item.isRecurring {
            let normalizedToday = calendar.startOfDay(for: today)
            let createdTodayOrLater = calendar.startOfDay(for: item.recurrenceStartDate) >= normalizedToday
            if createdTodayOrLater && !hasAnyCompletion(forTaskID: id) {
                modelContext.delete(item)
            } else {
                item.archivedOnDay = normalizedToday
            }
        } else {
            modelContext.delete(item)
        }
        saveContext()
    }

    @discardableResult
    func completeTask(
        task: TaskItemRecord,
        area: AreaDescriptor,
        scheduledDate: Date,
        completedDate: Date,
        completedAt: Date = Date(),
        manualBlockID: UUID? = nil,
        calendar: Calendar = .current
    ) -> TaskCompletion {
        let normalizedScheduled = calendar.startOfDay(for: scheduledDate)
        let normalizedCompleted = calendar.startOfDay(for: completedDate)
        let persisted = self.task(byID: task.id)

        // If no explicit block ID was passed, preserve any planned block association for this occurrence.
        var effectiveBlockID = manualBlockID
        if effectiveBlockID == nil,
           let persisted,
           let plannedBlockID = persisted.linkedManualBlockID {
            let matchesOccurrence = persisted.linkedScheduledDate.map {
                calendar.isDate($0, inSameDayAs: normalizedScheduled)
            } ?? true
            if matchesOccurrence {
                effectiveBlockID = plannedBlockID
            }
        }

        let completion = TaskCompletion(
            taskID: task.id,
            scheduledDate: normalizedScheduled,
            completedDate: normalizedCompleted,
            completedAt: completedAt,
            taskNameSnapshot: task.name,
            detailsSnapshot: task.details,
            areaID: area.id,
            areaNameSnapshot: area.name,
            areaColorSnapshotRGBA: area.colorRGBA,
            wasRecurring: task.isRecurring,
            manualBlockID: effectiveBlockID
        )
        modelContext.insert(completion)
        if let persisted {
            if !task.isRecurring {
                persisted.isCompleted = true
            }
            persisted.linkedManualBlockID = nil
            persisted.linkedScheduledDate = nil
        }
        saveContext()
        return completion
    }

    func linkOpenTask(
        taskID: UUID,
        toManualBlockID manualBlockID: UUID,
        scheduledDate: Date,
        calendar: Calendar = .current
    ) {
        guard let item = task(byID: taskID) else { return }
        item.linkedManualBlockID = manualBlockID
        item.linkedScheduledDate = calendar.startOfDay(for: scheduledDate)
        saveContext()
    }

    func unlinkOpenTask(taskID: UUID) {
        guard let item = task(byID: taskID) else { return }
        item.linkedManualBlockID = nil
        item.linkedScheduledDate = nil
        saveContext()
    }

    func linkCompletion(completionID: UUID, toManualBlockID manualBlockID: UUID) {
        guard let record = completion(byID: completionID) else { return }
        record.manualBlockID = manualBlockID
        saveContext()
    }

    func unlinkCompletion(completionID: UUID) {
        guard let record = completion(byID: completionID) else { return }
        record.manualBlockID = nil
        saveContext()
    }

    /// Detaches all planned open tasks and completed tasks from a deleted Manual Block.
    /// Completed tasks stay completed (as standalone completed tasks); open tasks remain open.
    func detachTasksFromManualBlock(manualBlockID: UUID) {
        let blockID: UUID? = manualBlockID
        let completionPredicate = #Predicate<TaskCompletion> { $0.manualBlockID == blockID }
        let linkedCompletions = (try? modelContext.fetch(FetchDescriptor<TaskCompletion>(predicate: completionPredicate))) ?? []
        var didMutate = false
        for completion in linkedCompletions {
            completion.manualBlockID = nil
            didMutate = true
        }

        let taskPredicate = #Predicate<TaskItem> { $0.linkedManualBlockID == blockID }
        let linkedTasks = (try? modelContext.fetch(FetchDescriptor<TaskItem>(predicate: taskPredicate))) ?? []
        for task in linkedTasks {
            task.linkedManualBlockID = nil
            task.linkedScheduledDate = nil
            didMutate = true
        }

        if didMutate {
            saveContext()
        }
    }

    /// Bounded query fetching only open tasks and completed task records owned by the specified Manual Blocks.
    func fetchOwnedTaskRecords(
        forManualBlockIDs blockIDs: Set<UUID>
    ) -> (plannedTasks: [TaskItem], completions: [TaskCompletion]) {
        guard !blockIDs.isEmpty else { return ([], []) }

        let taskPredicate = #Predicate<TaskItem> { item in
            if let linkedID = item.linkedManualBlockID {
                return !item.isCompleted && blockIDs.contains(linkedID)
            } else {
                return false
            }
        }
        let planned = (try? modelContext.fetch(
            FetchDescriptor<TaskItem>(
                predicate: taskPredicate,
                sortBy: [SortDescriptor(\.createdAt, order: .forward)]
            )
        )) ?? []

        let completionPredicate = #Predicate<TaskCompletion> { completion in
            if let linkedID = completion.manualBlockID {
                return blockIDs.contains(linkedID)
            } else {
                return false
            }
        }
        let completions = (try? modelContext.fetch(
            FetchDescriptor<TaskCompletion>(
                predicate: completionPredicate,
                sortBy: [SortDescriptor(\.completedAt, order: .forward)]
            )
        )) ?? []

        return (planned, completions)
    }

    func uncompleteTask(completionID: UUID) {
        guard let record = completion(byID: completionID) else { return }
        if !record.wasRecurring, let persisted = task(byID: record.taskID) {
            persisted.isCompleted = false
        }
        modelContext.delete(record)
        saveContext()
    }

    /// Updates a completed task's completion date (clamped to `<= today`).
    @discardableResult
    func updateCompletionDate(
        completionID: UUID,
        newCompletedDate: Date,
        today: Date = Date(),
        calendar: Calendar = .current
    ) -> TaskCompletion? {
        guard let record = completion(byID: completionID) else { return nil }
        let normalizedToday = calendar.startOfDay(for: today)
        let clamped = min(calendar.startOfDay(for: newCompletedDate), normalizedToday)
        record.completedDate = clamped
        saveContext()
        return record
    }

    /// Persists the user's manual drag-reordered sequence for only the reordered task IDs.
    func updateManualSortOrder(orderedTaskIDs: [UUID]) {
        guard !orderedTaskIDs.isEmpty else { return }
        let idSet = Set(orderedTaskIDs)
        let predicate = #Predicate<TaskItem> { idSet.contains($0.id) }
        let affected = (try? modelContext.fetch(FetchDescriptor<TaskItem>(predicate: predicate))) ?? []
        let byID = Dictionary(uniqueKeysWithValues: affected.map { ($0.id, $0) })
        for (index, id) in orderedTaskIDs.enumerated() {
            byID[id]?.manualSortOrder = index
        }
        saveContext()
    }

    /// Reassigns all tasks belonging to a deleted Area onto the default fallback Area.
    func reassignTasks(fromAreaID: UUID, toAreaID: UUID) {
        let predicate = #Predicate<TaskItem> { $0.areaID == fromAreaID }
        let affected = (try? modelContext.fetch(FetchDescriptor<TaskItem>(predicate: predicate))) ?? []
        guard !affected.isEmpty else { return }
        for item in affected {
            item.areaID = toAreaID
        }
        saveContext()
    }

    private func saveContext() {
        try? modelContext.save()
    }
}
