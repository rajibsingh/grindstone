import Foundation

protocol TimerSnapshotStoring: Sendable {
    func save(_ snapshot: TimerSnapshot)
    func load() -> TimerSnapshot?
    func clear()
}

final class UserDefaultsTimerSnapshotStore: TimerSnapshotStoring, @unchecked Sendable {
    private let defaults: UserDefaults
    private let key = "grindstone.timer.snapshot.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func save(_ snapshot: TimerSnapshot) {
        guard let data = JSONCodec.encode(snapshot) else { return }
        defaults.set(data, forKey: key)
    }

    func load() -> TimerSnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return JSONCodec.decode(TimerSnapshot.self, from: data)
    }

    func clear() {
        defaults.removeObject(forKey: key)
    }
}
