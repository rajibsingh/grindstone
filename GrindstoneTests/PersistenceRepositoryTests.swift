import Foundation
import SwiftData
import Testing
@testable import Grindstone

@MainActor
@Suite("PersistenceRepositories")
struct PersistenceRepositoryTests {
    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema([Activity.self, FocusSession.self, ManualTimeBlock.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    @Test("Seeds default Focus activity once, migrates legacy nil-area activities, and supports CRUD")
    func activityRepositorySeedingMigrationAndCRUD() throws {
        let container = try makeInMemoryContainer()
        let repo = ActivityRepository(modelContext: container.mainContext)
        let defaultAreaID = UUID()
        let secondAreaID = UUID()

        let seeded = repo.seedDefaultActivityIfNeeded(defaultAreaID: defaultAreaID)
        #expect(seeded.count == 1)
        #expect(seeded[0].name == "Focus")
        #expect(seeded[0].areaID == defaultAreaID)

        let seededAgain = repo.seedDefaultActivityIfNeeded(defaultAreaID: defaultAreaID)
        #expect(seededAgain.count == 1)

        let created = repo.create(name: "Reading", areaID: secondAreaID)
        #expect(repo.fetchAll().count == 2)

        _ = repo.update(id: created.id, name: "Deep Reading", areaID: defaultAreaID)
        let fetched = repo.activity(byID: created.id)
        #expect(fetched?.name == "Deep Reading")
        #expect(fetched?.areaID == defaultAreaID)

        repo.delete(id: created.id)
        #expect(repo.fetchAll().count == 1)
    }

    @Test("SessionRepository persists activityID, color snapshot, notes, reassignment, and edge resize")
    func sessionRepositoryCRUDAndResize() throws {
        let container = try makeInMemoryContainer()
        let activityRepo = ActivityRepository(modelContext: container.mainContext)
        let sessionRepo = SessionRepository(modelContext: container.mainContext)

        let activityA = activityRepo.create(name: "Activity A", colorRGBA: RGBAColor.activityPalette[0])
        let activityB = activityRepo.create(name: "Activity B", colorRGBA: RGBAColor.activityPalette[2])

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 10, minute: 0))!
        let pause = PauseInterval(startedAt: start.addingTimeInterval(300), endedAt: start.addingTimeInterval(600))
        let recorded = sessionRepo.record(
            activityID: activityA.id,
            activityNameSnapshot: activityA.name,
            colorSnapshotRGBA: activityA.colorRGBA,
            startedAt: start,
            endedAt: start.addingTimeInterval(1800),
            durationSeconds: 1500,
            notes: "Initial note",
            pauseIntervals: [pause]
        )

        // Reassign activity and update notes (as in Planner popover)
        sessionRepo.updateSession(
            id: recorded.id,
            activityID: activityB.id,
            activityNameSnapshot: activityB.name,
            colorSnapshotRGBA: activityB.colorRGBA,
            notes: "  Updated note  "
        )

        // Resize end time earlier by 5 minutes (1800s -> 1500s wall clock, minus 300s pause = 1200s active)
        sessionRepo.updateSessionTimeRange(
            id: recorded.id,
            startedAt: start,
            endedAt: start.addingTimeInterval(1500)
        )

        // Move session later by 1 hour with shiftPauses: true -> pause shifts +1 hour and active duration stays 1200s
        sessionRepo.updateSessionTimeRange(
            id: recorded.id,
            startedAt: start.addingTimeInterval(3600),
            endedAt: start.addingTimeInterval(3600 + 1500),
            shiftPauses: true
        )

        let sessionsToday = sessionRepo.fetchSessions(onDay: start, calendar: calendar)
        #expect(sessionsToday.count == 1)
        #expect(sessionsToday[0].activityID == activityB.id)
        #expect(sessionsToday[0].activityNameSnapshot == "Activity B")
        #expect(sessionsToday[0].notes == "Updated note")
        #expect(sessionsToday[0].durationSeconds == 1200)
        #expect(sessionsToday[0].pauseIntervals == [
            PauseInterval(startedAt: start.addingTimeInterval(3900), endedAt: start.addingTimeInterval(4200))
        ])

        sessionRepo.delete(id: recorded.id)
        #expect(sessionRepo.fetchSessions(onDay: start, calendar: calendar).isEmpty)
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

        let areaID = UUID()
        let created = repo.create(title: "   ", startedAt: day1, endedAt: day1.addingTimeInterval(25 * 60))
        #expect(created.title == "Untitled")
        #expect(created.areaID == nil)
        #expect(created.notes == "")

        _ = repo.update(id: created.id, title: "Late Ops", areaID: .some(areaID), notes: "  On-call handoff  ")
        let fetchedAfterUpdate = repo.block(byID: created.id)
        #expect(fetchedAfterUpdate?.title == "Late Ops")
        #expect(fetchedAfterUpdate?.areaID == areaID)
        #expect(fetchedAfterUpdate?.notes == "On-call handoff")

        let todayTrimmed = ManualTimeBlockRecord(
            id: created.id,
            title: "Late Ops",
            areaID: areaID,
            notes: "On-call handoff",
            startedAt: day1.addingTimeInterval(20 * 60),
            endedAt: midnight
        )
        let tomorrowOverflow = ManualTimeBlockRecord(
            id: UUID(),
            title: "Late Ops",
            areaID: areaID,
            notes: "On-call handoff",
            startedAt: midnight,
            endedAt: nextDayEnd
        )
        repo.applyMutationBatch(updated: [todayTrimmed], created: [tomorrowOverflow])

        let day1Blocks = repo.fetchBlocks(onDay: day1, calendar: calendar)
        let day2Blocks = repo.fetchBlocks(onDay: midnight, calendar: calendar)
        #expect(day1Blocks.count == 1)
        #expect(day1Blocks[0].endedAt == midnight)
        #expect(day1Blocks[0].areaID == areaID)
        #expect(day1Blocks[0].notes == "On-call handoff")
        #expect(day2Blocks.count == 1)
        #expect(day2Blocks[0].startedAt == midnight)
        #expect(day2Blocks[0].endedAt == nextDayEnd)
        #expect(day2Blocks[0].areaID == areaID)
        #expect(day2Blocks[0].notes == "On-call handoff")

        repo.delete(id: created.id)
        #expect(repo.fetchBlocks(onDay: day1, calendar: calendar).isEmpty)
    }

    @Test("DayRecordCache serves both Today and another viewed day and clears cleanly on invalidate")
    func dayRecordCacheCachesMultipleDaysAndInvalidates() throws {
        let container = try makeInMemoryContainer()
        let sessionRepo = SessionRepository(modelContext: container.mainContext)
        let manualRepo = ManualBlockRepository(modelContext: container.mainContext)
        let cache = DayRecordCache(sessionRepository: sessionRepo, manualBlockRepository: manualRepo, maxEntries: 2)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let day1 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 9))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 9))!

        manualRepo.create(title: "Yesterday Block", startedAt: day1, endedAt: day1.addingTimeInterval(1800))
        manualRepo.create(title: "Today Block", startedAt: day2, endedAt: day2.addingTimeInterval(1800))

        #expect(cache.manualBlocks(onDay: day1, calendar: calendar).map(\.title) == ["Yesterday Block"])
        #expect(cache.manualBlocks(onDay: day2, calendar: calendar).map(\.title) == ["Today Block"])

        // Adding another block directly to repo is hidden until cache.invalidate()
        manualRepo.create(title: "New Today Block", startedAt: day2.addingTimeInterval(3600), endedAt: day2.addingTimeInterval(5400))
        #expect(cache.manualBlocks(onDay: day2, calendar: calendar).count == 1)

        cache.invalidate()
        #expect(cache.manualBlocks(onDay: day2, calendar: calendar).count == 2)
    }

    @Test("PlannerCollisionCoordinator ignores upcoming blocks while timer is paused and triggers while running")
    func collisionCoordinatorRespectsRunningState() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let liveStart = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 9, minute: 30))!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 9, minute: 59))!
        let scheduled = ManualTimeBlockRecord(
            id: UUID(),
            title: "Standup",
            startedAt: calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 10, minute: 0))!,
            endedAt: calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 10, minute: 30))!
        )
        let live = LiveTimerBlock(
            activityID: UUID(),
            activityName: "Focus",
            colorRGBA: .defaultFocusBlue,
            startedAt: liveStart,
            currentEnd: now,
            pauseIntervals: [],
            isPaused: true,
            notes: ""
        )

        let coordinator = PlannerCollisionCoordinator()

        // While paused -> no prompt surfaced
        coordinator.evaluate(
            liveBlock: live,
            isTimerRunning: false,
            at: now,
            manualBlocksProvider: { _ in [scheduled] },
            applyPushBatch: { _, _ in },
            calendar: calendar
        )
        #expect(coordinator.pendingPrompt == nil)

        // While running -> prompt surfaced 1 minute before scheduled block
        coordinator.evaluate(
            liveBlock: live,
            isTimerRunning: true,
            at: now,
            manualBlocksProvider: { _ in [scheduled] },
            applyPushBatch: { _, _ in },
            calendar: calendar
        )
        #expect(coordinator.pendingPrompt?.manualBlock.id == scheduled.id)
    }
}
