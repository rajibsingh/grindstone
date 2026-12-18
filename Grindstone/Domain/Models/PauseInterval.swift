import Foundation

/// Represents a mid-session pause interval recorded during an active tracking period.
/// Pauses shorter than 1 minute (`minimumRecordedSeconds`) are dropped.
struct PauseInterval: Codable, Equatable, Hashable, Sendable {
    static let minimumRecordedSeconds: TimeInterval = 60

    let startedAt: Date
    let endedAt: Date

    init(startedAt: Date, endedAt: Date) {
        self.startedAt = startedAt
        self.endedAt = max(startedAt, endedAt)
    }

    var durationSeconds: Int {
        max(0, Int(endedAt.timeIntervalSince(startedAt).rounded()))
    }

    var meetsMinimumDuration: Bool {
        endedAt.timeIntervalSince(startedAt) >= Self.minimumRecordedSeconds
    }
}

extension Array where Element == PauseInterval {
    /// Drops pauses shorter than `PauseInterval.minimumRecordedSeconds` (1 minute).
    var significant: [PauseInterval] {
        filter(\.meetsMinimumDuration)
    }

    /// Clips pause intervals to `[start, end)` and drops any resulting intervals under 1 minute.
    func clipped(from start: Date, to end: Date) -> [PauseInterval] {
        compactMap { pause in
            let s = Swift.max(start, pause.startedAt)
            let e = Swift.min(end, pause.endedAt)
            guard e > s else { return nil }
            let clipped = PauseInterval(startedAt: s, endedAt: e)
            return clipped.meetsMinimumDuration ? clipped : nil
        }
        .sorted { $0.startedAt < $1.startedAt }
    }

    /// Clips pause intervals to `[start, end)`, merges overlapping/touching intervals,
    /// and drops any interval under 1 minute.
    func clippedAndMerged(from start: Date, to end: Date) -> [PauseInterval] {
        let sorted = compactMap { pause -> PauseInterval? in
            let s = Swift.max(start, pause.startedAt)
            let e = Swift.min(end, pause.endedAt)
            guard e > s else { return nil }
            return PauseInterval(startedAt: s, endedAt: e)
        }
        .sorted { $0.startedAt < $1.startedAt }

        var merged: [PauseInterval] = []
        merged.reserveCapacity(sorted.count)
        for pause in sorted {
            if let last = merged.last, pause.startedAt <= last.endedAt {
                merged[merged.count - 1] = PauseInterval(
                    startedAt: last.startedAt,
                    endedAt: Swift.max(last.endedAt, pause.endedAt)
                )
            } else {
                merged.append(pause)
            }
        }
        return merged.significant
    }
}
