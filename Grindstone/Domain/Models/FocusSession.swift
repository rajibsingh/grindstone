import Foundation
import SwiftData
import SwiftUI

/// Immutable, value-type representation of a recorded tracked session for the Planner, Reports, and testing.
struct FocusSessionRecord: Identifiable, Equatable, Hashable, Sendable {
    let id: UUID
    let taskID: UUID?
    let taskNameSnapshot: String
    let colorSnapshotRGBA: RGBAColor
    let startedAt: Date
    let endedAt: Date
    let durationSeconds: Int
    let notes: String
    let pauseIntervals: [PauseInterval]
    let isLegacyRest: Bool

    init(
        id: UUID = UUID(),
        taskID: UUID? = nil,
        taskNameSnapshot: String,
        colorSnapshotRGBA: RGBAColor = .defaultFocusBlue,
        startedAt: Date,
        endedAt: Date,
        durationSeconds: Int,
        notes: String = "",
        pauseIntervals: [PauseInterval] = [],
        isLegacyRest: Bool = false
    ) {
        self.id = id
        self.taskID = taskID
        self.taskNameSnapshot = taskNameSnapshot
        self.colorSnapshotRGBA = colorSnapshotRGBA
        self.startedAt = startedAt
        self.endedAt = max(startedAt, endedAt)
        self.durationSeconds = max(0, durationSeconds)
        self.notes = notes
        self.pauseIntervals = pauseIntervals.significant
        self.isLegacyRest = isLegacyRest
    }

    var totalPausedSeconds: Int {
        pauseIntervals.reduce(0) { $0 + $1.durationSeconds }
    }

    /// Dynamically reflects the associated Task's current color if the task still exists,
    /// falling back to the saved color snapshot if the task was deleted.
    func resolvedColorRGBA(tasksByID: [UUID: TaskDescriptor]) -> RGBAColor {
        if let taskID, let task = tasksByID[taskID] {
            return task.colorRGBA
        }
        return colorSnapshotRGBA
    }

    func resolvedColor(tasksByID: [UUID: TaskDescriptor]) -> Color {
        resolvedColorRGBA(tasksByID: tasksByID).color
    }
}

/// Persisted tracked work session.
/// Stores `taskID` (for dynamic color reflection) plus `taskNameSnapshot` & `colorSnapshotData`
/// so deleting a task never corrupts historical reports. Legacy Pomodoro fields retain defaults
/// for automatic SwiftData lightweight migration.
@Model
final class FocusSession {
    var id: UUID
    var taskID: UUID? = nil
    var taskNameSnapshot: String
    var colorSnapshotData: Data? = nil
    var phaseRawValue: String = "focus"
    var startedAt: Date
    var endedAt: Date
    var durationSeconds: Int
    var wasEndedEarly: Bool = false
    var wasSkipped: Bool = false
    var notes: String = ""
    var pauseIntervalsData: Data? = nil
    var linkedFocusSessionID: UUID? = nil

    init(
        id: UUID = UUID(),
        taskID: UUID? = nil,
        taskNameSnapshot: String,
        colorSnapshotRGBA: RGBAColor = .defaultFocusBlue,
        startedAt: Date,
        endedAt: Date,
        durationSeconds: Int,
        notes: String = "",
        pauseIntervals: [PauseInterval] = []
    ) {
        self.id = id
        self.taskID = taskID
        self.taskNameSnapshot = taskNameSnapshot
        self.colorSnapshotData = JSONCodec.encode(colorSnapshotRGBA)
        self.phaseRawValue = "focus"
        self.startedAt = startedAt
        self.endedAt = max(startedAt, endedAt)
        self.durationSeconds = max(0, durationSeconds)
        self.wasEndedEarly = false
        self.wasSkipped = false
        self.notes = notes
        let significantPauses = pauseIntervals.significant
        self.pauseIntervalsData = significantPauses.isEmpty ? nil : JSONCodec.encode(significantPauses)
        self.linkedFocusSessionID = nil
    }

    var isLegacyRest: Bool {
        phaseRawValue == "shortRest" || phaseRawValue == "longRest"
    }

    var colorSnapshotRGBA: RGBAColor {
        get {
            guard let data = colorSnapshotData,
                  let decoded = JSONCodec.decode(RGBAColor.self, from: data) else {
                return .defaultFocusBlue
            }
            return decoded
        }
        set {
            colorSnapshotData = JSONCodec.encode(newValue)
        }
    }

    var pauseIntervals: [PauseInterval] {
        get {
            guard let data = pauseIntervalsData else { return [] }
            return JSONCodec.decode([PauseInterval].self, from: data) ?? []
        }
        set {
            let significantPauses = newValue.significant
            pauseIntervalsData = significantPauses.isEmpty ? nil : JSONCodec.encode(significantPauses)
        }
    }

    var record: FocusSessionRecord {
        FocusSessionRecord(
            id: id,
            taskID: taskID,
            taskNameSnapshot: taskNameSnapshot,
            colorSnapshotRGBA: colorSnapshotRGBA,
            startedAt: startedAt,
            endedAt: endedAt,
            durationSeconds: durationSeconds,
            notes: notes,
            pauseIntervals: pauseIntervals,
            isLegacyRest: isLegacyRest
        )
    }
}
