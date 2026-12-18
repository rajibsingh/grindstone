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
