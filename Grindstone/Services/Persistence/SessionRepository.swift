import Foundation
import SwiftData

@MainActor
final class SessionRepository {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    @discardableResult
    func record(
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
    ) -> FocusSession {
        let session = FocusSession(
            id: id,
            activityID: activityID,
            activityNameSnapshot: activityNameSnapshot,
            areaNameSnapshot: areaNameSnapshot,
            colorSnapshotRGBA: colorSnapshotRGBA,
            startedAt: startedAt,
            endedAt: endedAt,
            durationSeconds: max(0, durationSeconds),
            notes: notes,
            pauseIntervals: pauseIntervals
        )
        modelContext.insert(session)
        saveContext()
        return session
    }

    func fetchSessions(from startDate: Date, to endDate: Date) -> [FocusSession] {
        let predicate = #Predicate<FocusSession> { session in
            session.startedAt >= startDate && session.startedAt < endDate
        }
        let descriptor = FetchDescriptor<FocusSession>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.startedAt, order: .forward)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    func fetchSessions(onDay date: Date, calendar: Calendar = .current) -> [FocusSession] {
        let bounds = calendar.dayBounds(for: date)
        return fetchSessions(from: bounds.start, to: bounds.end)
    }

    func fetchSessions(inMonthContaining date: Date, calendar: Calendar = .current) -> [FocusSession] {
        guard let bounds = calendar.monthBounds(containing: date) else { return [] }
        return fetchSessions(from: bounds.start, to: bounds.end)
    }

    func session(byID id: UUID) -> FocusSession? {
        let predicate = #Predicate<FocusSession> { $0.id == id }
        var descriptor = FetchDescriptor<FocusSession>(predicate: predicate)
        descriptor.fetchLimit = 1
        return (try? modelContext.fetch(descriptor))?.first
    }

    func updateSession(
        id: UUID,
        activityID: UUID?,
        activityNameSnapshot: String,
        areaNameSnapshot: String? = nil,
        colorSnapshotRGBA: RGBAColor,
        notes: String
    ) {
        guard let session = session(byID: id) else { return }
        session.activityID = activityID
        session.activityNameSnapshot = activityNameSnapshot
        if let areaNameSnapshot {
            session.areaNameSnapshot = areaNameSnapshot
        }
        session.colorSnapshotRGBA = colorSnapshotRGBA
        session.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        saveContext()
    }

    /// Updates a recorded session's start/end bounds (from Planner edge resizing, drag-moving,
    /// or explicit start/end time edits), shifting or clipping any pause intervals and recalculating active duration.
    func updateSessionTimeRange(
        id: UUID,
        startedAt: Date,
        endedAt: Date,
        shiftPauses: Bool = false
    ) {
        guard let session = session(byID: id), endedAt > startedAt else { return }
        let sourcePauses: [PauseInterval]
        if shiftPauses {
            let delta = startedAt.timeIntervalSince(session.startedAt)
            sourcePauses = session.pauseIntervals.map {
                PauseInterval(
                    startedAt: $0.startedAt.addingTimeInterval(delta),
                    endedAt: $0.endedAt.addingTimeInterval(delta)
                )
            }
        } else {
            sourcePauses = session.pauseIntervals
        }
        let clippedPauses = sourcePauses.clipped(from: startedAt, to: endedAt)
        let wallClock = max(0, Int(endedAt.timeIntervalSince(startedAt).rounded()))
        let paused = clippedPauses.reduce(0) { $0 + $1.durationSeconds }
        session.startedAt = startedAt
        session.endedAt = endedAt
        session.pauseIntervals = clippedPauses
        session.durationSeconds = max(60, wallClock - paused)
        saveContext()
    }

    func updateNotes(id: UUID, notes: String) {
        guard let session = session(byID: id) else { return }
        session.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        saveContext()
    }

    func delete(id: UUID) {
        guard let session = session(byID: id) else { return }
        modelContext.delete(session)
        saveContext()
    }

    private func saveContext() {
        try? modelContext.save()
    }
}
