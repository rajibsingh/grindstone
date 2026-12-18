import Foundation

enum DailyReportEntry: Identifiable, Equatable, Hashable, Sendable {
    case session(FocusSessionRecord)
    case manualBlock(ManualTimeBlockRecord)

    var id: String {
        switch self {
        case .session(let record):
            return "session-\(record.id.uuidString)"
        case .manualBlock(let block):
            return "manual-\(block.id.uuidString)"
        }
    }

    var startedAt: Date {
        switch self {
        case .session(let record): return record.startedAt
        case .manualBlock(let block): return block.startedAt
        }
    }

    var endedAt: Date {
        switch self {
        case .session(let record): return record.endedAt
        case .manualBlock(let block): return block.endedAt
        }
    }
}

struct DailyReportSummary: Equatable, Sendable {
    let date: Date
    let sessions: [FocusSessionRecord]
    let manualBlocks: [ManualTimeBlockRecord]
    let entries: [DailyReportEntry]
    let totalTrackedSeconds: Int
    let trackedSessionCount: Int
    let totalManualSeconds: Int
    let manualBlockCount: Int
    let totalPausedSeconds: Int

    var isEmpty: Bool { entries.isEmpty }

    var formattedTotalTracked: String {
        DurationFormatter.humanReadable(seconds: totalTrackedSeconds)
    }

    var formattedTotalManual: String {
        DurationFormatter.humanReadable(seconds: totalManualSeconds)
    }

    var formattedTotalPaused: String {
        DurationFormatter.humanReadable(seconds: totalPausedSeconds)
    }
}

enum DurationFormatter {
    static func humanReadable(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let remainingSeconds = clamped % 60

        if hours > 0 {
            return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
        }
        if minutes > 0 {
            return remainingSeconds > 0 && minutes < 10 ? "\(minutes)m \(remainingSeconds)s" : "\(minutes)m"
        }
        return "\(remainingSeconds)s"
    }
}

enum ReportAggregator {
    static func summarizeDay(
        date: Date,
        sessions: [FocusSessionRecord],
        manualBlocks: [ManualTimeBlockRecord] = [],
        asOf: Date? = nil
    ) -> DailyReportSummary {
        // Keep tracked sessions (and gracefully preserve any non-zero legacy historical rows in Past Reports).
        let visibleSessions = sessions
            .filter { !$0.isLegacyRest || $0.durationSeconds > 0 }
            .sorted { $0.startedAt < $1.startedAt }

        let elapsedManualBlocks = manualBlocks
            .filter { block in
                guard let asOf else { return true }
                return block.endedAt <= asOf
            }
            .sorted { $0.startedAt < $1.startedAt }

        let entries: [DailyReportEntry] = (
            visibleSessions.map(DailyReportEntry.session) +
            elapsedManualBlocks.map(DailyReportEntry.manualBlock)
        ).sorted { lhs, rhs in
            if lhs.startedAt != rhs.startedAt {
                return lhs.startedAt < rhs.startedAt
            }
            return lhs.endedAt < rhs.endedAt
        }

        let trackedOnly = visibleSessions.filter { !$0.isLegacyRest }
        let totalTrackedSeconds = trackedOnly.reduce(0) { $0 + max(0, $1.durationSeconds) }
        let totalManualSeconds = elapsedManualBlocks.reduce(0) { $0 + $1.durationSeconds }
        let totalPausedSeconds = trackedOnly.reduce(0) { $0 + $1.totalPausedSeconds }

        return DailyReportSummary(
            date: date,
            sessions: visibleSessions,
            manualBlocks: elapsedManualBlocks,
            entries: entries,
            totalTrackedSeconds: totalTrackedSeconds,
            trackedSessionCount: trackedOnly.count,
            totalManualSeconds: totalManualSeconds,
            manualBlockCount: elapsedManualBlocks.count,
            totalPausedSeconds: totalPausedSeconds
        )
    }

    /// Returns day-of-month numbers (1...31) in the target month that contain at least one
    /// tracked session or elapsed manual block.
    static func activeDayNumbers(
        for sessions: [FocusSessionRecord],
        manualBlocks: [ManualTimeBlockRecord] = [],
        asOf: Date? = nil,
        inMonthContaining monthDate: Date,
        calendar: Calendar = .current
    ) -> Set<Int> {
        let targetYM = calendar.dateComponents([.year, .month], from: monthDate)
        var days: Set<Int> = []

        for session in sessions where !session.isLegacyRest || session.durationSeconds > 0 {
            let comps = calendar.dateComponents([.year, .month, .day], from: session.startedAt)
            if comps.year == targetYM.year, comps.month == targetYM.month, let day = comps.day {
                days.insert(day)
            }
        }

        for block in manualBlocks {
            if let asOf, block.endedAt > asOf {
                continue
            }
            let comps = calendar.dateComponents([.year, .month, .day], from: block.startedAt)
            if comps.year == targetYM.year, comps.month == targetYM.month, let day = comps.day {
                days.insert(day)
            }
        }

        return days
    }
}
