import Foundation
import SwiftData
import Testing
@testable import Grindstone

@MainActor
@Suite("Areas, Tasks & Coordinator Integration")
struct AreaAndTaskRepositoryTests {
    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema([
            Area.self,
            Activity.self,
            FocusSession.self,
            ManualTimeBlock.self,
            TaskItem.self,
            TaskCompletion.self
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "com.grindstone.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (defaults, suiteName)
    }

    @Test("Seeds starter Areas with undeletable General default that can be renamed and recolored")
    func seedsStarterAreasAndProtectsDefaultFromDeletion() throws {
        let container = try makeInMemoryContainer()
        let repo = AreaRepository(modelContext: container.mainContext)

        let seeded = repo.seedStarterAreasIfNeeded()
        #expect(seeded.count == 6)
        let names = seeded.map(\.name)
        #expect(names == ["Academic", "Artistic", "Family", "General", "Health", "Professional"])

        let defaultArea = try #require(repo.defaultArea())
        #expect(defaultArea.isDefault)
        #expect(defaultArea.name == "General")

        // Cannot delete default Area
        #expect(!repo.delete(id: defaultArea.id))
        #expect(repo.fetchAll().count == 6)

        // Default Area can be renamed and recolored while remaining undeletable
        let newColor = RGBAColor.activityPalette[6]
        _ = repo.update(id: defaultArea.id, name: "Misc", colorRGBA: newColor)
        let updatedDefault = try #require(repo.defaultArea())
        #expect(updatedDefault.name == "Misc")
        #expect(updatedDefault.colorRGBA == newColor)
        #expect(updatedDefault.isDefault)
        #expect(!repo.delete(id: updatedDefault.id))
    }

    @Test("Deleting an Area reassigns its Activities and Tasks to the default Area and updates colors dynamically")
    func deletingAreaReassignsActivitiesAndTasksToDefault() throws {
        let container = try makeInMemoryContainer()
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let coordinator = AppCoordinator(modelContainer: container, defaults: defaults)
        let health = try #require(coordinator.areas.first(where: { $0.name == "Health" }))
        let professional = try #require(coordinator.areas.first(where: { $0.name == "Professional" }))

        // Rename General to verify fallback uses `isDefault` flag rather than string name
        let defaultID = coordinator.defaultArea.id
        coordinator.updateArea(id: defaultID, name: "Core", colorRGBA: RGBAColor.activityPalette[7])

        coordinator.createActivity(name: "Running", areaID: health.id)
        coordinator.createActivity(name: "Architecture", areaID: professional.id)
        let task = coordinator.taskStore.createTask(name: "Stretch", areaID: health.id, dueDate: Date())
        let now = Date()
        let manualBlock = coordinator.createManualBlock(
            title: "Physio Visit",
            areaID: health.id,
            notes: "Knee mobility check",
            startedAt: now,
            endedAt: now.addingTimeInterval(1800)
        )

        // Grouped activities sorted alphabetically by Area name
        let groupNames = coordinator.groupedActivitiesByArea.map(\.area.name)
        #expect(groupNames == ["Core", "Health", "Professional"])

        // Updating Health color updates its Activity color dynamically
        let updatedHealthColor = RGBAColor.activityPalette[5]
        coordinator.updateArea(id: health.id, name: "Health", colorRGBA: updatedHealthColor)
        let running = try #require(coordinator.activities.first(where: { $0.name == "Running" }))
        #expect(running.colorRGBA == updatedHealthColor)

        // Deleting Health reassigns Running activity, Stretch task, and Physio manual block to default Area ("Core")
        #expect(coordinator.deleteArea(id: health.id))
        let runningAfter = try #require(coordinator.activities.first(where: { $0.name == "Running" }))
        #expect(runningAfter.areaID == defaultID)
        #expect(runningAfter.areaName == "Core")
        #expect(runningAfter.colorRGBA == RGBAColor.activityPalette[7])

        let resolvedToday = coordinator.taskStore.resolvedTasks(forDay: Date())
        let reassignedTask = try #require(resolvedToday.activeTasks.first(where: { $0.task.id == task.id }))
        #expect(reassignedTask.area.id == defaultID)
        #expect(reassignedTask.area.name == "Core")

        let manualBlocksAfter = coordinator.manualBlocks(onDay: now)
        let reassignedManual = try #require(manualBlocksAfter.first(where: { $0.id == manualBlock.id }))
        #expect(reassignedManual.areaID == defaultID)
        #expect(reassignedManual.notes == "Knee mobility check")
    }

    @Test("Completing a task records completion on viewed day, allows backdating, uncompleting restores active state, and reports include Area without highlighting Past Reports")
    func taskCompletionBackdatingAndReporting() throws {
        let container = try makeInMemoryContainer()
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let mon = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 10))!
        let tue = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 10))!
        let wed = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 10))!

        let coordinator = AppCoordinator(modelContainer: container, defaults: defaults)
        let academic = try #require(coordinator.areas.first(where: { $0.name == "Academic" }))

        let created = coordinator.taskStore.createTask(
            name: "Read paper",
            details: "Section 3",
            areaID: academic.id,
            dueDate: mon,
            isRecurring: false,
            today: mon,
            calendar: calendar
        )

        // Check off rolled-over task on Wednesday
        let wedTasks = coordinator.taskStore.resolvedTasks(forDay: wed, now: wed, calendar: calendar)
        let target = try #require(wedTasks.activeTasks.first(where: { $0.task.id == created.id }))
        coordinator.taskStore.completeTask(target, onViewedDay: wed, now: wed, calendar: calendar)

        let wedAfter = coordinator.taskStore.resolvedTasks(forDay: wed, now: wed, calendar: calendar)
        #expect(wedAfter.completedTasks.count == 1)

        // Backdate completion to Tuesday
        let completionID = wedAfter.completedTasks[0].completion.id
        coordinator.taskStore.updateCompletionDate(completionID: completionID, newDate: tue, today: wed, calendar: calendar)

        let tueReport = coordinator.dayReport(for: tue, asOf: wed, calendar: calendar)
        #expect(tueReport.completedTasks.count == 1)
        #expect(tueReport.completedTasks[0].name == "Read paper")
        #expect(tueReport.completedTasks[0].areaName == "Academic")

        // Past Reports month highlighting does NOT highlight days that only have completed tasks
        let activeDays = coordinator.activeDayNumbers(inMonthContaining: tue, asOf: wed)
        #expect(activeDays.isEmpty)

        // Uncompleting restores the one-off task to active candidate queries and Today's overdue list
        coordinator.taskStore.uncompleteTask(completionID: completionID)
        let wedRestored = coordinator.taskStore.resolvedTasks(forDay: wed, now: wed, calendar: calendar)
        #expect(wedRestored.activeTasks.contains(where: { $0.task.id == created.id && $0.isOverdue }))
    }

    @Test("TaskRepository bounds completion queries so historical completions outside the window are not loaded")
    func taskRepositoryScopedCompletionQueryBoundsHistory() throws {
        let container = try makeInMemoryContainer()
        let repo = TaskRepository(modelContext: container.mainContext)
        let area = AreaDescriptor(name: "Health", colorRGBA: RGBAColor.activityPalette[2])

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let oldDay = calendar.date(from: DateComponents(year: 2026, month: 6, day: 1))!
        let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20))!
        let yesterday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19))!

        let recurring = repo.createTask(
            name: "Walk",
            areaID: area.id,
            dueDate: nil,
            isRecurring: true,
            recurrence: .daily,
            today: oldDay,
            calendar: calendar
        ).record

        _ = repo.completeTask(task: recurring, area: area, scheduledDate: oldDay, completedDate: oldDay, calendar: calendar)
        _ = repo.completeTask(task: recurring, area: area, scheduledDate: yesterday, completedDate: yesterday, calendar: calendar)

        let fetchedForToday = repo.fetchRelevantCompletions(forViewedDay: today, today: today, calendar: calendar)
        #expect(fetchedForToday.count == 1)
        #expect(calendar.isDate(fetchedForToday[0].scheduledDate, inSameDayAs: yesterday))

        let fetchedForOldDay = repo.fetchRelevantCompletions(forViewedDay: oldDay, today: today, calendar: calendar)
        #expect(fetchedForOldDay.count == 1)
        #expect(calendar.isDate(fetchedForOldDay[0].scheduledDate, inSameDayAs: oldDay))
    }

    @Test("Dragging tasks onto empty space and Manual Blocks honors duration fit, past-vs-future completion, block deletion, and reports")
    func taskToManualBlockDropOwnershipAndReports() throws {
        let container = try makeInMemoryContainer()
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let dayStart = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 0, minute: 0))!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12, minute: 0))!
        let pastSlot = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9, minute: 0))!
        let inProgressStart = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 11, minute: 45))!
        let inProgressEnd = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12, minute: 30))!

        let coordinator = AppCoordinator(modelContainer: container, defaults: defaults)
        let initialActivityCount = coordinator.activities.count
        let pro = try #require(coordinator.areas.first(where: { $0.name == "Professional" }))
        let health = try #require(coordinator.areas.first(where: { $0.name == "Health" }))

        // 1. Default duration is 30m; custom duration snaps in 5m increments
        let defaultTask = coordinator.taskStore.createTask(name: "Draft RFC", areaID: pro.id, dueDate: dayStart, today: now, calendar: calendar)
        #expect(defaultTask.durationMinutes == 30)

        let longTask = coordinator.taskStore.createTask(name: "Deep Clean", areaID: health.id, dueDate: dayStart, durationMinutes: 45, today: now, calendar: calendar)
        #expect(longTask.durationMinutes == 45)

        // 2. Dropping a 45m task into a 20m gap refuses with TaskDropFitError
        let narrowOccupied = [
            TimeRange(start: dayStart, end: pastSlot),
            TimeRange(start: pastSlot.addingTimeInterval(20 * 60), end: dayStart.addingTimeInterval(24 * 3600))
        ]
        let longPayload = TaskDragPayload.active(
            taskID: longTask.id,
            scheduledDate: dayStart,
            name: longTask.name,
            areaID: health.id,
            areaName: health.name,
            durationMinutes: longTask.durationMinutes
        )
        let fitFailure = coordinator.dropTaskOntoEmptyTimeline(
            longPayload,
            atCursorTime: pastSlot.addingTimeInterval(10 * 60),
            onDay: dayStart,
            occupiedRanges: narrowOccupied,
            now: now,
            calendar: calendar
        )
        if case .failure(let error) = fitFailure {
            #expect(error.requiredMinutes == 45)
        } else {
            Issue.record("Expected 45m task drop into 20m gap to fail")
        }

        // 3. Dropping 30m task into open past slot creates Manual Block `<<Area>> - <<Task>> Activity`
        //    without adding a new Timer Activity, and immediately marks task completed!
        let rfcPayload = TaskDragPayload.active(
            taskID: defaultTask.id,
            scheduledDate: dayStart,
            name: defaultTask.name,
            areaID: pro.id,
            areaName: pro.name,
            durationMinutes: defaultTask.durationMinutes
        )
        let dropResult = coordinator.dropTaskOntoEmptyTimeline(
            rfcPayload,
            atCursorTime: pastSlot,
            onDay: dayStart,
            occupiedRanges: [],
            now: now,
            calendar: calendar
        )
        let createdBlock = try dropResult.get()
        #expect(createdBlock.title == "Professional - Draft RFC Activity")
        #expect(createdBlock.areaID == pro.id)
        #expect(createdBlock.durationSeconds == 30 * 60)
        #expect(coordinator.activities.count == initialActivityCount)

        // Task is completed inside the Manual Block (not duplicated in standalone report tasks)
        let reportAfterPastDrop = coordinator.dayReport(for: dayStart, asOf: now, calendar: calendar)
        #expect(reportAfterPastDrop.completedTasks.isEmpty)
        #expect(reportAfterPastDrop.blockCompletedTasks[createdBlock.id]?.map(\.name) == ["Draft RFC"])
        #expect(reportAfterPastDrop.totalCompletedTaskCount == 1)

        // 4. Dropping an active task onto an in-progress block (`endedAt > now`) keeps it OPEN & linked,
        //    without changing block's Area or duration!
        let inProgressBlock = coordinator.createManualBlock(
            title: "Midday Errands",
            areaID: pro.id,
            startedAt: inProgressStart,
            endedAt: inProgressEnd
        )
        coordinator.dropTask(longPayload, ontoManualBlock: inProgressBlock, now: now, calendar: calendar)
        let resolvedNow = coordinator.taskStore.resolvedTasks(forDay: dayStart, now: now, calendar: calendar)
        let stillOpen = try #require(resolvedNow.activeTasks.first(where: { $0.task.id == longTask.id }))
        #expect(stillOpen.task.linkedManualBlockID == inProgressBlock.id)
        #expect(coordinator.manualBlocks(onDay: dayStart, calendar: calendar).first(where: { $0.id == inProgressBlock.id })?.areaID == pro.id)

        // Checking off that linked task later preserves its block ownership in Reports once the block elapses
        coordinator.taskStore.completeTask(stillOpen, onViewedDay: dayStart, now: now, calendar: calendar)
        let afterBlockEnded = inProgressEnd.addingTimeInterval(60)
        let reportAfterCheckoff = coordinator.dayReport(for: dayStart, asOf: afterBlockEnded, calendar: calendar)
        #expect(reportAfterCheckoff.completedTasks.isEmpty)
        #expect(reportAfterCheckoff.blockCompletedTasks[inProgressBlock.id]?.map(\.name) == ["Deep Clean"])
        #expect(reportAfterCheckoff.totalCompletedTaskCount == 2)

        // 5. Deleting a Manual Block that owns completed tasks leaves them completed as standalone tasks!
        coordinator.deleteManualBlock(id: createdBlock.id)
        let reportAfterDelete = coordinator.dayReport(for: dayStart, asOf: afterBlockEnded, calendar: calendar)
        #expect(reportAfterDelete.completedTasks.map(\.name) == ["Draft RFC"])
        #expect(reportAfterDelete.blockCompletedTasks[createdBlock.id] == nil)
        #expect(reportAfterDelete.totalCompletedTaskCount == 2)

        // 6. Dropping a completed task onto a completed Tracked Timer session attaches it to that session!
        let academic = try #require(coordinator.areas.first(where: { $0.name == "Academic" }))
        coordinator.createActivity(name: "Deep Learning", areaID: academic.id)
        let dlActivity = try #require(coordinator.activities.first(where: { $0.name == "Deep Learning" }))
        let trackedSession = coordinator.createTrackedSession(
            activity: dlActivity,
            startedAt: calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 10, minute: 0))!,
            endedAt: calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 11, minute: 5))!
        )
        let trackedBlocks = coordinator.plannerTrackedBlocks(forDay: dayStart, now: afterBlockEnded, calendar: calendar)
        let dlBlock = try #require(trackedBlocks.first(where: { $0.sessionID == trackedSession.id }))

        let completedDraftRFC = try #require(reportAfterDelete.completedTasks.first(where: { $0.name == "Draft RFC" }))
        let retroactivePayload = TaskDragPayload.completed(
            completionID: completedDraftRFC.id,
            taskID: defaultTask.id,
            name: completedDraftRFC.name,
            areaID: pro.id,
            areaName: pro.name,
            durationMinutes: 30
        )
        coordinator.dropTask(retroactivePayload, ontoTrackedBlock: dlBlock, now: afterBlockEnded, calendar: calendar)

        let reportAfterTrackedDrop = coordinator.dayReport(for: dayStart, asOf: afterBlockEnded, calendar: calendar)
        #expect(reportAfterTrackedDrop.completedTasks.isEmpty)
        #expect(reportAfterTrackedDrop.blockCompletedTasks[trackedSession.id]?.map(\.name) == ["Draft RFC"])
        #expect(reportAfterTrackedDrop.totalCompletedTaskCount == 2)

        // Deleting the tracked session detaches the completed task so it stays complete as standalone
        coordinator.deleteSession(id: trackedSession.id)
        let reportAfterSessionDelete = coordinator.dayReport(for: dayStart, asOf: afterBlockEnded, calendar: calendar)
        #expect(reportAfterSessionDelete.completedTasks.map(\.name) == ["Draft RFC"])
        #expect(reportAfterSessionDelete.blockCompletedTasks[trackedSession.id] == nil)
    }
}
