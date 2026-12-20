import Foundation
import SwiftData
import SwiftUI

/// Immutable, value-type representation of a recorded tracked session for the Planner, Reports, and testing.
struct FocusSessionRecord: Identifiable, Equatable, Hashable, Sendable {
    let id: UUID
    let activityID: UUID?
    let activityNameSnapshot: String
    let areaNameSnapshot: String?
    let colorSnapshotRGBA: RGBAColor
    let startedAt: Date
    let endedAt: Date
    let durationSeconds: Int
    let notes: String
    let pauseIntervals: [PauseInterval]
    let isLegacyRest: Bool

    init(
        id: UUID = UUID(),
        activityID: UUID? = nil,
        activityNameSnapshot: String,
        areaNameSnapshot: String? = nil,
        colorSnapshotRGBA: RGBAColor = .defaultFocusBlue,
        startedAt: Date,
        endedAt: Date,
        durationSeconds: Int,
        notes: String = "",
        pauseIntervals: [PauseInterval] = [],
        isLegacyRest: Bool = false
    ) {
        self.id = id
        self.activityID = activityID
        self.activityNameSnapshot = activityNameSnapshot
        self.areaNameSnapshot = areaNameSnapshot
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

    /// Dynamically reflects the associated Activity's current color if the activity still exists,
    /// falling back to the saved color snapshot if the activity was deleted.
    func resolvedColorRGBA(activitiesByID: [UUID: ActivityDescriptor]) -> RGBAColor {
        if let activityID, let activity = activitiesByID[activityID] {
            return activity.colorRGBA
        }
        return colorSnapshotRGBA
    }

    func resolvedColor(activitiesByID: [UUID: ActivityDescriptor]) -> Color {
        resolvedColorRGBA(activitiesByID: activitiesByID).color
    }

    /// Dynamically reflects the associated Activity's current Area name if the activity still exists,
    /// falling back to the saved area snapshot if the activity was deleted.
    func resolvedAreaName(activitiesByID: [UUID: ActivityDescriptor]) -> String? {
        if let activityID, let activity = activitiesByID[activityID] {
            return activity.areaName
        }
        return areaNameSnapshot
    }
}

/// Persisted tracked work session.
/// Persisted column names `taskID` / `taskNameSnapshot` are retained on the SwiftData `@Model`
/// for zero-loss lightweight compatibility with existing stores, while exposing `activityID` and
/// `activityNameSnapshot` to the rest of the codebase.
@Model
final class FocusSession {
    var id: UUID
    var taskID: UUID? = nil
    var taskNameSnapshot: String
    var areaNameSnapshot: String? = nil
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
        activityID: UUID? = nil,
        activityNameSnapshot: String,
        areaNameSnapshot: String? = nil,
        colorSnapshotRGBA: RGBAColor = .defaultFocusBlue,
        startedAt: Date,
        endedAt: Date,
        durationSeconds: Int,
        notes: String = "",
        pauseIntervals: [PauseInterval] = []
    ) {
        self.id = id
        self.taskID = activityID
        self.taskNameSnapshot = activityNameSnapshot
        self.areaNameSnapshot = areaNameSnapshot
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

    var activityID: UUID? {
        get { taskID }
        set { taskID = newValue }
    }

    var activityNameSnapshot: String {
        get { taskNameSnapshot }
        set { taskNameSnapshot = newValue }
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
            activityID: activityID,
            activityNameSnapshot: activityNameSnapshot,
            areaNameSnapshot: areaNameSnapshot,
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
