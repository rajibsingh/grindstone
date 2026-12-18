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
            taskNameSnapshot: "Architecture",
            startedAt: start,
            endedAt: sessionEnd,
            durationSeconds: 1500,
            notes: "Drafted spec",
            pauseIntervals: [PauseInterval(startedAt: pauseStart, endedAt: pauseEnd)]
        )
        let manual = ManualTimeBlockRecord(
            id: UUID(),
            title: "Design Review",
            startedAt: manualStart,
            endedAt: manualEnd
        )

        let summary = ReportAggregator.summarizeDay(
            date: start,
            sessions: [session],
            manualBlocks: [manual],
            asOf: manualEnd
        )
        let markdown = MarkdownReportFormatter.format(
            summary: summary,
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: utc
        )

        #expect(markdown.contains("# Daily Report — December 16, 2026"))
        #expect(markdown.contains("**Tracked Work:** 25m (1 session) · **Other Work:** 30m (1 block) · **Paused:** 5m"))
        #expect(markdown.contains("| Time | Task | Type | Duration | Notes |"))
        #expect(markdown.contains("| Architecture | Tracked | 25m | Drafted spec [Paused 5m ("))
        #expect(markdown.contains("| Design Review | Manual | 30m |  |"))
    }

    @Test("Escapes pipes and converts newlines in task names and notes so Markdown tables stay valid")
    func escapesPipesAndNewlines() {
        var calendar = Calendar(identifier: .gregorian)
        let utc = TimeZone(secondsFromGMT: 0)!
        calendar.timeZone = utc

        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 14, minute: 0))!
        let session = FocusSessionRecord(
            id: UUID(),
            taskNameSnapshot: "A | B",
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
        #expect(markdown.contains("| A \\| B | Tracked | 10m | Line 1<br>Line 2 \\| pipe |"))
    }
}
