import Foundation
import SwiftData

/// Immutable, value-type representation of a user-created manual time block for the Planner and Reports.
struct ManualTimeBlockRecord: Identifiable, Equatable, Hashable, Sendable {
    let id: UUID
    let title: String
    let startedAt: Date
    let endedAt: Date
    let createdAt: Date

    init(
        id: UUID = UUID(),
        title: String = "Untitled",
        startedAt: Date,
        endedAt: Date,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = Self.normalizedTitle(title)
        self.startedAt = startedAt
        self.endedAt = max(startedAt, endedAt)
        self.createdAt = createdAt
    }

    var durationSeconds: Int {
        max(0, Int(endedAt.timeIntervalSince(startedAt).rounded()))
    }

    var durationInterval: TimeInterval {
        max(0, endedAt.timeIntervalSince(startedAt))
    }

    var timeRange: TimeRange {
        TimeRange(start: startedAt, end: endedAt)
    }

    static func normalizedTitle(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled" : trimmed
    }
}

/// Persisted manual time block created on the Planner timeline (past backfill or future planning).
@Model
final class ManualTimeBlock {
    var id: UUID
    var title: String
    var startedAt: Date
    var endedAt: Date
    var createdAt: Date

    init(
        id: UUID = UUID(),
        title: String = "Untitled",
        startedAt: Date,
        endedAt: Date,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = ManualTimeBlockRecord.normalizedTitle(title)
        self.startedAt = startedAt
        self.endedAt = max(startedAt, endedAt)
        self.createdAt = createdAt
    }

    var record: ManualTimeBlockRecord {
        ManualTimeBlockRecord(
            id: id,
            title: title,
            startedAt: startedAt,
            endedAt: endedAt,
            createdAt: createdAt
        )
    }
}
