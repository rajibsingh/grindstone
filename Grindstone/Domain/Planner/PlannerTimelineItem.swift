import Foundation

/// Half-open time interval `[start, end)` on the Planner timeline.
struct TimeRange: Equatable, Hashable, Sendable {
    let start: Date
    let end: Date

    init(start: Date, end: Date) {
        self.start = start
        self.end = max(start, end)
    }

    var duration: TimeInterval {
        max(0, end.timeIntervalSince(start))
    }

    var isEmpty: Bool {
        duration <= 0
    }

    func intersects(_ other: TimeRange) -> Bool {
        start < other.end && end > other.start
    }

    func contains(_ date: Date) -> Bool {
        date >= start && date < end
    }

    func clamped(to bounds: TimeRange) -> TimeRange? {
        let clampedStart = max(start, bounds.start)
        let clampedEnd = min(end, bounds.end)
        guard clampedEnd > clampedStart else { return nil }
        return TimeRange(start: clampedStart, end: clampedEnd)
    }
}

enum PlannerSegmentKind: Equatable, Hashable, Sendable {
    case tracked
    case pause
}

/// Visual slice inside a tracked session block (active tracked work or inline Pause band).
struct PlannerBlockSegment: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let kind: PlannerSegmentKind
    let start: Date
    let end: Date

    var duration: TimeInterval {
        max(0, end.timeIntervalSince(start))
    }
}

/// Immutable display model for a tracked Activity block on the Planner timeline
/// (either a completed persisted session or a live growing block up to `now`).
struct PlannerTrackedBlock: Identifiable, Equatable, Sendable {
    let id: String
    let sessionID: UUID?
    let activityID: UUID?
    let activityName: String
    let colorRGBA: RGBAColor
    let isLive: Bool
    let isPaused: Bool
    let start: Date
    let end: Date
    let segments: [PlannerBlockSegment]
    let session: FocusSessionRecord?
    let liveBlock: LiveTimerBlock?

    var timeRange: TimeRange {
        TimeRange(start: start, end: end)
    }
}
