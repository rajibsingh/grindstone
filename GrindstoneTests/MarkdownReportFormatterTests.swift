import Foundation
import Testing
@testable import Grindstone

@Suite("MarkdownReportFormatter")
struct MarkdownReportFormatterTests {
    @Test("Formats daily summary and chronological Tracked + Manual Markdown table with pauses for LLM analysis")
    func formatsFullReportTableWithManualBlocksAndPauses() {
        var calendar = Calendar(identifier: .gregorian)
        let utc = TimeZone(secondsFromGMT: 0)!
        calendar.timeZone = utc

        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 9, minute: 0))!
        let pauseStart = start.addingTimeInterval(10 * 60)
        let pauseEnd = start.addingTimeInterval(15 * 60)
        let sessionEnd = start.addingTimeInterval(30 * 60)
        let manualStart = sessionEnd
        let manualEnd = manualStart.addingTimeInterval(30 * 60)

        let session = FocusSessionRecord(
            id: UUID(),
            activityNameSnapshot: "Architecture",
            areaNameSnapshot: "Professional",
            startedAt: start,
            endedAt: sessionEnd,
            durationSeconds: 1500,
            notes: "Drafted spec",
            pauseIntervals: [PauseInterval(startedAt: pauseStart, endedAt: pauseEnd)]
        )
        let proArea = AreaDescriptor(name: "Professional", colorRGBA: RGBAColor.activityPalette[1])
        let manual = ManualTimeBlockRecord(
            id: UUID(),
            title: "Design Review",
            areaID: proArea.id,
            notes: "Approved API shape",
            startedAt: manualStart,
            endedAt: manualEnd
        )
        let sessionTask = CompletedTaskReportEntry(
            name: "deeplearning.ai",
            areaName: "Academic"
        )
        let blockTask = CompletedTaskReportEntry(
            name: "Review API schemas",
            areaName: "Professional"
        )
        let standaloneTask = CompletedTaskReportEntry(
            name: "Finalize RFC",
            details: "Shared with team",
            areaName: "Professional"
        )

        let summary = ReportAggregator.summarizeDay(
            date: start,
            sessions: [session],
            manualBlocks: [manual],
            completedTasks: [standaloneTask],
            blockCompletedTasks: [
                session.id: [sessionTask],
                manual.id: [blockTask]
            ],
            areasByID: [proArea.id: proArea],
            asOf: manualEnd
        )
        let markdown = MarkdownReportFormatter.format(
            summary: summary,
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: utc
        )

        #expect(markdown.contains("# Daily Report — December 16, 2026"))
        #expect(markdown.contains("**Tracked Work:** 25m (1 session) · **Other Work:** 30m (1 block) · **Paused:** 5m · **Completed Tasks:** 3 tasks"))
        #expect(markdown.contains("| Time | Area | Activity | Type | Duration | Tasks | Notes |"))
        #expect(markdown.contains("| Professional | Architecture | Tracked | 25m | deeplearning.ai | Drafted spec [Paused 5m ("))
        #expect(markdown.contains("| Professional | Design Review | Manual | 30m | Review API schemas | Approved API shape |"))
        #expect(markdown.contains("## Completed Tasks"))
        #expect(markdown.contains("| Finalize RFC | Professional | Shared with team |"))
        #expect(!markdown.contains("| Review API schemas | Professional |"))
        #expect(!markdown.contains("| deeplearning.ai | Academic |"))
    }

    @Test("Escapes pipes and converts newlines in activity names and notes so Markdown tables stay valid")
    func escapesPipesAndNewlines() {
        var calendar = Calendar(identifier: .gregorian)
        let utc = TimeZone(secondsFromGMT: 0)!
        calendar.timeZone = utc

        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 14, minute: 0))!
        let session = FocusSessionRecord(
            id: UUID(),
            activityNameSnapshot: "A | B",
            areaNameSnapshot: "General",
            startedAt: start,
            endedAt: start.addingTimeInterval(600),
            durationSeconds: 600,
            notes: "Line 1\nLine 2 | pipe"
        )

        let summary = ReportAggregator.summarizeDay(date: start, sessions: [session])
        let markdown = MarkdownReportFormatter.format(
            summary: summary,
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: utc
        )

        #expect(markdown.contains("**Tracked Work:** 10m (1 session)"))
        #expect(!markdown.contains("Other Work"))
        #expect(!markdown.contains("Paused"))
        #expect(markdown.contains("| General | A \\| B | Tracked | 10m |  | Line 1<br>Line 2 \\| pipe |"))
    }

    @Test("Formats future day reports with Scheduled Work summary and Scheduled entry type")
    func formatsFutureScheduledReport() {
        var calendar = Calendar(identifier: .gregorian)
        let utc = TimeZone(secondsFromGMT: 0)!
        calendar.timeZone = utc

        let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 10))!
        let tomorrow = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 14))!
        let planned = ManualTimeBlockRecord(
            id: UUID(),
            title: "Roadmap Review",
            startedAt: tomorrow,
            endedAt: tomorrow.addingTimeInterval(2700)
        )

        let summary = ReportAggregator.summarizeDay(
            date: tomorrow,
            sessions: [],
            manualBlocks: [planned],
            asOf: today,
            calendar: calendar
        )
        let markdown = MarkdownReportFormatter.format(
            summary: summary,
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: utc
        )

        #expect(markdown.contains("**Scheduled Work:** 45m (1 block)"))
        #expect(!markdown.contains("Tracked Work"))
        #expect(markdown.contains("|  | Roadmap Review | Scheduled | 45m |  |  |"))
    }
}
