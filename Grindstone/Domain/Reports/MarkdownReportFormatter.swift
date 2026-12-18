import Foundation

enum MarkdownReportFormatter {
    static func format(
        summary: DailyReportSummary,
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = locale
        dateFormatter.timeZone = timeZone
        dateFormatter.dateStyle = .long
        dateFormatter.timeStyle = .none

        let timeFormatter = DateFormatter()
        timeFormatter.locale = locale
        timeFormatter.timeZone = timeZone
        timeFormatter.dateStyle = .none
        timeFormatter.timeStyle = .short

        let dateHeading = dateFormatter.string(from: summary.date)
        let sessionCountLabel = summary.trackedSessionCount == 1 ? "1 session" : "\(summary.trackedSessionCount) sessions"

        var summaryMetrics = "**Tracked Work:** \(summary.formattedTotalTracked) (\(sessionCountLabel))"
        if summary.manualBlockCount > 0 {
            let blockLabel = summary.manualBlockCount == 1 ? "1 block" : "\(summary.manualBlockCount) blocks"
            summaryMetrics += " · **Other Work:** \(summary.formattedTotalManual) (\(blockLabel))"
        }
        if summary.totalPausedSeconds > 0 {
            summaryMetrics += " · **Paused:** \(summary.formattedTotalPaused)"
        }

        var lines: [String] = [
            "# Daily Report — \(dateHeading)",
            "",
            summaryMetrics,
            "",
            "| Time | Task | Type | Duration | Notes |",
            "| --- | --- | --- | --- | --- |"
        ]

        for entry in summary.entries {
            switch entry {
            case .session(let session):
                let start = timeFormatter.string(from: session.startedAt)
                let end = timeFormatter.string(from: session.endedAt)
                let timeCell = start == end ? start : "\(start) – \(end)"
                let taskCell = escapeCell(session.taskNameSnapshot)
                let typeCell = session.isLegacyRest ? "Legacy Rest" : "Tracked"
                let durationCell = DurationFormatter.humanReadable(seconds: session.durationSeconds)
                let notesCell = escapeCell(combinedNotes(for: session, timeFormatter: timeFormatter))

                lines.append("| \(timeCell) | \(taskCell) | \(typeCell) | \(durationCell) | \(notesCell) |")

            case .manualBlock(let block):
                let start = timeFormatter.string(from: block.startedAt)
                let end = timeFormatter.string(from: block.endedAt)
                let timeCell = start == end ? start : "\(start) – \(end)"
                let taskCell = escapeCell(block.title)
                let durationCell = DurationFormatter.humanReadable(seconds: block.durationSeconds)

                lines.append("| \(timeCell) | \(taskCell) | Manual | \(durationCell) |  |")
            }
        }

        return lines.joined(separator: "\n")
    }

    static func pauseSummaryText(for intervals: [PauseInterval], timeFormatter: DateFormatter) -> String? {
        let significant = intervals.significant
        guard !significant.isEmpty else { return nil }
        let total = significant.reduce(0) { $0 + $1.durationSeconds }
        let ranges = significant.map { interval in
            let s = timeFormatter.string(from: interval.startedAt)
            let e = timeFormatter.string(from: interval.endedAt)
            return s == e ? s : "\(s)–\(e)"
        }
        return "Paused \(DurationFormatter.humanReadable(seconds: total)) (\(ranges.joined(separator: ", ")))"
    }

    private static func combinedNotes(for session: FocusSessionRecord, timeFormatter: DateFormatter) -> String {
        let userNotes = session.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let pauseSummary = pauseSummaryText(for: session.pauseIntervals, timeFormatter: timeFormatter)

        switch (userNotes.isEmpty, pauseSummary) {
        case (false, let pause?):
            return "\(userNotes) [\(pause)]"
        case (true, let pause?):
            return pause
        case (false, nil):
            return userNotes
        case (true, nil):
            return ""
        }
    }

    private static func escapeCell(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "|", with: "\\|")
            .replacingOccurrences(of: "\r\n", with: "<br>")
            .replacingOccurrences(of: "\n", with: "<br>")
            .replacingOccurrences(of: "\r", with: "<br>")
    }
}
