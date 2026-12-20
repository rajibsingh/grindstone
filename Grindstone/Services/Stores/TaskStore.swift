import Foundation

/// Focused domain store owning Task CRUD, completion lifecycle, manual reordering,
/// Manual Block task ownership, and a bounded 2-day LRU cache of resolved day tasks so SwiftUI
/// redraws never re-query SQLite or re-decode recurrence/color JSON blobs.
@MainActor
@Observable
final class TaskStore {
    private struct CacheKey: Hashable {
        let viewedDay: Date
        let todayDay: Date
        let timeZoneID: String
    }

    private struct CacheEntry {
        let resolved: ResolvedDayTasks
        var lastAccessTick: UInt64
    }

    private let taskRepository: TaskRepository
    private let areaProvider: () -> (areasByID: [UUID: AreaDescriptor], defaultArea: AreaDescriptor)
    private let maxCachedDays: Int

    private(set) var revision: Int = 0

    @ObservationIgnored private var cache: [CacheKey: CacheEntry] = [:]
    @ObservationIgnored private var accessCounter: UInt64 = 0
    @ObservationIgnored private var ownedTasksCache: (blockIDs: Set<UUID>, map: [UUID: [ManualBlockOwnedTask]])?

    init(
        taskRepository: TaskRepository,
        maxCachedDays: Int = 2,
        areaProvider: @escaping () -> (areasByID: [UUID: AreaDescriptor], defaultArea: AreaDescriptor)
    ) {
        self.taskRepository = taskRepository
        self.maxCachedDays = max(1, maxCachedDays)
        self.areaProvider = areaProvider
    }

    func taskRecord(byID id: UUID) -> TaskItemRecord? {
        taskRepository.task(byID: id)?.record
    }

    func resolvedTasks(
        forDay date: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> ResolvedDayTasks {
        let viewedDay = calendar.startOfDay(for: date)
        let todayDay = calendar.startOfDay(for: now)
        let key = CacheKey(
            viewedDay: viewedDay,
            todayDay: todayDay,
            timeZoneID: calendar.timeZone.identifier
        )
        accessCounter &+= 1

        if var hit = cache[key] {
            hit.lastAccessTick = accessCounter
            cache[key] = hit
            return hit.resolved
        }

        let (areasByID, defaultArea) = areaProvider()
        let tasks = taskRepository.fetchActiveCandidateTasks().map(\.record)
        let completions = taskRepository.fetchRelevantCompletions(
            forViewedDay: viewedDay,
            today: todayDay,
            calendar: calendar
        ).map(\.record)

        let resolved = TaskDayResolver.resolve(
            forDay: viewedDay,
            today: todayDay,
            tasks: tasks,
            completions: completions,
            areasByID: areasByID,
            defaultArea: defaultArea,
            calendar: calendar
        )

        if cache.count >= maxCachedDays,
           let oldestKey = cache.min(by: { $0.value.lastAccessTick < $1.value.lastAccessTick })?.key {
            cache.removeValue(forKey: oldestKey)
        }
        cache[key] = CacheEntry(resolved: resolved, lastAccessTick: accessCounter)
        return resolved
    }

    /// Returns planned and completed tasks owned by the given Manual Block IDs (cached by ID set).
    func ownedTasks(forManualBlockIDs blockIDs: Set<UUID>) -> [UUID: [ManualBlockOwnedTask]] {
        guard !blockIDs.isEmpty else { return [:] }
        if let cached = ownedTasksCache, cached.blockIDs == blockIDs {
            return cached.map
        }

        let (areasByID, defaultArea) = areaProvider()
        let fetched = taskRepository.fetchOwnedTaskRecords(forManualBlockIDs: blockIDs)
        var result: [UUID: [ManualBlockOwnedTask]] = [:]

        for completion in fetched.completions {
            guard let blockID = completion.manualBlockID else { continue }
            let record = completion.record
            let entry = ManualBlockOwnedTask(
                id: "completed-\(record.id.uuidString)",
                taskID: record.taskID,
                completionID: record.id,
                name: record.taskNameSnapshot,
                details: record.detailsSnapshot,
                areaName: record.resolvedAreaName(areasByID: areasByID),
                areaColorRGBA: record.resolvedColorRGBA(areasByID: areasByID),
                wasRecurring: record.wasRecurring
            )
            result[blockID, default: []].append(entry)
        }

        for task in fetched.plannedTasks {
            guard let blockID = task.linkedManualBlockID else { continue }
            let area = areasByID[task.areaID] ?? defaultArea
            let entry = ManualBlockOwnedTask(
                id: "planned-\(task.id.uuidString)",
                taskID: task.id,
                completionID: nil,
                name: task.name,
                details: task.details,
                areaName: area.name,
                areaColorRGBA: area.colorRGBA,
                wasRecurring: task.isRecurring
            )
            result[blockID, default: []].append(entry)
        }

        ownedTasksCache = (blockIDs: blockIDs, map: result)
        return result
    }

    /// Returns both standalone completed tasks (`manualBlockID == nil`) for `date` and completed tasks
    /// grouped by owning Manual Block ID (for the day's Manual Blocks).
    func reportCompletedTasks(
        onDay date: Date,
        manualBlockIDs: Set<UUID>,
        asOf now: Date = Date(),
        calendar: Calendar = .current
    ) -> (standalone: [CompletedTaskReportEntry], byManualBlockID: [UUID: [CompletedTaskReportEntry]]) {
        let viewedDay = calendar.startOfDay(for: date)
        let (areasByID, _) = areaProvider()

        let dayCompletions = taskRepository.fetchCompletions(onDay: viewedDay, calendar: calendar).map(\.record)
        let standalone = dayCompletions
            .filter { $0.manualBlockID == nil }
            .map { completion in
                CompletedTaskReportEntry(
                    id: completion.id,
                    name: completion.taskNameSnapshot,
                    details: completion.detailsSnapshot,
                    areaName: completion.resolvedAreaName(areasByID: areasByID),
                    areaColorRGBA: completion.resolvedColorRGBA(areasByID: areasByID),
                    wasRecurring: completion.wasRecurring
                )
            }

        var byBlock: [UUID: [CompletedTaskReportEntry]] = [:]
        if !manualBlockIDs.isEmpty {
            let owned = ownedTasks(forManualBlockIDs: manualBlockIDs)
            for (blockID, items) in owned {
                let completedOnly = items.compactMap { item -> CompletedTaskReportEntry? in
                    guard let completionID = item.completionID else { return nil }
                    return CompletedTaskReportEntry(
                        id: completionID,
                        name: item.name,
                        details: item.details,
                        areaName: item.areaName,
                        areaColorRGBA: item.areaColorRGBA,
                        wasRecurring: item.wasRecurring
                    )
                }
                if !completedOnly.isEmpty {
                    byBlock[blockID] = completedOnly
                }
            }
        }

        return (standalone: standalone, byManualBlockID: byBlock)
    }

    @discardableResult
    func createTask(
        name: String,
        details: String = "",
        areaID: UUID? = nil,
        dueDate: Date? = nil,
        isRecurring: Bool = false,
        recurrence: TaskRecurrence? = nil,
        durationMinutes: Int = TaskItemRecord.defaultDurationMinutes,
        today: Date = Date(),
        calendar: Calendar = .current
    ) -> TaskItemRecord {
        let (areasByID, defaultArea) = areaProvider()
        let resolvedAreaID = areaID.flatMap { areasByID[$0]?.id } ?? defaultArea.id
        let created = taskRepository.createTask(
            name: name,
            details: details,
            areaID: resolvedAreaID,
            dueDate: dueDate,
            isRecurring: isRecurring,
            recurrence: recurrence,
            durationMinutes: durationMinutes,
            today: today,
            calendar: calendar
        )
        invalidateCacheAndBumpRevision()
        return created.record
    }

    func updateTask(
        id: UUID,
        name: String,
        details: String,
        areaID: UUID,
        dueDate: Date?,
        isRecurring: Bool,
        recurrence: TaskRecurrence?,
        durationMinutes: Int? = nil,
        today: Date = Date(),
        calendar: Calendar = .current
    ) {
        let (areasByID, defaultArea) = areaProvider()
        let resolvedAreaID = areasByID[areaID]?.id ?? defaultArea.id
        guard taskRepository.updateTask(
            id: id,
            name: name,
            details: details,
            areaID: resolvedAreaID,
            dueDate: dueDate,
            isRecurring: isRecurring,
            recurrence: recurrence,
            durationMinutes: durationMinutes,
            effectiveFromDay: today,
            calendar: calendar
        ) != nil else { return }
        invalidateCacheAndBumpRevision()
    }

    func deleteTask(id: UUID, today: Date = Date(), calendar: Calendar = .current) {
        taskRepository.deleteTask(id: id, today: today, calendar: calendar)
        invalidateCacheAndBumpRevision()
    }

    func completeTask(
        _ resolved: ResolvedActiveTask,
        onViewedDay viewedDay: Date,
        manualBlockID: UUID? = nil,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        guard resolved.isCompletable else { return }
        let normalizedToday = calendar.startOfDay(for: now)
        let normalizedViewed = calendar.startOfDay(for: viewedDay)
        let defaultCompletedDate = min(normalizedViewed, normalizedToday)
        _ = taskRepository.completeTask(
            task: resolved.task,
            area: resolved.area,
            scheduledDate: resolved.scheduledDate,
            completedDate: defaultCompletedDate,
            completedAt: now,
            manualBlockID: manualBlockID,
            calendar: calendar
        )
        invalidateCacheAndBumpRevision()
    }

    func completeTaskByID(
        taskID: UUID,
        scheduledDate: Date,
        completedDate: Date,
        manualBlockID: UUID,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        guard let persisted = taskRepository.task(byID: taskID) else { return }
        let (areasByID, defaultArea) = areaProvider()
        let area = areasByID[persisted.areaID] ?? defaultArea
        _ = taskRepository.completeTask(
            task: persisted.record,
            area: area,
            scheduledDate: scheduledDate,
            completedDate: completedDate,
            completedAt: now,
            manualBlockID: manualBlockID,
            calendar: calendar
        )
        invalidateCacheAndBumpRevision()
    }

    func linkOpenTask(
        taskID: UUID,
        toManualBlockID manualBlockID: UUID,
        scheduledDate: Date,
        calendar: Calendar = .current
    ) {
        taskRepository.linkOpenTask(
            taskID: taskID,
            toManualBlockID: manualBlockID,
            scheduledDate: scheduledDate,
            calendar: calendar
        )
        invalidateCacheAndBumpRevision()
    }

    func unlinkOpenTask(taskID: UUID) {
        taskRepository.unlinkOpenTask(taskID: taskID)
        invalidateCacheAndBumpRevision()
    }

    func linkCompletion(completionID: UUID, toManualBlockID manualBlockID: UUID) {
        taskRepository.linkCompletion(completionID: completionID, toManualBlockID: manualBlockID)
        invalidateCacheAndBumpRevision()
    }

    func unlinkCompletion(completionID: UUID) {
        taskRepository.unlinkCompletion(completionID: completionID)
        invalidateCacheAndBumpRevision()
    }

    func detachTasksFromManualBlock(manualBlockID: UUID) {
        taskRepository.detachTasksFromManualBlock(manualBlockID: manualBlockID)
        invalidateCacheAndBumpRevision()
    }

    func uncompleteTask(completionID: UUID) {
        taskRepository.uncompleteTask(completionID: completionID)
        invalidateCacheAndBumpRevision()
    }

    func updateCompletionDate(
        completionID: UUID,
        newDate: Date,
        today: Date = Date(),
        calendar: Calendar = .current
    ) {
        guard taskRepository.updateCompletionDate(
            completionID: completionID,
            newCompletedDate: newDate,
            today: today,
            calendar: calendar
        ) != nil else { return }
        invalidateCacheAndBumpRevision()
    }

    func reorderActiveTasks(orderedTaskIDs: [UUID]) {
        taskRepository.updateManualSortOrder(orderedTaskIDs: orderedTaskIDs)
        invalidateCacheAndBumpRevision()
    }

    func reassignTasks(fromAreaID: UUID, toAreaID: UUID) {
        taskRepository.reassignTasks(fromAreaID: fromAreaID, toAreaID: toAreaID)
        invalidateCacheAndBumpRevision()
    }

    func invalidateCacheAndBumpRevision() {
        cache.removeAll(keepingCapacity: true)
        ownedTasksCache = nil
        revision += 1
    }
}
