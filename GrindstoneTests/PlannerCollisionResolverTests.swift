import Foundation
import Testing
@testable import Grindstone

@Suite("PlannerCollisionResolver")
struct PlannerCollisionResolverTests {
    private let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    private func date(hour: Int, minute: Int = 0, second: Int = 0, day: Int = 16) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))!
    }

    private var dayStart: Date { date(hour: 0, minute: 0, day: 16) }
    private var dayEnd: Date { date(hour: 0, minute: 0, day: 17) }

    @Test("Snaps drag-to-create to 5-minute increments, clamps to neighbors, and rejects occupied starts")
    func creationSnappingAndClamping() {
        let occupied = [
            TimeRange(start: date(hour: 9, minute: 0), end: date(hour: 9, minute: 30)),
            TimeRange(start: date(hour: 10, minute: 0), end: date(hour: 10, minute: 30))
        ]

        let rejected = PlannerCollisionResolver.clampedCreationRange(
            anchor: date(hour: 9, minute: 15),
            current: date(hour: 9, minute: 45),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(rejected == nil)

        let clamped = PlannerCollisionResolver.clampedCreationRange(
            anchor: date(hour: 9, minute: 33),
            current: date(hour: 10, minute: 15),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(clamped == TimeRange(start: date(hour: 9, minute: 35), end: date(hour: 10, minute: 0)))

        let minimum = PlannerCollisionResolver.clampedCreationRange(
            anchor: date(hour: 11, minute: 1),
            current: date(hour: 11, minute: 2),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(minimum == TimeRange(start: date(hour: 11, minute: 0), end: date(hour: 11, minute: 5)))
    }

    @Test("Resizing clamps strictly against neighboring blocks for both manual and tracked blocks")
    func resizeClamping() {
        let original = TimeRange(start: date(hour: 10, minute: 0), end: date(hour: 10, minute: 30))
        let occupied = [
            TimeRange(start: date(hour: 9, minute: 30), end: date(hour: 9, minute: 45)),
            TimeRange(start: date(hour: 10, minute: 45), end: date(hour: 11, minute: 15))
        ]

        let resizedTop = PlannerCollisionResolver.clampedResizeRange(
            original: original,
            edge: .top,
            target: date(hour: 9, minute: 0),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(resizedTop == TimeRange(start: date(hour: 9, minute: 45), end: date(hour: 10, minute: 30)))

        let resizedBottom = PlannerCollisionResolver.clampedResizeRange(
            original: original,
            edge: .bottom,
            target: date(hour: 12, minute: 0),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(resizedBottom == TimeRange(start: date(hour: 10, minute: 0), end: date(hour: 10, minute: 45)))

        let trackedMin = PlannerCollisionResolver.clampedResizeRange(
            original: original,
            edge: .bottom,
            target: date(hour: 9, minute: 50),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd,
            minimumDuration: PlannerCollisionResolver.minimumTrackedResizeDuration
        )
        #expect(trackedMin == TimeRange(start: date(hour: 10, minute: 0), end: date(hour: 10, minute: 1)))
    }

    @Test("Floating copy requires a suitably sized open gap to snap")
    func floatingCopySnapPlacement() {
        let occupied = [
            TimeRange(start: date(hour: 9, minute: 0), end: date(hour: 9, minute: 30)),
            TimeRange(start: date(hour: 9, minute: 50), end: date(hour: 10, minute: 20))
        ]
        let copyDuration: TimeInterval = 30 * 60

        #expect(
            PlannerCollisionResolver.floatingSnapRange(
                duration: copyDuration,
                cursorTime: date(hour: 9, minute: 10),
                occupied: occupied,
                dayStart: dayStart,
                dayEnd: dayEnd
            ) == nil
        )

        #expect(
            PlannerCollisionResolver.floatingSnapRange(
                duration: copyDuration,
                cursorTime: date(hour: 9, minute: 40),
                occupied: occupied,
                dayStart: dayStart,
                dayEnd: dayEnd
            ) == nil
        )

        let snapped = PlannerCollisionResolver.floatingSnapRange(
            duration: copyDuration,
            cursorTime: date(hour: 10, minute: 30),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(snapped == TimeRange(start: date(hour: 10, minute: 20), end: date(hour: 10, minute: 50)))
    }

    @Test("Upcoming collision prompt triggers exactly 1 minute before scheduled block start and skips approved blocks")
    func upcomingCollisionDetectionOneMinuteBefore() {
        let earlierBlock = ManualTimeBlockRecord(
            id: UUID(),
            title: "Earlier Standup",
            startedAt: date(hour: 9, minute: 0),
            endedAt: date(hour: 9, minute: 30)
        )
        let upcomingBlock = ManualTimeBlockRecord(
            id: UUID(),
            title: "1:1 Meeting",
            startedAt: date(hour: 10, minute: 0),
            endedAt: date(hour: 10, minute: 30)
        )
        let liveStart = date(hour: 9, minute: 35)

        // 2 minutes before -> not triggered yet
        let tooEarly = PlannerCollisionResolver.upcomingCollisionBlock(
            liveStart: liveStart,
            now: date(hour: 9, minute: 58),
            manualBlocks: [earlierBlock, upcomingBlock],
            approvedPushBlockIDs: []
        )
        #expect(tooEarly == nil)

        // Exactly 1 minute before (9:59:00) -> triggers for 1:1 Meeting
        let triggered = PlannerCollisionResolver.upcomingCollisionBlock(
            liveStart: liveStart,
            now: date(hour: 9, minute: 59),
            manualBlocks: [earlierBlock, upcomingBlock],
            approvedPushBlockIDs: []
        )
        #expect(triggered?.id == upcomingBlock.id)

        // Once approved to push -> no longer re-prompts
        let suppressed = PlannerCollisionResolver.upcomingCollisionBlock(
            liveStart: liveStart,
            now: date(hour: 10, minute: 2),
            manualBlocks: [earlierBlock, upcomingBlock],
            approvedPushBlockIDs: [upcomingBlock.id]
        )
        #expect(suppressed == nil)
    }

    @Test("Approved push incrementally pushes colliding manual blocks forward and cascades")
    func timerPushAndCascade() {
        let earlier = ManualTimeBlockRecord(
            id: UUID(),
            title: "Earlier Standup",
            startedAt: date(hour: 9, minute: 0),
            endedAt: date(hour: 9, minute: 30)
        )
        let colliding = ManualTimeBlockRecord(
            id: UUID(),
            title: "Design Sync",
            startedAt: date(hour: 10, minute: 0),
            endedAt: date(hour: 10, minute: 30)
        )
        let cascaded = ManualTimeBlockRecord(
            id: UUID(),
            title: "PR Reviews",
            startedAt: date(hour: 10, minute: 35),
            endedAt: date(hour: 11, minute: 5)
        )
        let untouchedLater = ManualTimeBlockRecord(
            id: UUID(),
            title: "Lunch",
            startedAt: date(hour: 12, minute: 0),
            endedAt: date(hour: 13, minute: 0)
        )

        let active = TimeRange(start: date(hour: 9, minute: 45), end: date(hour: 10, minute: 15))
        let result = PlannerCollisionResolver.resolveTimerPush(
            activeRange: active,
            manualBlocks: [untouchedLater, cascaded, colliding, earlier],
            dayEnd: dayEnd
        )

        #expect(result.hasChanges)
        #expect(result.createdNextDayBlocks.isEmpty)
        #expect(result.updatedBlocks.count == 2)

        #expect(result.updatedBlocks[0].id == colliding.id)
        #expect(result.updatedBlocks[0].startedAt == date(hour: 10, minute: 15))
        #expect(result.updatedBlocks[0].endedAt == date(hour: 10, minute: 45))

        #expect(result.updatedBlocks[1].id == cascaded.id)
        #expect(result.updatedBlocks[1].startedAt == date(hour: 10, minute: 45))
        #expect(result.updatedBlocks[1].endedAt == date(hour: 11, minute: 15))
    }

    @Test("Pushing a manual block past midnight splits it into today and next-day blocks")
    func timerPushMidnightSplit() {
        let lateBlock = ManualTimeBlockRecord(
            id: UUID(),
            title: "Late Deploy",
            startedAt: date(hour: 23, minute: 30),
            endedAt: date(hour: 23, minute: 55)
        )

        let active = TimeRange(start: date(hour: 23, minute: 20), end: date(hour: 23, minute: 50))
        let result = PlannerCollisionResolver.resolveTimerPush(
            activeRange: active,
            manualBlocks: [lateBlock],
            dayEnd: dayEnd
        )

        #expect(result.updatedBlocks.count == 1)
        #expect(result.updatedBlocks[0].id == lateBlock.id)
        #expect(result.updatedBlocks[0].startedAt == date(hour: 23, minute: 50, day: 16))
        #expect(result.updatedBlocks[0].endedAt == dayEnd)

        #expect(result.createdNextDayBlocks.count == 1)
        #expect(result.createdNextDayBlocks[0].title == "Late Deploy")
        #expect(result.createdNextDayBlocks[0].startedAt == dayEnd)
        #expect(result.createdNextDayBlocks[0].endedAt == date(hour: 0, minute: 15, day: 17))
    }

    @Test("Validates explicit Start/End time edits against day bounds, minimum duration, and overlaps")
    func validatesExplicitEditedRange() {
        let occupied = [
            TimeRange(start: date(hour: 10, minute: 0), end: date(hour: 10, minute: 30))
        ]

        let tooShort = PlannerCollisionResolver.validateEditedRange(
            start: date(hour: 9, minute: 0),
            end: date(hour: 9, minute: 0, second: 30),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(tooShort == .failure(.endBeforeMinimumDuration(minimumSeconds: 60)))

        let overlapping = PlannerCollisionResolver.validateEditedRange(
            start: date(hour: 9, minute: 45),
            end: date(hour: 10, minute: 15),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(overlapping == .failure(.overlapsExistingBlock))

        let valid = PlannerCollisionResolver.validateEditedRange(
            start: date(hour: 9, minute: 12),
            end: date(hour: 9, minute: 57),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(valid == .success(TimeRange(start: date(hour: 9, minute: 12), end: date(hour: 9, minute: 57))))
    }

    @Test("Allows moving short timed entries >= 1 minute and finds open slots for new timed sessions")
    func movesShortTimedSessionsAndSuggestsOpenSlots() {
        let occupied = [
            TimeRange(start: date(hour: 9, minute: 0), end: date(hour: 9, minute: 30)),
            TimeRange(start: date(hour: 9, minute: 45), end: date(hour: 10, minute: 0))
        ]

        // 2-minute timed session moves cleanly into open slot
        let moved = PlannerCollisionResolver.clampedMoveRange(
            duration: 120,
            proposedStart: date(hour: 9, minute: 35),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd,
            minimumDuration: PlannerCollisionResolver.minimumTrackedResizeDuration
        )
        #expect(moved == TimeRange(start: date(hour: 9, minute: 35), end: date(hour: 9, minute: 37)))

        // Suggested open range inside 15-minute gap clamps preferred 30m duration to fit gap
        let suggested = PlannerCollisionResolver.suggestedOpenRange(
            preferredStart: date(hour: 9, minute: 30),
            preferredDuration: 30 * 60,
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(suggested == TimeRange(start: date(hour: 9, minute: 30), end: date(hour: 9, minute: 45)))
    }
}
