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

struct CompletedTaskReportEntry: Identifiable, Equatable, Hashable, Sendable {
    let id: UUID
    let name: String
    let details: String
    let areaName: String
    let areaColorRGBA: RGBAColor
    let wasRecurring: Bool

    init(
        id: UUID = UUID(),
        name: String,
        details: String = "",
        areaName: String,
        areaColorRGBA: RGBAColor = .defaultFocusBlue,
        wasRecurring: Bool = false
    ) {
        self.id = id
        self.name = name
        self.details = details
        self.areaName = areaName
        self.areaColorRGBA = areaColorRGBA
        self.wasRecurring = wasRecurring
    }
}

struct DailyReportSummary: Equatable, Sendable {
    let date: Date
    let isFutureSchedule: Bool
    let sessions: [FocusSessionRecord]
    let manualBlocks: [ManualTimeBlockRecord]
    let entries: [DailyReportEntry]
    /// Standalone completed tasks (not owned by a Planner block).
    let completedTasks: [CompletedTaskReportEntry]
    /// Completed tasks owned by each Tracked Session or elapsed Manual Block on this day.
    let blockCompletedTasks: [UUID: [CompletedTaskReportEntry]]
    let sessionAreaNames: [UUID: String]
    let manualBlockAreaNames: [UUID: String]
    let totalTrackedSeconds: Int
    let trackedSessionCount: Int
    let totalManualSeconds: Int
    let manualBlockCount: Int
    let totalPausedSeconds: Int

    /// Standalone completed task count.
    var completedTaskCount: Int { completedTasks.count }

    /// Total completed tasks across Tracked Sessions, Manual Blocks, and standalone completions.
    var totalCompletedTaskCount: Int {
        let ownedCount = blockCompletedTasks.values.reduce(0) { $0 + $1.count }
        return completedTasks.count + ownedCount
    }

    var isEmpty: Bool { entries.isEmpty && completedTasks.isEmpty }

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
        completedTasks: [CompletedTaskReportEntry] = [],
        blockCompletedTasks: [UUID: [CompletedTaskReportEntry]] = [:],
        activitiesByID: [UUID: ActivityDescriptor] = [:],
        areasByID: [UUID: AreaDescriptor] = [:],
        asOf: Date? = nil,
        calendar: Calendar = .current
    ) -> DailyReportSummary {
        let isFutureSchedule: Bool
        if let asOf {
            isFutureSchedule = calendar.startOfDay(for: date) > calendar.startOfDay(for: asOf)
        } else {
            isFutureSchedule = false
        }

        if isFutureSchedule {
            let scheduledBlocks = manualBlocks.sorted { $0.startedAt < $1.startedAt }
            let entries = scheduledBlocks.map(DailyReportEntry.manualBlock)
            let totalManualSeconds = scheduledBlocks.reduce(0) { $0 + $1.durationSeconds }
            var manualBlockAreaNames: [UUID: String] = [:]
            for block in scheduledBlocks {
                if let area = block.resolvedArea(areasByID: areasByID) {
                    manualBlockAreaNames[block.id] = area.name
                }
            }

            return DailyReportSummary(
                date: date,
                isFutureSchedule: true,
                sessions: [],
                manualBlocks: scheduledBlocks,
                entries: entries,
                completedTasks: [],
                blockCompletedTasks: [:],
                sessionAreaNames: [:],
                manualBlockAreaNames: manualBlockAreaNames,
                totalTrackedSeconds: 0,
                trackedSessionCount: 0,
                totalManualSeconds: totalManualSeconds,
                manualBlockCount: scheduledBlocks.count,
                totalPausedSeconds: 0
            )
        }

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

        let visibleOwnerIDs = Set(visibleSessions.map(\.id)).union(elapsedManualBlocks.map(\.id))
        let scopedBlockTasks = blockCompletedTasks.filter { visibleOwnerIDs.contains($0.key) }

        let entries: [DailyReportEntry] = (
            visibleSessions.map(DailyReportEntry.session) +
            elapsedManualBlocks.map(DailyReportEntry.manualBlock)
        ).sorted { lhs, rhs in
            if lhs.startedAt != rhs.startedAt {
                return lhs.startedAt < rhs.startedAt
            }
            return lhs.endedAt < rhs.endedAt
        }

        var sessionAreaNames: [UUID: String] = [:]
        for session in visibleSessions {
            if let areaName = session.resolvedAreaName(activitiesByID: activitiesByID), !areaName.isEmpty {
                sessionAreaNames[session.id] = areaName
            }
        }

        var manualBlockAreaNames: [UUID: String] = [:]
        for block in elapsedManualBlocks {
            if let area = block.resolvedArea(areasByID: areasByID) {
                manualBlockAreaNames[block.id] = area.name
            }
        }

        let trackedOnly = visibleSessions.filter { !$0.isLegacyRest }
        let totalTrackedSeconds = trackedOnly.reduce(0) { $0 + max(0, $1.durationSeconds) }
        let totalManualSeconds = elapsedManualBlocks.reduce(0) { $0 + $1.durationSeconds }
        let totalPausedSeconds = trackedOnly.reduce(0) { $0 + $1.totalPausedSeconds }

        return DailyReportSummary(
            date: date,
            isFutureSchedule: false,
            sessions: visibleSessions,
            manualBlocks: elapsedManualBlocks,
            entries: entries,
            completedTasks: completedTasks,
            blockCompletedTasks: scopedBlockTasks,
            sessionAreaNames: sessionAreaNames,
            manualBlockAreaNames: manualBlockAreaNames,
            totalTrackedSeconds: totalTrackedSeconds,
            trackedSessionCount: trackedOnly.count,
            totalManualSeconds: totalManualSeconds,
            manualBlockCount: elapsedManualBlocks.count,
            totalPausedSeconds: totalPausedSeconds
        )
    }

    /// Lightweight metadata projection for month-calendar highlighting without decoding session JSON blobs.
    struct SessionDayStamp: Sendable {
        let startedAt: Date
        let isLegacyRest: Bool
        let durationSeconds: Int
    }

    struct ManualBlockDayStamp: Sendable {
        let startedAt: Date
        let endedAt: Date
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
        activeDayNumbers(
            forSessionStamps: sessions.map {
                SessionDayStamp(startedAt: $0.startedAt, isLegacyRest: $0.isLegacyRest, durationSeconds: $0.durationSeconds)
            },
            manualBlockStamps: manualBlocks.map {
                ManualBlockDayStamp(startedAt: $0.startedAt, endedAt: $0.endedAt)
            },
            asOf: asOf,
            inMonthContaining: monthDate,
            calendar: calendar
        )
    }

    static func activeDayNumbers(
        forSessionStamps sessions: [SessionDayStamp],
        manualBlockStamps manualBlocks: [ManualBlockDayStamp],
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
