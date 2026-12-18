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
        taskID: UUID? = nil,
        taskNameSnapshot: String,
        colorSnapshotRGBA: RGBAColor = .defaultFocusBlue,
        startedAt: Date,
        endedAt: Date,
        durationSeconds: Int,
        notes: String = "",
        pauseIntervals: [PauseInterval] = []
    ) -> FocusSession {
        let session = FocusSession(
            id: id,
            taskID: taskID,
            taskNameSnapshot: taskNameSnapshot,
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
        taskID: UUID?,
        taskNameSnapshot: String,
        colorSnapshotRGBA: RGBAColor,
        notes: String
    ) {
        guard let session = session(byID: id) else { return }
        session.taskID = taskID
        session.taskNameSnapshot = taskNameSnapshot
        session.colorSnapshotRGBA = colorSnapshotRGBA
        session.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        saveContext()
    }

    /// Updates a recorded session's start/end bounds (from Planner edge resizing),
    /// clipping any pause intervals to the new range and recalculating active duration.
    func updateSessionTimeRange(id: UUID, startedAt: Date, endedAt: Date) {
        guard let session = session(byID: id), endedAt > startedAt else { return }
        let clippedPauses = session.pauseIntervals.clipped(from: startedAt, to: endedAt)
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
