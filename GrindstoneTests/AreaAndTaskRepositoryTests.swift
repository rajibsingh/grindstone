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

        // Grouped activities sorted alphabetically by Area name
        let groupNames = coordinator.groupedActivitiesByArea.map(\.area.name)
        #expect(groupNames == ["Core", "Health", "Professional"])

        // Updating Health color updates its Activity color dynamically
        let updatedHealthColor = RGBAColor.activityPalette[5]
        coordinator.updateArea(id: health.id, name: "Health", colorRGBA: updatedHealthColor)
        let running = try #require(coordinator.activities.first(where: { $0.name == "Running" }))
        #expect(running.colorRGBA == updatedHealthColor)

        // Deleting Health reassigns Running activity and Stretch task to the default Area ("Core")
        #expect(coordinator.deleteArea(id: health.id))
        let runningAfter = try #require(coordinator.activities.first(where: { $0.name == "Running" }))
        #expect(runningAfter.areaID == defaultID)
        #expect(runningAfter.areaName == "Core")
        #expect(runningAfter.colorRGBA == RGBAColor.activityPalette[7])

        let resolvedToday = coordinator.taskStore.resolvedTasks(forDay: Date())
        let reassignedTask = try #require(resolvedToday.activeTasks.first(where: { $0.task.id == task.id }))
        #expect(reassignedTask.area.id == defaultID)
        #expect(reassignedTask.area.name == "Core")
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
}
