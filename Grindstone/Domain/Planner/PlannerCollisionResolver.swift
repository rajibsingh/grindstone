import Foundation

enum ManualBlockResizeEdge: Equatable, Sendable {
    case top
    case bottom
}

struct PushResolutionResult: Equatable, Sendable {
    let updatedBlocks: [ManualTimeBlockRecord]
    let createdNextDayBlocks: [ManualTimeBlockRecord]

    var hasChanges: Bool {
        !updatedBlocks.isEmpty || !createdNextDayBlocks.isEmpty
    }
}

enum EditedRangeValidationError: Error, Equatable, Sendable {
    case endBeforeMinimumDuration(minimumSeconds: Int)
    case outOfDayBounds
    case overlapsExistingBlock

    var message: String {
        switch self {
        case .endBeforeMinimumDuration(let seconds):
            let mins = max(1, seconds / 60)
            return "End time must be at least \(mins) minute\(mins == 1 ? "" : "s") after start time."
        case .outOfDayBounds:
            return "Time range must stay within this day."
        case .overlapsExistingBlock:
            return "This time range overlaps another block on the timeline."
        }
    }
}

/// Pure geometry, 5-minute snapping, non-overlap clamping, floating copy placement,
/// 1-minute advance collision detection, and incremental push-forward / midnight-split resolver.
enum PlannerCollisionResolver {
    static let snapInterval: TimeInterval = 5 * 60
    static let minimumBlockDuration: TimeInterval = 5 * 60
    static let minimumTrackedResizeDuration: TimeInterval = 60
    static let collisionPromptLeadTime: TimeInterval = 60

    static func snapToGrid(_ date: Date, dayStart: Date, dayEnd: Date) -> Date {
        let offset = date.timeIntervalSince(dayStart)
        let snappedOffset = (offset / snapInterval).rounded() * snapInterval
        let candidate = dayStart.addingTimeInterval(snappedOffset)
        return min(dayEnd, max(dayStart, candidate))
    }

    /// Computes all open (unoccupied) gaps inside `[dayStart, dayEnd]`.
    static func openGaps(
        occupied: [TimeRange],
        dayStart: Date,
        dayEnd: Date
    ) -> [TimeRange] {
        let bounds = TimeRange(start: dayStart, end: dayEnd)
        let clipped = occupied
            .compactMap { $0.clamped(to: bounds) }
            .sorted { $0.start < $1.start }

        var merged: [TimeRange] = []
        for range in clipped {
            if let last = merged.last, range.start <= last.end {
                merged[merged.count - 1] = TimeRange(start: last.start, end: max(last.end, range.end))
            } else {
                merged.append(range)
            }
        }

        var gaps: [TimeRange] = []
        var cursor = dayStart
        for range in merged {
            if range.start > cursor {
                gaps.append(TimeRange(start: cursor, end: range.start))
            }
            cursor = max(cursor, range.end)
        }
        if dayEnd > cursor {
            gaps.append(TimeRange(start: cursor, end: dayEnd))
        }
        return gaps
    }

    /// Resolves a drag-to-create selection box clamped to the enclosing open gap,
    /// snapped to 5-minute increments with a 5-minute minimum duration.
    static func clampedCreationRange(
        anchor: Date,
        current: Date,
        occupied: [TimeRange],
        dayStart: Date,
        dayEnd: Date
    ) -> TimeRange? {
        let gaps = openGaps(occupied: occupied, dayStart: dayStart, dayEnd: dayEnd)
        guard let gap = gaps.first(where: { anchor >= $0.start && anchor <= $0.end }),
              gap.duration >= minimumBlockDuration else {
            return nil
        }

        let snappedAnchor = min(gap.end, max(gap.start, snapToGrid(anchor, dayStart: dayStart, dayEnd: dayEnd)))
        let snappedCurrent = min(gap.end, max(gap.start, snapToGrid(current, dayStart: dayStart, dayEnd: dayEnd)))

        return enforcedMinimumRange(
            start: min(snappedAnchor, snappedCurrent),
            end: max(snappedAnchor, snappedCurrent),
            expandingForward: current >= anchor,
            within: gap
        )
    }

    private static func enforcedMinimumRange(
        start: Date,
        end: Date,
        expandingForward: Bool,
        within gap: TimeRange
    ) -> TimeRange? {
        var s = start
        var e = end
        if e.timeIntervalSince(s) < minimumBlockDuration {
            if expandingForward {
                e = min(gap.end, s.addingTimeInterval(minimumBlockDuration))
                s = min(s, max(gap.start, e.addingTimeInterval(-minimumBlockDuration)))
            } else {
                s = max(gap.start, e.addingTimeInterval(-minimumBlockDuration))
                e = max(e, min(gap.end, s.addingTimeInterval(minimumBlockDuration)))
            }
        }
        guard e.timeIntervalSince(s) >= minimumBlockDuration else { return nil }
        return TimeRange(start: s, end: e)
    }

    /// Resolves resizing a block's top or bottom edge, snapped to 5-minute increments
    /// and clamped strictly against neighboring blocks.
    static func clampedResizeRange(
        original: TimeRange,
        edge: ManualBlockResizeEdge,
        target: Date,
        occupied: [TimeRange],
        dayStart: Date,
        dayEnd: Date,
        minimumDuration: TimeInterval = minimumBlockDuration
    ) -> TimeRange {
        let snappedTarget = snapToGrid(target, dayStart: dayStart, dayEnd: dayEnd)

        switch edge {
        case .top:
            let lowerBound = occupied
                .filter { $0.end <= original.start }
                .map(\.end)
                .max() ?? dayStart
            let upperBound = original.end.addingTimeInterval(-minimumDuration)
            let clampedStart = min(upperBound, max(max(dayStart, lowerBound), snappedTarget))
            return TimeRange(start: clampedStart, end: original.end)

        case .bottom:
            let upperBound = occupied
                .filter { $0.start >= original.end }
                .map(\.start)
                .min() ?? dayEnd
            let lowerBound = original.start.addingTimeInterval(minimumDuration)
            let clampedEnd = max(lowerBound, min(min(dayEnd, upperBound), snappedTarget))
            return TimeRange(start: original.start, end: clampedEnd)
        }
    }

    /// Resolves moving an existing block (manual or tracked) to `proposedStart`, snapping to 5-minute increments
    /// and ensuring it lands cleanly inside an open gap ≥ its duration without overlapping any block.
    static func clampedMoveRange(
        duration: TimeInterval,
        proposedStart: Date,
        occupied: [TimeRange],
        dayStart: Date,
        dayEnd: Date,
        minimumDuration: TimeInterval = minimumBlockDuration
    ) -> TimeRange? {
        guard duration >= minimumDuration else { return nil }
        let gaps = openGaps(occupied: occupied, dayStart: dayStart, dayEnd: dayEnd)
            .filter { $0.duration >= duration }
        guard !gaps.isEmpty else { return nil }

        let snappedStart = snapToGrid(proposedStart, dayStart: dayStart, dayEnd: dayEnd)
        let proposedCenter = proposedStart.addingTimeInterval(duration / 2)

        var bestRange: TimeRange?
        var bestDistance = TimeInterval.greatestFiniteMagnitude

        for gap in gaps {
            let maxStart = gap.end.addingTimeInterval(-duration)
            let candidateStart = min(maxStart, max(gap.start, snappedStart))
            let candidate = TimeRange(start: candidateStart, end: candidateStart.addingTimeInterval(duration))
            let distance = abs(candidate.start.timeIntervalSince(proposedStart))
                + (gap.contains(proposedCenter) ? 0 : 1)
            if distance < bestDistance {
                bestDistance = distance
                bestRange = candidate
            }
        }

        return bestRange
    }

    /// Validates an explicitly entered start/end time range (from time pickers) against
    /// day boundaries, minimum duration, and non-overlap invariants.
    static func validateEditedRange(
        start: Date,
        end: Date,
        occupied: [TimeRange],
        dayStart: Date,
        dayEnd: Date,
        minimumDuration: TimeInterval = minimumTrackedResizeDuration
    ) -> Result<TimeRange, EditedRangeValidationError> {
        guard start >= dayStart && end <= dayEnd else {
            return .failure(.outOfDayBounds)
        }
        guard end.timeIntervalSince(start) >= minimumDuration else {
            return .failure(.endBeforeMinimumDuration(minimumSeconds: Int(minimumDuration)))
        }
        let candidate = TimeRange(start: start, end: end)
        if occupied.contains(where: { $0.intersects(candidate) }) {
            return .failure(.overlapsExistingBlock)
        }
        return .success(candidate)
    }

    /// Finds a sensible default open time range on `[dayStart, dayEnd]` near `preferredStart`
    /// for creating a new timed session directly on the Planner timeline.
    static func suggestedOpenRange(
        preferredStart: Date,
        preferredDuration: TimeInterval = 30 * 60,
        occupied: [TimeRange],
        dayStart: Date,
        dayEnd: Date,
        minimumDuration: TimeInterval = minimumTrackedResizeDuration
    ) -> TimeRange? {
        let gaps = openGaps(occupied: occupied, dayStart: dayStart, dayEnd: dayEnd)
            .filter { $0.duration >= minimumDuration }
        guard !gaps.isEmpty else { return nil }

        let snappedPreferred = snapToGrid(preferredStart, dayStart: dayStart, dayEnd: dayEnd)
        let chosenGap = gaps.first(where: { snappedPreferred >= $0.start && snappedPreferred < $0.end })
            ?? gaps.min(by: {
                let d0 = min(abs($0.start.timeIntervalSince(snappedPreferred)), abs($0.end.timeIntervalSince(snappedPreferred)))
                let d1 = min(abs($1.start.timeIntervalSince(snappedPreferred)), abs($1.end.timeIntervalSince(snappedPreferred)))
                return d0 < d1
            })!

        let start = min(
            max(chosenGap.start, snappedPreferred),
            chosenGap.end.addingTimeInterval(-minimumDuration)
        )
        let end = min(chosenGap.end, start.addingTimeInterval(preferredDuration))
        return TimeRange(start: start, end: end)
    }

    /// Resolves snap placement for a floating copied block at `cursorTime`.
    /// Returns `nil` unless `cursorTime` is inside an open gap large enough to fit `duration`.
    static func floatingSnapRange(
        duration: TimeInterval,
        cursorTime: Date,
        occupied: [TimeRange],
        dayStart: Date,
        dayEnd: Date
    ) -> TimeRange? {
        guard duration >= minimumBlockDuration else { return nil }
        let gaps = openGaps(occupied: occupied, dayStart: dayStart, dayEnd: dayEnd)

        guard let gap = gaps.first(where: { cursorTime >= $0.start && cursorTime <= $0.end }),
              gap.duration >= duration else {
            return nil
        }

        let desiredStart = cursorTime.addingTimeInterval(-duration / 2)
        let snappedStart = snapToGrid(desiredStart, dayStart: dayStart, dayEnd: dayEnd)
        let maxStart = gap.end.addingTimeInterval(-duration)
        let clampedStart = min(maxStart, max(gap.start, snappedStart))
        return TimeRange(start: clampedStart, end: clampedStart.addingTimeInterval(duration))
    }

    /// Detects the earliest upcoming scheduled manual block that a running timer is within
    /// `leadTimeSeconds` (default 60s) of colliding with, excluding blocks already approved to push.
    static func upcomingCollisionBlock(
        liveStart: Date,
        now: Date,
        manualBlocks: [ManualTimeBlockRecord],
        approvedPushBlockIDs: Set<UUID>,
        leadTimeSeconds: TimeInterval = collisionPromptLeadTime
    ) -> ManualTimeBlockRecord? {
        manualBlocks
            .sorted { $0.startedAt < $1.startedAt }
            .first { block in
                guard !approvedPushBlockIDs.contains(block.id) else { return false }
                guard block.endedAt > liveStart else { return false }
                let triggerTime = block.startedAt.addingTimeInterval(-leadTimeSeconds)
                return now >= triggerTime
            }
    }

    /// Pushes colliding manual blocks forward past `activeRange.end`, cascading pushes
    /// through subsequent manual blocks and splitting any block crossing midnight (`dayEnd`)
    /// into a separate block starting at `00:00` on the next day.
    static func resolveTimerPush(
        activeRange: TimeRange,
        manualBlocks: [ManualTimeBlockRecord],
        dayEnd: Date
    ) -> PushResolutionResult {
        guard !activeRange.isEmpty else {
            return PushResolutionResult(updatedBlocks: [], createdNextDayBlocks: [])
        }

        let sorted = manualBlocks.sorted { $0.startedAt < $1.startedAt }
        var updatedBlocks: [ManualTimeBlockRecord] = []
        var createdNextDayBlocks: [ManualTimeBlockRecord] = []
        var pushFloor: Date?

        for block in sorted {
            guard let newStart = requiredPushStart(for: block, activeRange: activeRange, pushFloor: pushFloor) else {
                if pushFloor != nil { break }
                continue
            }

            let newEnd = newStart.addingTimeInterval(block.durationInterval)
            pushFloor = newEnd

            let split = splitIfCrossingMidnight(block: block, newStart: newStart, newEnd: newEnd, dayEnd: dayEnd)
            updatedBlocks.append(split.updated)
            if let overflow = split.nextDayOverflow {
                createdNextDayBlocks.append(overflow)
            }
        }

        return PushResolutionResult(
            updatedBlocks: updatedBlocks,
            createdNextDayBlocks: createdNextDayBlocks
        )
    }

    private static func requiredPushStart(
        for block: ManualTimeBlockRecord,
        activeRange: TimeRange,
        pushFloor: Date?
    ) -> Date? {
        let collides = block.timeRange.intersects(activeRange)
        if let floor = pushFloor {
            if block.startedAt < floor { return floor }
            return collides ? max(floor, activeRange.end) : nil
        }
        return collides ? activeRange.end : nil
    }

    private static func splitIfCrossingMidnight(
        block: ManualTimeBlockRecord,
        newStart: Date,
        newEnd: Date,
        dayEnd: Date
    ) -> (updated: ManualTimeBlockRecord, nextDayOverflow: ManualTimeBlockRecord?) {
        guard newStart < dayEnd && newEnd > dayEnd else {
            let moved = ManualTimeBlockRecord(
                id: block.id,
                title: block.title,
                areaID: block.areaID,
                notes: block.notes,
                startedAt: newStart,
                endedAt: newEnd,
                createdAt: block.createdAt
            )
            return (moved, nil)
        }

        let todayPart = ManualTimeBlockRecord(
            id: block.id,
            title: block.title,
            areaID: block.areaID,
            notes: block.notes,
            startedAt: newStart,
            endedAt: dayEnd,
            createdAt: block.createdAt
        )
        let tomorrowPart = ManualTimeBlockRecord(
            id: UUID(),
            title: block.title,
            areaID: block.areaID,
            notes: block.notes,
            startedAt: dayEnd,
            endedAt: newEnd,
            createdAt: block.createdAt
        )
        return (todayPart, tomorrowPart)
    }
}
