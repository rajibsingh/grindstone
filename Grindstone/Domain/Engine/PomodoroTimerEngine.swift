import Foundation

struct CompletedSessionPayload: Equatable, Sendable {
    let id: UUID
    let activityID: UUID
    let activityNameSnapshot: String
    let areaNameSnapshot: String?
    let colorSnapshotRGBA: RGBAColor
    let startedAt: Date
    let endedAt: Date
    let durationSeconds: Int
    let notes: String
    let pauseIntervals: [PauseInterval]

    init(
        id: UUID = UUID(),
        activityID: UUID,
        activityNameSnapshot: String,
        areaNameSnapshot: String? = nil,
        colorSnapshotRGBA: RGBAColor,
        startedAt: Date,
        endedAt: Date,
        durationSeconds: Int,
        notes: String = "",
        pauseIntervals: [PauseInterval] = []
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
        self.pauseIntervals = pauseIntervals
    }
}

/// Snapshot of a currently active (running or mid-session paused) count-up timer block
/// that grows downward from `startedAt` to `now` on the Planner timeline.
struct LiveTimerBlock: Equatable, Sendable {
    let sessionID: UUID
    let activityID: UUID
    let activityName: String
    let colorRGBA: RGBAColor
    let startedAt: Date
    let currentEnd: Date
    let pauseIntervals: [PauseInterval]
    let isPaused: Bool
    let notes: String

    init(
        sessionID: UUID = UUID(),
        activityID: UUID,
        activityName: String,
        colorRGBA: RGBAColor,
        startedAt: Date,
        currentEnd: Date,
        pauseIntervals: [PauseInterval],
        isPaused: Bool,
        notes: String
    ) {
        self.sessionID = sessionID
        self.activityID = activityID
        self.activityName = activityName
        self.colorRGBA = colorRGBA
        self.startedAt = startedAt
        self.currentEnd = currentEnd
        self.pauseIntervals = pauseIntervals
        self.isPaused = isPaused
        self.notes = notes
    }
}

/// Drift-free count-up stopwatch engine.
/// Tracks Start / Pause / Resume / Stop & Log (ignoring accidental starts under 1 minute) / Discard.
@MainActor
@Observable
final class PomodoroTimerEngine {
    static let minimumLoggableSeconds: TimeInterval = 60

    enum RunState: Equatable {
        case paused
        case running(segmentStartedAt: Date)

        var isRunning: Bool {
            if case .running = self { return true }
            return false
        }
    }

    private(set) var selectedActivity: ActivityDescriptor?
    private(set) var runState: RunState = .paused
    private(set) var elapsedSeconds: TimeInterval = 0
    private(set) var activeSessionID: UUID?
    private(set) var activePeriodStartedAt: Date?
    private(set) var activePauseStartedAt: Date?
    private(set) var recordedPauseIntervals: [PauseInterval] = []

    /// Live editable note for the active session, saved when stopped & logged.
    var sessionNotes: String = ""

    @ObservationIgnored private var accumulatedBeforeCurrentSegment: TimeInterval = 0
    @ObservationIgnored private var tickTask: Task<Void, Never>?

    private let snapshotStore: TimerSnapshotStoring
    private let nowProvider: () -> Date

    var onRecordSession: ((CompletedSessionPayload) -> Void)?
    var onDiscardSession: ((UUID) -> Void)?
    var onTick: ((Date) -> Void)?

    init(
        snapshotStore: TimerSnapshotStoring,
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.snapshotStore = snapshotStore
        self.nowProvider = nowProvider
    }

    isolated deinit {
        tickTask?.cancel()
    }

    var isRunning: Bool {
        runState.isRunning
    }

    var hasActiveSession: Bool {
        activePeriodStartedAt != nil
    }

    var canLogCurrentSession: Bool {
        elapsedSeconds >= Self.minimumLoggableSeconds
    }

    var statusTitle: String {
        if isRunning {
            return "Tracking"
        }
        return hasActiveSession ? "Paused" : "Ready"
    }

    /// Primary transport button label: "Start" at 00:00, "Pause" while tracking, "Resume" when paused.
    var primaryControlTitle: String {
        if isRunning {
            return "Pause"
        }
        return hasActiveSession ? "Resume" : "Start"
    }

    /// Count-up elapsed display: `MM:SS` under 1 hour, `H:MM:SS` at 1 hour and above.
    var formattedElapsedTime: String {
        let total = max(0, Int(floor(elapsedSeconds)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    /// Returns the live growing block for the Planner timeline if a session has been started
    /// (running or paused mid-session). Returns `nil` when idle before Start.
    func liveBlock(at now: Date? = nil) -> LiveTimerBlock? {
        guard let activity = selectedActivity, let startedAt = activePeriodStartedAt else {
            return nil
        }

        let currentTime = now ?? nowProvider()
        let isPausedNow = !isRunning
        var pauses = recordedPauseIntervals.significant
        if isPausedNow, let pauseStart = activePauseStartedAt, currentTime > pauseStart {
            let activePause = PauseInterval(startedAt: pauseStart, endedAt: currentTime)
            if activePause.meetsMinimumDuration {
                pauses.append(activePause)
            }
        }

        return LiveTimerBlock(
            sessionID: activeSessionID ?? UUID(),
            activityID: activity.id,
            activityName: activity.name,
            colorRGBA: activity.colorRGBA,
            startedAt: startedAt,
            currentEnd: max(startedAt, currentTime),
            pauseIntervals: pauses,
            isPaused: isPausedNow,
            notes: trimmedSessionNotes
        )
    }

    // MARK: - Bootstrap & Activity Lifecycle

    func bootstrap(with activities: [ActivityDescriptor]) {
        if let snapshot = snapshotStore.load(),
           let matchedActivity = activities.first(where: { $0.id == snapshot.activityID }) {
            restore(snapshot: snapshot, activity: matchedActivity)
            return
        }

        if let first = activities.first {
            loadActivityFresh(first)
        } else {
            clearSelectedActivity()
        }
    }

    /// Switching activities stops & logs the current activity if elapsed >= 1 minute,
    /// then loads the newly selected activity paused at 00:00 (does NOT auto-start).
    func selectActivity(_ activity: ActivityDescriptor) {
        if selectedActivity?.id == activity.id {
            return
        }
        if hasActiveSession {
            stopAndLog()
        }
        loadActivityFresh(activity)
        persistSnapshot()
    }

    func handleActivityUpdated(_ updated: ActivityDescriptor) {
        guard selectedActivity?.id == updated.id else { return }
        selectedActivity = updated
    }

    func handleActivityDeleted(id: UUID, remainingActivities: [ActivityDescriptor]) {
        guard selectedActivity?.id == id else { return }
        stopTickLoop()
        if let replacement = remainingActivities.first {
            loadActivityFresh(replacement)
            persistSnapshot()
        } else {
            clearSelectedActivity()
            snapshotStore.clear()
        }
    }

    // MARK: - Transport Controls

    func togglePlayPause() {
        if isRunning {
            pause()
        } else {
            play()
        }
    }

    func play() {
        guard selectedActivity != nil else { return }
        guard !isRunning else { return }

        let now = nowProvider()
        if let pauseStart = activePauseStartedAt {
            let closedPause = PauseInterval(startedAt: pauseStart, endedAt: now)
            if closedPause.meetsMinimumDuration {
                recordedPauseIntervals.append(closedPause)
            }
            activePauseStartedAt = nil
        }

        if activePeriodStartedAt == nil {
            activePeriodStartedAt = now
            activeSessionID = activeSessionID ?? UUID()
        }

        accumulatedBeforeCurrentSegment = elapsedSeconds
        runState = .running(segmentStartedAt: now)
        startTickLoop()
        onTick?(now)
    }

    func pause() {
        guard isRunning else { return }
        let now = nowProvider()
        syncLiveElapsedIfRunning(at: now)
        stopTickLoop()
        runState = .paused
        if activePeriodStartedAt != nil {
            activePauseStartedAt = now
        }
        persistSnapshot()
    }

    /// Discards the current active session without logging, resetting to 00:00 while preserving draft notes.
    func discardSession() {
        guard selectedActivity != nil else { return }
        stopTickLoop()
        let discardedID = activeSessionID
        resetSessionState(clearNotes: false)
        if let discardedID {
            onDiscardSession?(discardedID)
        }
        persistSnapshot()
    }

    /// Ends the current session and writes it to the Planner & Reports if active elapsed duration >= 1 minute.
    /// Accidental starts under 1 minute are ignored without logging.
    /// Optionally caps `endedAt` (e.g., when stopping cleanly before a scheduled manual block).
    @discardableResult
    func stopAndLog(cappedAt capDate: Date? = nil) -> Bool {
        guard let activity = selectedActivity else { return false }
        let now = nowProvider()
        syncLiveElapsedIfRunning(at: now)
        stopTickLoop()

        let effectiveEnd = capDate.map { min(now, $0) } ?? now
        let startedAt = activePeriodStartedAt ?? effectiveEnd.addingTimeInterval(-elapsedSeconds)
        let sessionID = activeSessionID ?? UUID()
        let resolved = resolvedElapsedAndPauses(
            startedAt: startedAt,
            endedAt: effectiveEnd,
            wasCappedEarlier: capDate.map { $0 < now } ?? false
        )

        let didLog = resolved.elapsed >= Self.minimumLoggableSeconds && effectiveEnd > startedAt
        if didLog {
            let payload = CompletedSessionPayload(
                id: sessionID,
                activityID: activity.id,
                activityNameSnapshot: activity.name,
                areaNameSnapshot: activity.areaName,
                colorSnapshotRGBA: activity.colorRGBA,
                startedAt: startedAt,
                endedAt: effectiveEnd,
                durationSeconds: Int(resolved.elapsed.rounded()),
                notes: trimmedSessionNotes,
                pauseIntervals: resolved.pauses
            )
            onRecordSession?(payload)
        } else if let discardedID = activeSessionID {
            onDiscardSession?(discardedID)
        }

        resetSessionState(clearNotes: true)
        persistSnapshot()
        return didLog
    }

    // MARK: - System Lifecycle

    func handleSystemSleep() {
        pause()
    }

    func handleAppWillTerminate() {
        if isRunning {
            pause()
        } else {
            persistSnapshot()
        }
    }

    // MARK: - Deterministic Tick (Internal for Testing)

    func tick() {
        guard isRunning else { return }
        let now = nowProvider()
        syncLiveElapsedIfRunning(at: now)
        onTick?(now)
    }

    // MARK: - Snapshot Persistence

    func makeSnapshot() -> TimerSnapshot? {
        guard let activity = selectedActivity else { return nil }
        let now = nowProvider()
        let currentElapsed: TimeInterval
        if case .running(let segmentStartedAt) = runState {
            currentElapsed = accumulatedBeforeCurrentSegment + max(0, now.timeIntervalSince(segmentStartedAt))
        } else {
            currentElapsed = elapsedSeconds
        }
        return TimerSnapshot(
            activityID: activity.id,
            activeSessionID: activeSessionID,
            elapsedSeconds: currentElapsed,
            activeStartedAt: activePeriodStartedAt,
            sessionNotes: sessionNotes,
            pauseIntervals: recordedPauseIntervals,
            activePauseStartedAt: activePauseStartedAt,
            savedAt: now
        )
    }

    func persistSnapshot() {
        guard let snapshot = makeSnapshot() else { return }
        snapshotStore.save(snapshot)
    }

    // MARK: - Private Helpers

    private var trimmedSessionNotes: String {
        sessionNotes.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func resolvedElapsedAndPauses(
        startedAt: Date,
        endedAt: Date,
        wasCappedEarlier: Bool
    ) -> (elapsed: TimeInterval, pauses: [PauseInterval]) {
        var pauses = recordedPauseIntervals
        if let pauseStart = activePauseStartedAt, endedAt > pauseStart {
            pauses.append(PauseInterval(startedAt: pauseStart, endedAt: endedAt))
        }
        let clippedPauses = pauses.clipped(from: startedAt, to: endedAt)
        guard wasCappedEarlier else {
            return (elapsedSeconds, clippedPauses)
        }
        let wallClock = max(0, endedAt.timeIntervalSince(startedAt))
        let pausedTime = clippedPauses.reduce(0.0) { $0 + $1.endedAt.timeIntervalSince($1.startedAt) }
        return (max(0, wallClock - pausedTime), clippedPauses)
    }

    private func resetSessionState(clearNotes: Bool) {
        runState = .paused
        accumulatedBeforeCurrentSegment = 0
        elapsedSeconds = 0
        activeSessionID = nil
        activePeriodStartedAt = nil
        activePauseStartedAt = nil
        recordedPauseIntervals = []
        if clearNotes {
            sessionNotes = ""
        }
    }

    private func loadActivityFresh(_ activity: ActivityDescriptor) {
        selectedActivity = activity
        resetSessionState(clearNotes: true)
    }

    private func clearSelectedActivity() {
        selectedActivity = nil
        resetSessionState(clearNotes: true)
    }

    private func restore(snapshot: TimerSnapshot, activity: ActivityDescriptor) {
        selectedActivity = activity
        runState = .paused
        accumulatedBeforeCurrentSegment = snapshot.elapsedSeconds
        elapsedSeconds = snapshot.elapsedSeconds
        activePeriodStartedAt = snapshot.activeStartedAt
        activeSessionID = snapshot.activeStartedAt != nil ? (snapshot.activeSessionID ?? UUID()) : nil
        recordedPauseIntervals = snapshot.pauseIntervals.significant
        if snapshot.activeStartedAt != nil {
            activePauseStartedAt = snapshot.activePauseStartedAt ?? snapshot.savedAt
        } else {
            activePauseStartedAt = nil
        }
        sessionNotes = snapshot.sessionNotes
    }

    private func syncLiveElapsedIfRunning(at now: Date) {
        guard case .running(let segmentStartedAt) = runState else { return }
        elapsedSeconds = accumulatedBeforeCurrentSegment + max(0, now.timeIntervalSince(segmentStartedAt))
    }

    private func startTickLoop() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.isRunning else { break }
                // Align wakeups to 1-second elapsed boundaries (1 Hz) to minimize CPU usage.
                let fractional = self.elapsedSeconds.truncatingRemainder(dividingBy: 1.0)
                let delaySeconds = max(0.05, 1.0 - fractional)
                try? await Task.sleep(for: .seconds(delaySeconds))
                guard !Task.isCancelled else { break }
                self.tick()
            }
        }
    }

    private func stopTickLoop() {
        tickTask?.cancel()
        tickTask = nil
    }
}
