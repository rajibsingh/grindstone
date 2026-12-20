import Foundation

/// Pure coordinate-conversion constants and helpers for the 24-hour Planner timeline.
enum PlannerTimelineMetrics {
    static let hourHeight: CGFloat = 72
    static let totalHeight: CGFloat = hourHeight * 24
    static let gutterWidth: CGFloat = 56

    static func yPosition(for date: Date, dayStart: Date) -> CGFloat {
        let elapsed = date.timeIntervalSince(dayStart)
        let clamped = min(24 * 3600, max(0, elapsed))
        return CGFloat(clamped / 3600) * hourHeight
    }

    static func date(forY y: CGFloat, dayStart: Date) -> Date {
        let clampedY = min(totalHeight, max(0, y))
        let seconds = TimeInterval(clampedY / hourHeight) * 3600
        return dayStart.addingTimeInterval(seconds)
    }

    static func seconds(forDeltaY deltaY: CGFloat) -> TimeInterval {
        TimeInterval(deltaY / hourHeight) * 3600
    }

    static func height(forDuration duration: TimeInterval, minimum: CGFloat = 8) -> CGFloat {
        max(minimum, CGFloat(duration / 3600) * hourHeight)
    }

    static func hourLabel(for hour: Int) -> String {
        switch hour {
        case 0, 24: return "12 AM"
        case 12: return "12 PM"
        case 1..<12: return "\(hour) AM"
        default: return "\(hour - 12) PM"
        }
    }
}

struct PlannerDayHeaderLabels: Equatable, Sendable {
    let eyebrow: String
    let title: String
}

/// Pure day-header labeling and stepping helpers for the Planner back/forth day pager.
/// Uses `DateFormatterCache` to avoid per-render `DateFormatter` allocations.
enum PlannerDayHeader {
    static func labels(
        for day: Date,
        relativeTo today: Date,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> PlannerDayHeaderLabels {
        let dayStart = calendar.startOfDay(for: day)
        let todayStart = calendar.startOfDay(for: today)
        let deltaDays = calendar.dateComponents([.day], from: todayStart, to: dayStart).day ?? 0
        let sameYear = calendar.component(.year, from: dayStart) == calendar.component(.year, from: todayStart)

        let eyebrowText: String
        switch deltaDays {
        case 0: eyebrowText = "TODAY"
        case -1: eyebrowText = "YESTERDAY"
        case 1: eyebrowText = "TOMORROW"
        default:
            let weekdayFmt = DateFormatterCache.shared.formatter(
                dateFormat: "EEEE",
                calendar: calendar,
                locale: locale
            )
            eyebrowText = weekdayFmt.string(from: dayStart).uppercased(with: locale)
        }

        let titleFormat: String
        if abs(deltaDays) <= 1 {
            titleFormat = sameYear ? "EEEE, MMM d" : "EEEE, MMM d, yyyy"
        } else {
            titleFormat = sameYear ? "MMM d" : "MMM d, yyyy"
        }
        let titleFmt = DateFormatterCache.shared.formatter(
            dateFormat: titleFormat,
            calendar: calendar,
            locale: locale
        )

        return PlannerDayHeaderLabels(
            eyebrow: eyebrowText,
            title: titleFmt.string(from: dayStart)
        )
    }

    static func eyebrow(
        for day: Date,
        relativeTo today: Date,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String {
        labels(for: day, relativeTo: today, calendar: calendar, locale: locale).eyebrow
    }

    static func title(
        for day: Date,
        relativeTo today: Date,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String {
        labels(for: day, relativeTo: today, calendar: calendar, locale: locale).title
    }

    static func shiftedDay(from day: Date, byDays delta: Int, calendar: Calendar = .current) -> Date {
        let base = calendar.startOfDay(for: day)
        return calendar.date(byAdding: .day, value: delta, to: base) ?? base
    }
}
