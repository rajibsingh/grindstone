import Foundation
import SwiftData
import Testing
@testable import Grindstone

@MainActor
@Suite("PersistenceRepositories")
struct PersistenceRepositoryTests {
    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema([PomodoroTask.self, FocusSession.self, ManualTimeBlock.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    @Test("Seeds default Focus task once, picks distinct default task colors, and supports CRUD")
    func taskRepositorySeedingColorsAndCRUD() throws {
        let container = try makeInMemoryContainer()
        let repo = TaskRepository(modelContext: container.mainContext)

        let seeded = repo.seedDefaultTaskIfNeeded()
        #expect(seeded.count == 1)
        #expect(seeded[0].name == "Focus")
        #expect(seeded[0].colorRGBA == .defaultFocusBlue)

        let seededAgain = repo.seedDefaultTaskIfNeeded()
        #expect(seededAgain.count == 1)

        // Next default color should differ from the first task's color
        let nextColor = repo.nextDefaultColor()
        #expect(nextColor != seeded[0].colorRGBA)

        let created = repo.create(name: "Reading", colorRGBA: nextColor)
        #expect(repo.fetchAll().count == 2)

        let updatedColor = RGBAColor.taskPalette[4]
        _ = repo.update(id: created.id, name: "Deep Reading", colorRGBA: updatedColor)
        let fetched = repo.task(byID: created.id)
        #expect(fetched?.name == "Deep Reading")
        #expect(fetched?.colorRGBA == updatedColor)

        repo.delete(id: created.id)
        #expect(repo.fetchAll().count == 1)
    }

    @Test("SessionRepository persists taskID, color snapshot, notes, reassignment, and edge resize")
    func sessionRepositoryCRUDAndResize() throws {
        let container = try makeInMemoryContainer()
        let taskRepo = TaskRepository(modelContext: container.mainContext)
        let sessionRepo = SessionRepository(modelContext: container.mainContext)

        let taskA = taskRepo.create(name: "Task A", colorRGBA: RGBAColor.taskPalette[0])
        let taskB = taskRepo.create(name: "Task B", colorRGBA: RGBAColor.taskPalette[2])

        let start = Date()
        let pause = PauseInterval(startedAt: start.addingTimeInterval(300), endedAt: start.addingTimeInterval(600))
        let recorded = sessionRepo.record(
            taskID: taskA.id,
            taskNameSnapshot: taskA.name,
            colorSnapshotRGBA: taskA.colorRGBA,
            startedAt: start,
            endedAt: start.addingTimeInterval(1800),
            durationSeconds: 1500,
            notes: "Initial note",
            pauseIntervals: [pause]
        )

        // Reassign task and update notes (as in Planner popover)
        sessionRepo.updateSession(
            id: recorded.id,
            taskID: taskB.id,
            taskNameSnapshot: taskB.name,
            colorSnapshotRGBA: taskB.colorRGBA,
            notes: "  Updated note  "
        )

        // Resize end time earlier by 5 minutes (1800s -> 1500s wall clock, minus 300s pause = 1200s active)
        sessionRepo.updateSessionTimeRange(
            id: recorded.id,
            startedAt: start,
            endedAt: start.addingTimeInterval(1500)
        )

        let sessionsToday = sessionRepo.fetchSessions(onDay: start)
        #expect(sessionsToday.count == 1)
        #expect(sessionsToday[0].taskID == taskB.id)
        #expect(sessionsToday[0].taskNameSnapshot == "Task B")
        #expect(sessionsToday[0].notes == "Updated note")
        #expect(sessionsToday[0].durationSeconds == 1200)

        sessionRepo.delete(id: recorded.id)
        #expect(sessionRepo.fetchSessions(onDay: start).isEmpty)
    }

    @Test("ManualBlockRepository defaults blank titles to Untitled and applies push/midnight-split batches")
    func manualBlockRepositoryCRUDAndBatchPush() throws {
        let container = try makeInMemoryContainer()
        let repo = ManualBlockRepository(modelContext: container.mainContext)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let day1 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 23, minute: 30))!
        let midnight = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 0, minute: 0))!
        let nextDayEnd = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 0, minute: 15))!

        let created = repo.create(title: "   ", startedAt: day1, endedAt: day1.addingTimeInterval(25 * 60))
        #expect(created.title == "Untitled")

        _ = repo.update(id: created.id, title: "Late Ops")
        #expect(repo.block(byID: created.id)?.title == "Late Ops")

        let todayTrimmed = ManualTimeBlockRecord(
            id: created.id,
            title: "Late Ops",
            startedAt: day1.addingTimeInterval(20 * 60),
            endedAt: midnight
        )
        let tomorrowOverflow = ManualTimeBlockRecord(
            id: UUID(),
            title: "Late Ops",
            startedAt: midnight,
            endedAt: nextDayEnd
        )
        repo.applyMutationBatch(updated: [todayTrimmed], created: [tomorrowOverflow])

        let day1Blocks = repo.fetchBlocks(onDay: day1, calendar: calendar)
        let day2Blocks = repo.fetchBlocks(onDay: midnight, calendar: calendar)
        #expect(day1Blocks.count == 1)
        #expect(day1Blocks[0].endedAt == midnight)
        #expect(day2Blocks.count == 1)
        #expect(day2Blocks[0].startedAt == midnight)
        #expect(day2Blocks[0].endedAt == nextDayEnd)

        repo.delete(id: created.id)
        #expect(repo.fetchBlocks(onDay: day1, calendar: calendar).isEmpty)
    }
}
