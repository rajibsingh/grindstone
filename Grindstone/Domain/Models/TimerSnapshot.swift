import Foundation

/// Serializable paused count-up timer state persisted across app quit and relaunch.
struct TimerSnapshot: Codable, Equatable, Sendable {
    let activityID: UUID
    let activeSessionID: UUID?
    let elapsedSeconds: TimeInterval
    let activeStartedAt: Date?
    let sessionNotes: String
    let pauseIntervals: [PauseInterval]
    let activePauseStartedAt: Date?
    let savedAt: Date

    init(
        activityID: UUID,
        activeSessionID: UUID? = nil,
        elapsedSeconds: TimeInterval,
        activeStartedAt: Date?,
        sessionNotes: String = "",
        pauseIntervals: [PauseInterval] = [],
        activePauseStartedAt: Date? = nil,
        savedAt: Date
    ) {
        self.activityID = activityID
        self.activeSessionID = activeSessionID
        self.elapsedSeconds = max(0, elapsedSeconds)
        self.activeStartedAt = activeStartedAt
        self.sessionNotes = sessionNotes
        self.pauseIntervals = pauseIntervals
        self.activePauseStartedAt = activePauseStartedAt
        self.savedAt = savedAt
    }

    private enum CodingKeys: String, CodingKey {
        case activityID
        case taskID // legacy fallback key
        case activeSessionID
        case elapsedSeconds
        case elapsedFocusSeconds // legacy fallback key
        case activeStartedAt
        case activeFocusStartedAt // legacy fallback key
        case sessionNotes
        case pauseIntervals
        case activePauseStartedAt
        case savedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let decodedActivityID = try container.decodeIfPresent(UUID.self, forKey: .activityID) {
            self.activityID = decodedActivityID
        } else {
            self.activityID = try container.decode(UUID.self, forKey: .taskID)
        }
        self.activeSessionID = try container.decodeIfPresent(UUID.self, forKey: .activeSessionID)
        let elapsed = try container.decodeIfPresent(TimeInterval.self, forKey: .elapsedSeconds)
            ?? container.decodeIfPresent(TimeInterval.self, forKey: .elapsedFocusSeconds)
            ?? 0
        self.elapsedSeconds = max(0, elapsed)
        self.activeStartedAt = try container.decodeIfPresent(Date.self, forKey: .activeStartedAt)
            ?? container.decodeIfPresent(Date.self, forKey: .activeFocusStartedAt)
        self.sessionNotes = try container.decodeIfPresent(String.self, forKey: .sessionNotes) ?? ""
        self.pauseIntervals = try container.decodeIfPresent([PauseInterval].self, forKey: .pauseIntervals) ?? []
        self.activePauseStartedAt = try container.decodeIfPresent(Date.self, forKey: .activePauseStartedAt)
        self.savedAt = try container.decode(Date.self, forKey: .savedAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(activityID, forKey: .activityID)
        try container.encodeIfPresent(activeSessionID, forKey: .activeSessionID)
        try container.encode(elapsedSeconds, forKey: .elapsedSeconds)
        try container.encodeIfPresent(activeStartedAt, forKey: .activeStartedAt)
        try container.encode(sessionNotes, forKey: .sessionNotes)
        try container.encode(pauseIntervals, forKey: .pauseIntervals)
        try container.encodeIfPresent(activePauseStartedAt, forKey: .activePauseStartedAt)
        try container.encode(savedAt, forKey: .savedAt)
    }
}
