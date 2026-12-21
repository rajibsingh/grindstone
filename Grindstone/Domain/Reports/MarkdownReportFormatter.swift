import Foundation

enum MarkdownReportFormatter {
    static func format(
        summary: DailyReportSummary,
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) -> String {
        let dateFormatter = DateFormatterCache.shared.formatter(
            dateStyle: .long,
            timeStyle: .none,
            locale: locale,
            timeZone: timeZone
        )
        let timeFormatter = DateFormatterCache.shared.formatter(
            dateStyle: .none,
            timeStyle: .short,
            locale: locale,
            timeZone: timeZone
        )

        let dateHeading = dateFormatter.string(from: summary.date)
        let summaryMetrics: String
        if summary.isFutureSchedule {
            let blockLabel = summary.manualBlockCount == 1 ? "1 block" : "\(summary.manualBlockCount) blocks"
            summaryMetrics = "**Scheduled Work:** \(summary.formattedTotalManual) (\(blockLabel))"
        } else {
            let sessionCountLabel = summary.trackedSessionCount == 1 ? "1 session" : "\(summary.trackedSessionCount) sessions"
            var metrics = "**Tracked Work:** \(summary.formattedTotalTracked) (\(sessionCountLabel))"
            if summary.manualBlockCount > 0 {
                let blockLabel = summary.manualBlockCount == 1 ? "1 block" : "\(summary.manualBlockCount) blocks"
                metrics += " · **Other Work:** \(summary.formattedTotalManual) (\(blockLabel))"
            }
            if summary.totalPausedSeconds > 0 {
                metrics += " · **Paused:** \(summary.formattedTotalPaused)"
            }
            if summary.totalCompletedTaskCount > 0 {
                let taskLabel = summary.totalCompletedTaskCount == 1 ? "1 task" : "\(summary.totalCompletedTaskCount) tasks"
                metrics += " · **Completed Tasks:** \(taskLabel)"
            }
            summaryMetrics = metrics
        }

        var lines: [String] = [
            "# Daily Report — \(dateHeading)",
            "",
            summaryMetrics
        ]

        if !summary.entries.isEmpty || summary.completedTasks.isEmpty {
            lines.append("")
            lines.append("| Time | Area | Activity | Type | Duration | Tasks | Notes |")
            lines.append("| --- | --- | --- | --- | --- | --- | --- |")

            for entry in summary.entries {
                switch entry {
                case .session(let session):
                    let start = timeFormatter.string(from: session.startedAt)
                    let end = timeFormatter.string(from: session.endedAt)
                    let timeCell = start == end ? start : "\(start) – \(end)"
                    let areaCell = escapeCell(summary.sessionAreaNames[session.id] ?? session.areaNameSnapshot ?? "")
                    let activityCell = escapeCell(session.activityNameSnapshot)
                    let typeCell = session.isLegacyRest ? "Legacy Rest" : "Tracked"
                    let durationCell = DurationFormatter.humanReadable(seconds: session.durationSeconds)
                    let ownedTasks = summary.blockCompletedTasks[session.id] ?? []
                    let tasksCell = ownedTasks.map { escapeCell($0.name) }.joined(separator: ", ")
                    let notesCell = escapeCell(combinedNotes(for: session, timeFormatter: timeFormatter))

                    lines.append("| \(timeCell) | \(areaCell) | \(activityCell) | \(typeCell) | \(durationCell) | \(tasksCell) | \(notesCell) |")

                case .manualBlock(let block):
                    let start = timeFormatter.string(from: block.startedAt)
                    let end = timeFormatter.string(from: block.endedAt)
                    let timeCell = start == end ? start : "\(start) – \(end)"
                    let areaCell = escapeCell(summary.manualBlockAreaNames[block.id] ?? "")
                    let activityCell = escapeCell(block.title)
                    let typeCell = summary.isFutureSchedule ? "Scheduled" : "Manual"
                    let durationCell = DurationFormatter.humanReadable(seconds: block.durationSeconds)
                    let ownedTasks = summary.blockCompletedTasks[block.id] ?? []
                    let tasksCell = ownedTasks.map { escapeCell($0.name) }.joined(separator: ", ")
                    let notesCell = escapeCell(block.notes)

                    lines.append("| \(timeCell) | \(areaCell) | \(activityCell) | \(typeCell) | \(durationCell) | \(tasksCell) | \(notesCell) |")
                }
            }
        }

        if !summary.completedTasks.isEmpty {
            lines.append("")
            lines.append("## Completed Tasks")
            lines.append("")
            lines.append("| Task | Area | Notes |")
            lines.append("| --- | --- | --- |")

            for task in summary.completedTasks {
                let taskCell = escapeCell(task.name)
                let areaCell = escapeCell(task.areaName)
                let notesCell = escapeCell(task.details)
                lines.append("| \(taskCell) | \(areaCell) | \(notesCell) |")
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
