import Foundation
import Testing
@testable import Grindstone

@Suite("ReportAggregator")
struct ReportAggregatorTests {
    @Test("Summarizes tracked sessions and elapsed manual blocks chronologically, hides future manual blocks, and sums pauses")
    func summarizesTrackedManualAndPauses() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let asOf = base.addingTimeInterval(5400) // 1h 30m after base

        let session1 = FocusSessionRecord(
            id: UUID(),
            activityNameSnapshot: "Coding",
            startedAt: base,
            endedAt: base.addingTimeInterval(1800),
            durationSeconds: 1500,
            notes: "Built tracker",
            pauseIntervals: [
                PauseInterval(startedAt: base.addingTimeInterval(600), endedAt: base.addingTimeInterval(900))
            ]
        )
        let elapsedManual = ManualTimeBlockRecord(
            id: UUID(),
            title: "Team Standup",
            startedAt: base.addingTimeInterval(1800),
            endedAt: base.addingTimeInterval(3600)
        )
        let session2 = FocusSessionRecord(
            id: UUID(),
            activityNameSnapshot: "Review",
            startedAt: base.addingTimeInterval(3600),
            endedAt: base.addingTimeInterval(4500),
            durationSeconds: 900
        )
        let futureManual = ManualTimeBlockRecord(
            id: UUID(),
            title: "Afternoon Planning",
            startedAt: base.addingTimeInterval(7200),
            endedAt: base.addingTimeInterval(9000)
        )

        let summary = ReportAggregator.summarizeDay(
            date: base,
            sessions: [session2, session1],
            manualBlocks: [futureManual, elapsedManual],
            asOf: asOf
        )

        #expect(summary.trackedSessionCount == 2)
        #expect(summary.totalTrackedSeconds == 2400)
        #expect(summary.formattedTotalTracked == "40m")
        #expect(summary.manualBlockCount == 1)
        #expect(summary.totalManualSeconds == 1800)
        #expect(summary.formattedTotalManual == "30m")
        #expect(summary.totalPausedSeconds == 300)
        #expect(summary.entries.count == 3)
        if case .manualBlock(let block) = summary.entries[1] {
            #expect(block.title == "Team Standup")
        } else {
            Issue.record("Expected middle chronological entry to be the elapsed manual block")
        }
    }

    @Test("Extracts active day numbers scoped to the requested month across sessions and elapsed manual blocks")
    func extractsActiveDaysInTargetMonth() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let dec3 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 10))!
        let dec13 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 15))!
        let dec15 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 11))!
        let nov30 = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 18))!

        let sessions = [dec3, nov30].map { date in
            FocusSessionRecord(
                id: UUID(),
                activityNameSnapshot: "Focus",
                startedAt: date,
                endedAt: date.addingTimeInterval(1500),
                durationSeconds: 1500
            )
        }
        let manualBlocks = [
            ManualTimeBlockRecord(id: UUID(), title: "Workshop", startedAt: dec13, endedAt: dec13.addingTimeInterval(1800)),
            ManualTimeBlockRecord(id: UUID(), title: "Future", startedAt: dec15, endedAt: dec15.addingTimeInterval(1800))
        ]

        let activeDays = ReportAggregator.activeDayNumbers(
            for: sessions,
            manualBlocks: manualBlocks,
            asOf: dec13.addingTimeInterval(3600),
            inMonthContaining: dec13,
            calendar: calendar
        )

        #expect(activeDays == [3, 13])
    }

    @Test("Future day reports display scheduled blocks only")
    func futureDayShowsScheduledBlocksOnly() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 10))!
        let tomorrowStart = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9))!
        let scheduledBlock = ManualTimeBlockRecord(
            id: UUID(),
            title: "Sprint Planning",
            startedAt: tomorrowStart,
            endedAt: tomorrowStart.addingTimeInterval(3600)
        )
        let straySession = FocusSessionRecord(
            id: UUID(),
            activityNameSnapshot: "Coding",
            startedAt: tomorrowStart.addingTimeInterval(3600),
            endedAt: tomorrowStart.addingTimeInterval(5400),
            durationSeconds: 1800
        )

        let summary = ReportAggregator.summarizeDay(
            date: tomorrowStart,
            sessions: [straySession],
            manualBlocks: [scheduledBlock],
            asOf: today,
            calendar: calendar
        )

        #expect(summary.isFutureSchedule)
        #expect(summary.sessions.isEmpty)
        #expect(summary.manualBlocks == [scheduledBlock])
        #expect(summary.manualBlockCount == 1)
        #expect(summary.totalManualSeconds == 3600)
        #expect(summary.entries.count == 1)
    }

    @Test("Formats durations clearly across seconds, minutes, and hours")
    func formatsDurations() {
        #expect(DurationFormatter.humanReadable(seconds: 45) == "45s")
        #expect(DurationFormatter.humanReadable(seconds: 1500) == "25m")
        #expect(DurationFormatter.humanReadable(seconds: 135) == "2m 15s")
        #expect(DurationFormatter.humanReadable(seconds: 3600) == "1h")
        #expect(DurationFormatter.humanReadable(seconds: 5400) == "1h 30m")
    }
}
