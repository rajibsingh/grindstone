import SwiftUI

/// Compact Daily / Weekly recurrence schedule selector shared by Task creation and editing.
struct TaskRecurrencePickerView: View {
    @Binding var frequency: RecurrenceFrequency
    @Binding var selectedWeekdays: Set<Weekday>
    let accentColor: Color

    enum RecurrenceFrequency: String, CaseIterable, Identifiable {
        case daily = "Daily"
        case weekly = "Weekly"

        var id: String { rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Schedule", selection: $frequency) {
                ForEach(RecurrenceFrequency.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)

            if frequency == .weekly {
                HStack(spacing: 4) {
                    ForEach(Weekday.mondayFirstOrder) { day in
                        let isSelected = selectedWeekdays.contains(day)
                        Button {
                            toggleWeekday(day)
                        } label: {
                            Text(day.singleLetterLabel)
                                .font(.caption2.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(isSelected ? accentColor : Color.primary.opacity(0.06))
                                )
                                .foregroundStyle(isSelected ? Color.white : Color.secondary)
                        }
                        .buttonStyle(.plain)
                        .help(day.shortName)
                    }
                }
            }
        }
    }

    private func toggleWeekday(_ day: Weekday) {
        if selectedWeekdays.contains(day) {
            // Keep at least one weekday selected for weekly recurrence.
            if selectedWeekdays.count > 1 {
                selectedWeekdays.remove(day)
            }
        } else {
            selectedWeekdays.insert(day)
        }
    }

    static func buildRecurrence(
        frequency: RecurrenceFrequency,
        weekdays: Set<Weekday>,
        fallbackDay: Date = Date(),
        calendar: Calendar = .current
    ) -> TaskRecurrence {
        switch frequency {
        case .daily:
            return .daily
        case .weekly:
            let effective = weekdays.isEmpty ? [Weekday.from(date: fallbackDay, calendar: calendar)] : weekdays
            return .weekly(effective)
        }
    }
}
