import Foundation

/// Focused domain store owning Task CRUD, completion lifecycle, manual reordering,
/// and a bounded 2-day LRU cache of resolved day tasks so SwiftUI redraws never
/// re-query SQLite or re-decode recurrence/color JSON blobs.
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

    init(
        taskRepository: TaskRepository,
        maxCachedDays: Int = 2,
        areaProvider: @escaping () -> (areasByID: [UUID: AreaDescriptor], defaultArea: AreaDescriptor)
    ) {
        self.taskRepository = taskRepository
        self.maxCachedDays = max(1, maxCachedDays)
        self.areaProvider = areaProvider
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

    /// Lightweight report query for a single day's completed tasks. Reuses the bounded cache
    /// when available, otherwise performs a single 1-day predicated fetch.
    func completedTaskReportEntries(
        onDay date: Date,
        asOf now: Date = Date(),
        calendar: Calendar = .current
    ) -> [CompletedTaskReportEntry] {
        let viewedDay = calendar.startOfDay(for: date)
        let todayDay = calendar.startOfDay(for: now)
        let key = CacheKey(
            viewedDay: viewedDay,
            todayDay: todayDay,
            timeZoneID: calendar.timeZone.identifier
        )
        if let hit = cache[key] {
            return hit.resolved.completedTasks.map { item in
                CompletedTaskReportEntry(
                    id: item.completion.id,
                    name: item.completion.taskNameSnapshot,
                    details: item.completion.detailsSnapshot,
                    areaName: item.areaName,
                    areaColorRGBA: item.areaColorRGBA,
                    wasRecurring: item.completion.wasRecurring
                )
            }
        }

        let (areasByID, _) = areaProvider()
        let completions = taskRepository.fetchCompletions(onDay: viewedDay, calendar: calendar).map(\.record)
        return completions.map { completion in
            CompletedTaskReportEntry(
                id: completion.id,
                name: completion.taskNameSnapshot,
                details: completion.detailsSnapshot,
                areaName: completion.resolvedAreaName(areasByID: areasByID),
                areaColorRGBA: completion.resolvedColorRGBA(areasByID: areasByID),
                wasRecurring: completion.wasRecurring
            )
        }
    }

    @discardableResult
    func createTask(
        name: String,
        details: String = "",
        areaID: UUID? = nil,
        dueDate: Date? = nil,
        isRecurring: Bool = false,
        recurrence: TaskRecurrence? = nil,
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
            calendar: calendar
        )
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
        revision += 1
    }
}
