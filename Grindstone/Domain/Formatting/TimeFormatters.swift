import Foundation

/// Thread-safe cache for `DateFormatter` instances keyed by format/style, locale, and timezone.
/// Eliminates expensive per-render and per-export ICU `DateFormatter` allocations.
final class DateFormatterCache: @unchecked Sendable {
    static let shared = DateFormatterCache()

    private struct FormatKey: Hashable {
        let spec: String
        let localeID: String
        let timeZoneID: String
        let calendarID: Calendar.Identifier
    }

    private let lock = NSLock()
    private var formatters: [FormatKey: DateFormatter] = [:]

    func formatter(
        dateFormat: String,
        calendar: Calendar = .current,
        locale: Locale = .current,
        timeZone: TimeZone? = nil
    ) -> DateFormatter {
        let tz = timeZone ?? calendar.timeZone
        let key = FormatKey(
            spec: "fmt:\(dateFormat)",
            localeID: locale.identifier,
            timeZoneID: tz.identifier,
            calendarID: calendar.identifier
        )
        return cached(for: key) {
            let f = DateFormatter()
            f.calendar = calendar
            f.locale = locale
            f.timeZone = tz
            f.dateFormat = dateFormat
            return f
        }
    }

    func formatter(
        dateStyle: DateFormatter.Style,
        timeStyle: DateFormatter.Style,
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) -> DateFormatter {
        let key = FormatKey(
            spec: "style:\(dateStyle.rawValue):\(timeStyle.rawValue)",
            localeID: locale.identifier,
            timeZoneID: timeZone.identifier,
            calendarID: Calendar.current.identifier
        )
        return cached(for: key) {
            let f = DateFormatter()
            f.locale = locale
            f.timeZone = timeZone
            f.dateStyle = dateStyle
            f.timeStyle = timeStyle
            return f
        }
    }

    private func cached(for key: FormatKey, build: () -> DateFormatter) -> DateFormatter {
        lock.lock()
        defer { lock.unlock() }
        if let existing = formatters[key] {
            return existing
        }
        let created = build()
        formatters[key] = created
        return created
    }
}

/// Shared date/time formatting, calendar range helpers, and reusable JSON coding helpers.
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

    static let shortMonthDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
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

extension Date {
    /// Returns a date combining the year/month/day of `dayStart` with the hour/minute of `self` (seconds zeroed).
    func normalizedToDay(_ dayStart: Date, calendar: Calendar = .current) -> Date {
        let timeComps = calendar.dateComponents([.hour, .minute], from: self)
        let dayComps = calendar.dateComponents([.year, .month, .day], from: dayStart)
        var merged = DateComponents()
        merged.year = dayComps.year
        merged.month = dayComps.month
        merged.day = dayComps.day
        merged.hour = timeComps.hour
        merged.minute = timeComps.minute
        merged.second = 0
        return calendar.date(from: merged) ?? self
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

/// Thread-safe reusable JSON encoder/decoder avoiding repeated allocations across models and stores.
enum JSONCodec {
    private final class LockedBox: @unchecked Sendable {
        let lock = NSLock()
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
    }

    private static let box = LockedBox()

    static func encode<T: Encodable>(_ value: T) -> Data? {
        box.lock.lock()
        defer { box.lock.unlock() }
        return try? box.encoder.encode(value)
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) -> T? {
        box.lock.lock()
        defer { box.lock.unlock() }
        return try? box.decoder.decode(type, from: data)
    }
}
