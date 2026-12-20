import Foundation
import SwiftData

/// Immutable value-type record of a completed task occurrence (one-off or recurring).
/// Snapshots name, description, and area fallback so editing or deleting a recurring task
/// never corrupts historical completed records or past daily reports.
struct TaskCompletionRecord: Identifiable, Equatable, Hashable, Sendable {
    let id: UUID
    let taskID: UUID
    let scheduledDate: Date
    let completedDate: Date
    let completedAt: Date
    let taskNameSnapshot: String
    let detailsSnapshot: String
    let areaID: UUID
    let areaNameSnapshot: String
    let areaColorSnapshotRGBA: RGBAColor
    let wasRecurring: Bool
    let manualBlockID: UUID?

    init(
        id: UUID = UUID(),
        taskID: UUID,
        scheduledDate: Date,
        completedDate: Date,
        completedAt: Date = Date(),
        taskNameSnapshot: String,
        detailsSnapshot: String = "",
        areaID: UUID,
        areaNameSnapshot: String,
        areaColorSnapshotRGBA: RGBAColor = .defaultFocusBlue,
        wasRecurring: Bool = false,
        manualBlockID: UUID? = nil
    ) {
        self.id = id
        self.taskID = taskID
        self.scheduledDate = scheduledDate
        self.completedDate = completedDate
        self.completedAt = completedAt
        self.taskNameSnapshot = taskNameSnapshot
        self.detailsSnapshot = detailsSnapshot
        self.areaID = areaID
        self.areaNameSnapshot = areaNameSnapshot
        self.areaColorSnapshotRGBA = areaColorSnapshotRGBA
        self.wasRecurring = wasRecurring
        self.manualBlockID = manualBlockID
    }

    func resolvedAreaName(areasByID: [UUID: AreaDescriptor]) -> String {
        areasByID[areaID]?.name ?? areaNameSnapshot
    }

    func resolvedColorRGBA(areasByID: [UUID: AreaDescriptor]) -> RGBAColor {
        areasByID[areaID]?.colorRGBA ?? areaColorSnapshotRGBA
    }
}

/// Persisted completion record for a single task occurrence.
@Model
final class TaskCompletion {
    var id: UUID
    var taskID: UUID
    var scheduledDate: Date
    var completedDate: Date
    var completedAt: Date
    var taskNameSnapshot: String
    var detailsSnapshot: String = ""
    var areaID: UUID
    var areaNameSnapshot: String
    var areaColorSnapshotData: Data? = nil
    var wasRecurring: Bool = false
    var manualBlockID: UUID? = nil

    init(
        id: UUID = UUID(),
        taskID: UUID,
        scheduledDate: Date,
        completedDate: Date,
        completedAt: Date = Date(),
        taskNameSnapshot: String,
        detailsSnapshot: String = "",
        areaID: UUID,
        areaNameSnapshot: String,
        areaColorSnapshotRGBA: RGBAColor = .defaultFocusBlue,
        wasRecurring: Bool = false,
        manualBlockID: UUID? = nil
    ) {
        self.id = id
        self.taskID = taskID
        self.scheduledDate = scheduledDate
        self.completedDate = completedDate
        self.completedAt = completedAt
        self.taskNameSnapshot = taskNameSnapshot
        self.detailsSnapshot = detailsSnapshot
        self.areaID = areaID
        self.areaNameSnapshot = areaNameSnapshot
        self.areaColorSnapshotData = JSONCodec.encode(areaColorSnapshotRGBA)
        self.wasRecurring = wasRecurring
        self.manualBlockID = manualBlockID
    }

    var areaColorSnapshotRGBA: RGBAColor {
        get {
            guard let data = areaColorSnapshotData,
                  let decoded = JSONCodec.decode(RGBAColor.self, from: data) else {
                return .defaultFocusBlue
            }
            return decoded
        }
        set {
            areaColorSnapshotData = JSONCodec.encode(newValue)
        }
    }

    var record: TaskCompletionRecord {
        TaskCompletionRecord(
            id: id,
            taskID: taskID,
            scheduledDate: scheduledDate,
            completedDate: completedDate,
            completedAt: completedAt,
            taskNameSnapshot: taskNameSnapshot,
            detailsSnapshot: detailsSnapshot,
            areaID: areaID,
            areaNameSnapshot: areaNameSnapshot,
            areaColorSnapshotRGBA: areaColorSnapshotRGBA,
            wasRecurring: wasRecurring,
            manualBlockID: manualBlockID
        )
    }
}
