import Foundation
import SwiftData

/// Day of week matching `Calendar.component(.weekday, from:)` (`1 = Sunday ... 7 = Saturday`).
enum Weekday: Int, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case sunday = 1
    case monday = 2
    case tuesday = 3
    case wednesday = 4
    case thursday = 5
    case friday = 6
    case saturday = 7

    var id: Int { rawValue }

    /// Standard Monday-first ordering for UI weekday pickers and summaries.
    static let mondayFirstOrder: [Weekday] = [
        .monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday
    ]

    var singleLetterLabel: String {
        switch self {
        case .sunday: return "S"
        case .monday: return "M"
        case .tuesday: return "T"
        case .wednesday: return "W"
        case .thursday: return "T"
        case .friday: return "F"
        case .saturday: return "S"
        }
    }

    var shortName: String {
        switch self {
        case .sunday: return "Sun"
        case .monday: return "Mon"
        case .tuesday: return "Tue"
        case .wednesday: return "Wed"
        case .thursday: return "Thu"
        case .friday: return "Fri"
        case .saturday: return "Sat"
        }
    }

    static func from(date: Date, calendar: Calendar = .current) -> Weekday {
        let value = calendar.component(.weekday, from: date)
        return Weekday(rawValue: value) ?? .monday
    }
}

/// Recurrence cadence for recurring tasks: daily or weekly on selected weekdays.
enum TaskRecurrence: Equatable, Hashable, Codable, Sendable {
    case daily
    case weekly(Set<Weekday>)

    func matches(day: Date, calendar: Calendar = .current) -> Bool {
        switch self {
        case .daily:
            return true
        case .weekly(let weekdays):
            guard !weekdays.isEmpty else { return false }
            return weekdays.contains(Weekday.from(date: day, calendar: calendar))
        }
    }

    /// Returns the most recent scheduled day on or before `day` (and on or after `startDay`), if any.
    func mostRecentOccurrence(
        onOrBefore day: Date,
        notBefore startDay: Date,
        calendar: Calendar = .current
    ) -> Date? {
        let normalizedDay = calendar.startOfDay(for: day)
        let normalizedStart = calendar.startOfDay(for: startDay)
        guard normalizedDay >= normalizedStart else { return nil }

        switch self {
        case .daily:
            return normalizedDay
        case .weekly(let weekdays):
            guard !weekdays.isEmpty else { return nil }
            for offset in 0..<7 {
                guard let candidate = calendar.date(byAdding: .day, value: -offset, to: normalizedDay) else {
                    break
                }
                let normalizedCandidate = calendar.startOfDay(for: candidate)
                if normalizedCandidate < normalizedStart {
                    break
                }
                if weekdays.contains(Weekday.from(date: normalizedCandidate, calendar: calendar)) {
                    return normalizedCandidate
                }
            }
            return nil
        }
    }

    var summaryText: String {
        switch self {
        case .daily:
            return "Daily"
        case .weekly(let weekdays):
            let ordered = Weekday.mondayFirstOrder.filter { weekdays.contains($0) }
            if ordered.count == 7 {
                return "Daily"
            }
            if ordered.isEmpty {
                return "Weekly"
            }
            return ordered.map(\.shortName).joined(separator: ", ")
        }
    }
}

/// Immutable value-type projection of a Task for domain logic, UI, and unit tests.
struct TaskItemRecord: Identifiable, Equatable, Hashable, Sendable {
    static let defaultDurationMinutes = 30
    static let minimumDurationMinutes = 5
    static let maximumDurationMinutes = 480
    static let durationStepMinutes = 5

    let id: UUID
    let name: String
    let details: String
    let areaID: UUID
    let dueDate: Date?
    let isRecurring: Bool
    let recurrence: TaskRecurrence?
    let recurrenceStartDate: Date
    let archivedOnDay: Date?
    let isCompleted: Bool
    let durationMinutes: Int
    let linkedManualBlockID: UUID?
    let linkedScheduledDate: Date?
    let manualSortOrder: Int?
    let createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        details: String = "",
        areaID: UUID,
        dueDate: Date? = nil,
        isRecurring: Bool = false,
        recurrence: TaskRecurrence? = nil,
        recurrenceStartDate: Date = Calendar.current.startOfDay(for: Date()),
        archivedOnDay: Date? = nil,
        isCompleted: Bool = false,
        durationMinutes: Int = TaskItemRecord.defaultDurationMinutes,
        linkedManualBlockID: UUID? = nil,
        linkedScheduledDate: Date? = nil,
        manualSortOrder: Int? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.details = details
        self.areaID = areaID
        self.dueDate = isRecurring ? nil : dueDate
        self.isRecurring = isRecurring
        self.recurrence = isRecurring ? (recurrence ?? .daily) : nil
        self.recurrenceStartDate = recurrenceStartDate
        self.archivedOnDay = archivedOnDay
        self.isCompleted = isRecurring ? false : isCompleted
        self.durationMinutes = Self.normalizedDurationMinutes(durationMinutes)
        self.linkedManualBlockID = linkedManualBlockID
        self.linkedScheduledDate = linkedManualBlockID == nil ? nil : linkedScheduledDate
        self.manualSortOrder = manualSortOrder
        self.createdAt = createdAt
    }

    var durationInterval: TimeInterval {
        TimeInterval(durationMinutes * 60)
    }

    var formattedDuration: String {
        DurationFormatter.humanReadable(seconds: durationMinutes * 60)
    }

    static func normalizedDurationMinutes(_ raw: Int) -> Int {
        let clamped = min(maximumDurationMinutes, max(minimumDurationMinutes, raw))
        let snapped = Int((Double(clamped) / Double(durationStepMinutes)).rounded()) * durationStepMinutes
        return min(maximumDurationMinutes, max(minimumDurationMinutes, snapped))
    }
}

/// Persisted Task entity supporting both one-off (due-date) and recurring (daily/weekly) tasks.
@Model
final class TaskItem {
    var id: UUID
    var name: String
    var details: String = ""
    var areaID: UUID
    var dueDate: Date? = nil
    var isRecurring: Bool = false
    var recurrenceData: Data? = nil
    var recurrenceStartDate: Date
    var archivedOnDay: Date? = nil
    var isCompleted: Bool = false
    var durationMinutes: Int = 30
    var linkedManualBlockID: UUID? = nil
    var linkedScheduledDate: Date? = nil
    var manualSortOrder: Int? = nil
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        details: String = "",
        areaID: UUID,
        dueDate: Date? = nil,
        isRecurring: Bool = false,
        recurrence: TaskRecurrence? = nil,
        recurrenceStartDate: Date = Calendar.current.startOfDay(for: Date()),
        archivedOnDay: Date? = nil,
        isCompleted: Bool = false,
        durationMinutes: Int = TaskItemRecord.defaultDurationMinutes,
        linkedManualBlockID: UUID? = nil,
        linkedScheduledDate: Date? = nil,
        manualSortOrder: Int? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.details = details
        self.areaID = areaID
        self.dueDate = isRecurring ? nil : dueDate
        self.isRecurring = isRecurring
        self.recurrenceData = isRecurring ? JSONCodec.encode(recurrence ?? .daily) : nil
        self.recurrenceStartDate = recurrenceStartDate
        self.archivedOnDay = archivedOnDay
        self.isCompleted = isRecurring ? false : isCompleted
        self.durationMinutes = TaskItemRecord.normalizedDurationMinutes(durationMinutes)
        self.linkedManualBlockID = linkedManualBlockID
        self.linkedScheduledDate = linkedManualBlockID == nil ? nil : linkedScheduledDate
        self.manualSortOrder = manualSortOrder
        self.createdAt = createdAt
    }

    var recurrence: TaskRecurrence? {
        get {
            guard isRecurring else { return nil }
            guard let data = recurrenceData,
                  let decoded = JSONCodec.decode(TaskRecurrence.self, from: data) else {
                return .daily
            }
            return decoded
        }
        set {
            if isRecurring, let newValue {
                recurrenceData = JSONCodec.encode(newValue)
            } else {
                recurrenceData = nil
            }
        }
    }

    var record: TaskItemRecord {
        TaskItemRecord(
            id: id,
            name: name,
            details: details,
            areaID: areaID,
            dueDate: dueDate,
            isRecurring: isRecurring,
            recurrence: recurrence,
            recurrenceStartDate: recurrenceStartDate,
            archivedOnDay: archivedOnDay,
            isCompleted: isCompleted,
            durationMinutes: durationMinutes,
            linkedManualBlockID: linkedManualBlockID,
            linkedScheduledDate: linkedScheduledDate,
            manualSortOrder: manualSortOrder,
            createdAt: createdAt
        )
    }
}
