import Foundation

/// Shared date/time formatting, calendar range helpers, and reusable JSON coding helpers.
/// Eliminates repeated `DateFormatter`, `JSONEncoder`, and `JSONDecoder` allocations across views and models.
@MainActor
enum TimeFormatters {
    static let shortTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    static let fullDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .full
        formatter.timeStyle = .none
        return formatter
    }()

    static let dayHeader: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d"
        return formatter
    }()

    static let monthYear: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "LLLL yyyy"
        return formatter
    }()

    static func timeRange(from start: Date, to end: Date) -> String {
        let s = shortTime.string(from: start)
        let e = shortTime.string(from: end)
        return s == e ? s : "\(s) – \(e)"
    }

    static func compactRangeWithMinutes(from start: Date, to end: Date) -> String {
        let mins = max(1, Int((end.timeIntervalSince(start) / 60).rounded()))
        return "\(timeRange(from: start, to: end)) (\(mins)m)"
    }
}

extension Calendar {
    /// Returns `[startOfDay, startOfNextDay)` for `date`.
    func dayBounds(for date: Date) -> TimeRange {
        let start = startOfDay(for: date)
        let end = self.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        return TimeRange(start: start, end: end)
    }

    /// Returns `[startOfMonth, startOfNextMonth)` for the month containing `date`.
    func monthBounds(containing date: Date) -> TimeRange? {
        let components = dateComponents([.year, .month], from: date)
        guard
            let start = self.date(from: components),
            let end = self.date(byAdding: .month, value: 1, to: start)
        else {
            return nil
        }
        return TimeRange(start: start, end: end)
    }
}

/// Lightweight thread-safe helper avoiding ad-hoc encoder/decoder boilerplate across models and stores.
enum JSONCodec {
    static func encode<T: Encodable>(_ value: T) -> Data? {
        try? JSONEncoder().encode(value)
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) -> T? {
        try? JSONDecoder().decode(type, from: data)
    }
}
