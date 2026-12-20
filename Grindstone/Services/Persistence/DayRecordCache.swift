import Foundation

/// Small bounded in-memory cache (up to 2 days — e.g. Today + currently viewed past/future day)
/// so 1 Hz collision checks, Planner hover/drag redraws, and Report sheet toggles avoid repeated
/// SQLite queries and JSON decoding.
@MainActor
final class DayRecordCache {
    private struct Entry {
        let sessions: [FocusSessionRecord]
        let manualBlocks: [ManualTimeBlockRecord]
        var lastAccessTick: UInt64
    }

    private let sessionRepository: SessionRepository
    private let manualBlockRepository: ManualBlockRepository
    private let maxEntries: Int

    private var entries: [Date: Entry] = [:]
    private var accessCounter: UInt64 = 0

    init(
        sessionRepository: SessionRepository,
        manualBlockRepository: ManualBlockRepository,
        maxEntries: Int = 2
    ) {
        self.sessionRepository = sessionRepository
        self.manualBlockRepository = manualBlockRepository
        self.maxEntries = max(1, maxEntries)
    }

    func sessions(onDay date: Date, calendar: Calendar = .current) -> [FocusSessionRecord] {
        entry(forDay: date, calendar: calendar).sessions
    }

    func manualBlocks(onDay date: Date, calendar: Calendar = .current) -> [ManualTimeBlockRecord] {
        entry(forDay: date, calendar: calendar).manualBlocks
    }

    func invalidate() {
        entries.removeAll(keepingCapacity: true)
    }

    private func entry(forDay date: Date, calendar: Calendar) -> Entry {
        let key = calendar.startOfDay(for: date)
        accessCounter &+= 1

        if var existing = entries[key] {
            existing.lastAccessTick = accessCounter
            entries[key] = existing
            return existing
        }

        let sessions = sessionRepository.fetchSessions(onDay: key, calendar: calendar).map(\.record)
        let blocks = manualBlockRepository.fetchBlocks(onDay: key, calendar: calendar).map(\.record)
        let created = Entry(sessions: sessions, manualBlocks: blocks, lastAccessTick: accessCounter)

        if entries.count >= maxEntries,
           let oldestKey = entries.min(by: { $0.value.lastAccessTick < $1.value.lastAccessTick })?.key {
            entries.removeValue(forKey: oldestKey)
        }
        entries[key] = created
        return created
    }
}
