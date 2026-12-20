import Foundation
import Testing
@testable import Grindstone

@Suite("PlannerTimelineBuilder")
struct PlannerTimelineBuilderTests {
    private let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    private func date(hour: Int, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: hour, minute: minute))!
    }

    @Test("Tracked blocks reflect activity's current color dynamically and render inline pause bands")
    func dynamicActivityColorsAndPauseBands() {
        let activityID = UUID()
        let updatedColor = RGBAColor.activityPalette[4] // Purple
        let activitiesByID = [
            activityID: ActivityDescriptor(id: activityID, name: "Deep Work", colorRGBA: updatedColor)
        ]

        let session = FocusSessionRecord(
            id: UUID(),
            activityID: activityID,
            activityNameSnapshot: "Deep Work",
            colorSnapshotRGBA: RGBAColor.activityPalette[0], // Original Blue snapshot
            startedAt: date(hour: 9, minute: 0),
            endedAt: date(hour: 9, minute: 30),
            durationSeconds: 1500,
            notes: "",
            pauseIntervals: [
                PauseInterval(startedAt: date(hour: 9, minute: 10), endedAt: date(hour: 9, minute: 15))
            ]
        )

        let deletedActivitySession = FocusSessionRecord(
            id: UUID(),
            activityID: UUID(), // Deleted activity ID
            activityNameSnapshot: "Old Project",
            colorSnapshotRGBA: RGBAColor.activityPalette[2],
            startedAt: date(hour: 10, minute: 0),
            endedAt: date(hour: 10, minute: 20),
            durationSeconds: 1200
        )

        let blocks = PlannerTimelineBuilder.buildTrackedBlocks(
            forDay: date(hour: 12),
            now: date(hour: 12),
            sessions: [session, deletedActivitySession],
            activitiesByID: activitiesByID,
            liveBlock: nil,
            calendar: calendar
        )

        #expect(blocks.count == 2)
        // First session reflects activity's updated purple color
        #expect(blocks[0].colorRGBA == updatedColor)
        #expect(blocks[0].segments.map(\.kind) == [.tracked, .pause, .tracked])
        // Deleted activity session falls back cleanly to saved color snapshot
        #expect(blocks[1].colorRGBA == RGBAColor.activityPalette[2])
    }

    @Test("Live count-up timer block grows from startedAt to now with no future projection tail")
    func liveBlockGrowsDownToNow() {
        let activityID = UUID()
        let now = date(hour: 10, minute: 18)
        let live = LiveTimerBlock(
            activityID: activityID,
            activityName: "Feature Build",
            colorRGBA: RGBAColor.activityPalette[1],
            startedAt: date(hour: 10, minute: 0),
            currentEnd: now,
            pauseIntervals: [
                PauseInterval(startedAt: date(hour: 10, minute: 5), endedAt: date(hour: 10, minute: 8))
            ],
            isPaused: false,
            notes: ""
        )

        let blocks = PlannerTimelineBuilder.buildTrackedBlocks(
            forDay: now,
            now: now,
            sessions: [],
            activitiesByID: [:],
            liveBlock: live,
            calendar: calendar
        )

        #expect(blocks.count == 1)
        let block = blocks[0]
        #expect(block.isLive)
        #expect(block.start == date(hour: 10, minute: 0))
        #expect(block.end == now)
        #expect(block.segments.map(\.kind) == [.tracked, .pause, .tracked])
    }

    @Test("Drops sub-minute pause bands when carving timeline segments")
    func dropsSubMinutePauseBands() {
        let start = date(hour: 9, minute: 0)
        let end = date(hour: 9, minute: 30)
        let shortPause = PauseInterval(
            startedAt: start.addingTimeInterval(300),
            endedAt: start.addingTimeInterval(345) // 45s < 1m
        )
        let longPause = PauseInterval(
            startedAt: start.addingTimeInterval(900),
            endedAt: start.addingTimeInterval(1020) // 2m >= 1m
        )

        let segments = PlannerTimelineBuilder.carveSegments(
            idPrefix: "test",
            start: start,
            end: end,
            pauses: [shortPause, longPause]
        )

        #expect(segments.map(\.kind) == [.tracked, .pause, .tracked])
        #expect(segments[1].start == longPause.startedAt)
        #expect(segments[1].end == longPause.endedAt)
    }
}
