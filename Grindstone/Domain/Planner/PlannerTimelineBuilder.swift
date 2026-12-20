import Foundation

/// Pure builder that transforms persisted tracked sessions and any live count-up timer block
/// into 24-hour Planner blocks colored by each activity's current color with inline Pause bands.
enum PlannerTimelineBuilder {
    static func buildTrackedBlocks(
        forDay dayDate: Date,
        now: Date,
        sessions: [FocusSessionRecord],
        activitiesByID: [UUID: ActivityDescriptor],
        liveBlock: LiveTimerBlock?,
        calendar: Calendar = .current
    ) -> [PlannerTrackedBlock] {
        let dayBounds = calendar.dayBounds(for: dayDate)

        var blocks: [PlannerTrackedBlock] = []

        // 1. Completed tracked sessions for the day (skipping any legacy Rest artifacts).
        let trackedSessions = sessions
            .filter { !$0.isLegacyRest && $0.endedAt > $0.startedAt }
            .sorted { $0.startedAt < $1.startedAt }

        for session in trackedSessions {
            let color = session.resolvedColorRGBA(activitiesByID: activitiesByID)
            let segments = carveSegments(
                idPrefix: "session-\(session.id.uuidString)",
                start: session.startedAt,
                end: session.endedAt,
                pauses: session.pauseIntervals
            )
            if let block = makeClampedBlock(
                id: "session-\(session.id.uuidString)",
                sessionID: session.id,
                activityID: session.activityID,
                activityName: session.activityNameSnapshot,
                colorRGBA: color,
                isLive: false,
                isPaused: false,
                segments: segments,
                bounds: dayBounds,
                session: session,
                liveBlock: nil
            ) {
                blocks.append(block)
            }
        }

        // 2. Live growing block (starts at startedAt and grows downward to `now`).
        if let live = liveBlock {
            let resolvedColor = activitiesByID[live.activityID]?.colorRGBA ?? live.colorRGBA
            let effectiveEnd = max(live.startedAt.addingTimeInterval(1), live.currentEnd)
            let segments = carveSegments(
                idPrefix: "live",
                start: live.startedAt,
                end: effectiveEnd,
                pauses: live.pauseIntervals
            )
            if let block = makeClampedBlock(
                id: "live-active-session",
                sessionID: nil,
                activityID: live.activityID,
                activityName: live.activityName,
                colorRGBA: resolvedColor,
                isLive: true,
                isPaused: live.isPaused,
                segments: segments,
                bounds: dayBounds,
                session: nil,
                liveBlock: live
            ) {
                blocks.append(block)
            }
        }

        return blocks.sorted { $0.start < $1.start }
    }

    static func carveSegments(
        idPrefix: String,
        start: Date,
        end: Date,
        pauses: [PauseInterval]
    ) -> [PlannerBlockSegment] {
        guard end > start else { return [] }
        let mergedPauses = pauses.clippedAndMerged(from: start, to: end)

        var result: [PlannerBlockSegment] = []
        var cursor = start
        var index = 0

        for pause in mergedPauses {
            if pause.startedAt > cursor {
                result.append(
                    PlannerBlockSegment(
                        id: "\(idPrefix)-tracked-\(index)",
                        kind: .tracked,
                        start: cursor,
                        end: pause.startedAt
                    )
                )
                index += 1
            }
            result.append(
                PlannerBlockSegment(
                    id: "\(idPrefix)-pause-\(index)",
                    kind: .pause,
                    start: pause.startedAt,
                    end: pause.endedAt
                )
            )
            index += 1
            cursor = max(cursor, pause.endedAt)
        }

        if end > cursor {
            result.append(
                PlannerBlockSegment(
                    id: "\(idPrefix)-tracked-\(index)",
                    kind: .tracked,
                    start: cursor,
                    end: end
                )
            )
        }

        return result
    }

    private static func makeClampedBlock(
        id: String,
        sessionID: UUID?,
        activityID: UUID?,
        activityName: String,
        colorRGBA: RGBAColor,
        isLive: Bool,
        isPaused: Bool,
        segments: [PlannerBlockSegment],
        bounds: TimeRange,
        session: FocusSessionRecord?,
        liveBlock: LiveTimerBlock?
    ) -> PlannerTrackedBlock? {
        let clampedSegments = segments.compactMap { seg -> PlannerBlockSegment? in
            let s = max(seg.start, bounds.start)
            let e = min(seg.end, bounds.end)
            guard e > s else { return nil }
            return PlannerBlockSegment(
                id: seg.id,
                kind: seg.kind,
                start: s,
                end: e
            )
        }

        guard let first = clampedSegments.first, let last = clampedSegments.last else {
            return nil
        }

        return PlannerTrackedBlock(
            id: id,
            sessionID: sessionID,
            activityID: activityID,
            activityName: activityName,
            colorRGBA: colorRGBA,
            isLive: isLive,
            isPaused: isPaused,
            start: first.start,
            end: last.end,
            segments: clampedSegments,
            session: session,
            liveBlock: liveBlock
        )
    }
}
