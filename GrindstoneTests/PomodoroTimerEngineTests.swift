import Foundation
import Testing
@testable import Grindstone

private final class InMemorySnapshotStore: TimerSnapshotStoring, @unchecked Sendable {
    var snapshot: TimerSnapshot?

    func save(_ snapshot: TimerSnapshot) {
        self.snapshot = snapshot
    }

    func load() -> TimerSnapshot? {
        snapshot
    }

    func clear() {
        snapshot = nil
    }
}

@MainActor
@Suite("PomodoroTimerEngine")
struct PomodoroTimerEngineTests {
    @Test("Counts up smoothly from 00:00 into H:MM:SS and transitions Start -> Pause -> Resume -> Start")
    func countsUpAndTransitionsControlLabels() {
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let engine = PomodoroTimerEngine(
            snapshotStore: InMemorySnapshotStore(),
            nowProvider: { now }
        )
        let activity = ActivityDescriptor(id: UUID(), name: "Coding", colorRGBA: .defaultFocusBlue)
        engine.bootstrap(with: [activity])

        #expect(!engine.isRunning)
        #expect(!engine.hasActiveSession)
        #expect(engine.formattedElapsedTime == "00:00")
        #expect(engine.primaryControlTitle == "Start")
        #expect(engine.statusTitle == "Ready")

        engine.play()
        #expect(engine.isRunning)
        #expect(engine.primaryControlTitle == "Pause")
        #expect(engine.statusTitle == "Tracking")

        now = now.addingTimeInterval(305) // 5m 05s
        engine.tick()
        #expect(engine.formattedElapsedTime == "05:05")

        engine.pause()
        #expect(!engine.isRunning)
        #expect(engine.primaryControlTitle == "Resume")
        #expect(engine.statusTitle == "Paused")

        now = now.addingTimeInterval(120) // 2 minutes pass while paused
        #expect(engine.formattedElapsedTime == "05:05")

        engine.play()
        now = now.addingTimeInterval(3600) // +1 hour -> 1:05:05
        engine.tick()
        #expect(engine.formattedElapsedTime == "1:05:05")

        engine.discardSession()
        #expect(engine.formattedElapsedTime == "00:00")
        #expect(engine.primaryControlTitle == "Start")
        #expect(!engine.hasActiveSession)
    }

    @Test("Discard resets elapsed time and pauses without logging, while preserving draft note")
    func discardClearsElapsedWithoutLogging() {
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let engine = PomodoroTimerEngine(
            snapshotStore: InMemorySnapshotStore(),
            nowProvider: { now }
        )

        var recorded: [CompletedSessionPayload] = []
        engine.onRecordSession = { recorded.append($0) }

        let activity = ActivityDescriptor(id: UUID(), name: "Writing")
        engine.bootstrap(with: [activity])
        engine.sessionNotes = "Drafting outline"
        engine.play()

        now = now.addingTimeInterval(400)
        engine.tick()
        engine.discardSession()

        #expect(!engine.isRunning)
        #expect(engine.elapsedSeconds == 0)
        #expect(engine.sessionNotes == "Drafting outline")
        #expect(recorded.isEmpty)
    }

    @Test("Stop & Log ignores accidental starts under 1 minute and logs sessions >= 1 minute")
    func stopAndLogEnforcesOneMinuteMinimum() {
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let engine = PomodoroTimerEngine(
            snapshotStore: InMemorySnapshotStore(),
            nowProvider: { now }
        )

        var recorded: [CompletedSessionPayload] = []
        engine.onRecordSession = { recorded.append($0) }

        let activity = ActivityDescriptor(id: UUID(), name: "Design", colorRGBA: RGBAColor.activityPalette[2])
        engine.bootstrap(with: [activity])

        // 45 seconds -> ignored
        engine.play()
        now = now.addingTimeInterval(45)
        let loggedShort = engine.stopAndLog()
        #expect(!loggedShort)
        #expect(recorded.isEmpty)
        #expect(!engine.hasActiveSession)

        // 10 minutes -> logged with activityID, color snapshot, and trimmed notes
        engine.sessionNotes = "  Finished wireframes  "
        engine.play()
        now = now.addingTimeInterval(600)
        let loggedLong = engine.stopAndLog()
        #expect(loggedLong)
        #expect(recorded.count == 1)
        #expect(recorded[0].activityID == activity.id)
        #expect(recorded[0].activityNameSnapshot == "Design")
        #expect(recorded[0].colorSnapshotRGBA == activity.colorRGBA)
        #expect(recorded[0].durationSeconds == 600)
        #expect(recorded[0].notes == "Finished wireframes")
        #expect(engine.sessionNotes.isEmpty)
        #expect(engine.elapsedSeconds == 0)
    }

    @Test("Stop & Log with cap date ends cleanly at scheduled block boundary")
    func stopAndLogCappedAtScheduledBlockStart() {
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let start = now
        let scheduledBlockStart = start.addingTimeInterval(600) // 10 min after start
        let engine = PomodoroTimerEngine(
            snapshotStore: InMemorySnapshotStore(),
            nowProvider: { now }
        )

        var recorded: [CompletedSessionPayload] = []
        engine.onRecordSession = { recorded.append($0) }

        let activity = ActivityDescriptor(id: UUID(), name: "Engineering")
        engine.bootstrap(with: [activity])
        engine.play()

        // User answers collision prompt 20s after scheduledBlockStart
        now = scheduledBlockStart.addingTimeInterval(20)
        engine.tick()
        let logged = engine.stopAndLog(cappedAt: scheduledBlockStart)

        #expect(logged)
        #expect(recorded.count == 1)
        #expect(recorded[0].startedAt == start)
        #expect(recorded[0].endedAt == scheduledBlockStart)
        #expect(recorded[0].durationSeconds == 600)
    }

    @Test("Switching activities logs active session >= 1 min and loads new activity paused without auto-start")
    func switchActivityLogsElapsedAndWaitsPaused() {
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let engine = PomodoroTimerEngine(
            snapshotStore: InMemorySnapshotStore(),
            nowProvider: { now }
        )

        var recorded: [CompletedSessionPayload] = []
        engine.onRecordSession = { recorded.append($0) }

        let activityA = ActivityDescriptor(id: UUID(), name: "Activity A", colorRGBA: RGBAColor.activityPalette[0])
        let activityB = ActivityDescriptor(id: UUID(), name: "Activity B", colorRGBA: RGBAColor.activityPalette[1])
        engine.bootstrap(with: [activityA, activityB])

        engine.sessionNotes = "Refactored auth"
        engine.play()
        now = now.addingTimeInterval(420) // 7 min
        engine.selectActivity(activityB)

        #expect(recorded.count == 1)
        #expect(recorded[0].activityID == activityA.id)
        #expect(recorded[0].durationSeconds == 420)
        #expect(recorded[0].notes == "Refactored auth")

        #expect(engine.selectedActivity?.id == activityB.id)
        #expect(!engine.isRunning)
        #expect(!engine.hasActiveSession)
        #expect(engine.elapsedSeconds == 0)
        #expect(engine.sessionNotes.isEmpty)
    }

    @Test("Mid-session pauses record PauseIntervals and appear in liveBlock")
    func midSessionPausesRecordedAndShownInLiveBlock() {
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let start = now
        let engine = PomodoroTimerEngine(
            snapshotStore: InMemorySnapshotStore(),
            nowProvider: { now }
        )

        var recorded: [CompletedSessionPayload] = []
        engine.onRecordSession = { recorded.append($0) }

        let activity = ActivityDescriptor(id: UUID(), name: "Writing")
        engine.bootstrap(with: [activity])
        engine.play()

        // Track 4 min, pause 3 min, resume and track 6 min.
        now = now.addingTimeInterval(4 * 60)
        engine.tick()
        engine.pause()
        let pauseStart = now

        now = now.addingTimeInterval(3 * 60)
        let pausedLive = engine.liveBlock(at: now)
        #expect(pausedLive?.isPaused == true)
        #expect(pausedLive?.startedAt == start)
        #expect(pausedLive?.currentEnd == now)
        #expect(pausedLive?.pauseIntervals == [PauseInterval(startedAt: pauseStart, endedAt: now)])

        engine.play()
        now = now.addingTimeInterval(6 * 60)
        engine.stopAndLog()

        #expect(recorded.count == 1)
        #expect(recorded[0].durationSeconds == 10 * 60)
        #expect(recorded[0].pauseIntervals == [PauseInterval(startedAt: pauseStart, endedAt: pauseStart.addingTimeInterval(3 * 60))])
    }

    @Test("Pauses under 1 minute are dropped from liveBlock and recorded sessions")
    func subMinutePausesAreDropped() {
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let engine = PomodoroTimerEngine(
            snapshotStore: InMemorySnapshotStore(),
            nowProvider: { now }
        )

        var recorded: [CompletedSessionPayload] = []
        engine.onRecordSession = { recorded.append($0) }

        let activity = ActivityDescriptor(id: UUID(), name: "Coding")
        engine.bootstrap(with: [activity])
        engine.play()

        // Track 2 min, pause 45s (< 1 min), resume, track 2 min, stop
        now = now.addingTimeInterval(120)
        engine.tick()
        engine.pause()

        now = now.addingTimeInterval(45)
        let shortPausedLive = engine.liveBlock(at: now)
        #expect(shortPausedLive?.pauseIntervals.isEmpty == true)

        engine.play()
        now = now.addingTimeInterval(120)
        engine.stopAndLog()

        #expect(recorded.count == 1)
        #expect(recorded[0].pauseIntervals.isEmpty)
    }

    @Test("Quit mid-session persists elapsed time, notes, and pause state and restores paused on relaunch")
    func quitAndRelaunchRestoresPausedCountUpState() {
        let snapshotStore = InMemorySnapshotStore()
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let activity = ActivityDescriptor(id: UUID(), name: "Deep Work")

        let engine1 = PomodoroTimerEngine(snapshotStore: snapshotStore, nowProvider: { now })
        engine1.bootstrap(with: [activity])
        engine1.sessionNotes = "Halfway through API tests"
        engine1.play()
        now = now.addingTimeInterval(330) // 5m 30s
        engine1.handleAppWillTerminate()

        #expect(!engine1.isRunning)
        #expect(snapshotStore.snapshot != nil)

        // Relaunch 1 hour later
        now = now.addingTimeInterval(3600)
        let engine2 = PomodoroTimerEngine(snapshotStore: snapshotStore, nowProvider: { now })
        engine2.bootstrap(with: [activity])

        #expect(!engine2.isRunning)
        #expect(engine2.hasActiveSession)
        #expect(engine2.selectedActivity?.id == activity.id)
        #expect(engine2.sessionNotes == "Halfway through API tests")
        #expect(engine2.primaryControlTitle == "Resume")
        #expect(abs(engine2.elapsedSeconds - 330) < 0.01)
    }
}
