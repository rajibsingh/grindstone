import SwiftUI

/// Shared form fields (Activity picker, Start/End time pickers with overlap validation, and Session Notes)
/// reused by both `PomodoroSessionInspectorPopover` and `NewTrackedSessionSheet`.
struct TrackedSessionFormFields: View {
    let activities: [ActivityDescriptor]
    let fallbackActivityName: String?
    let dayStart: Date
    let dayEnd: Date
    let rangeValidation: Result<TimeRange, EditedRangeValidationError>
    let showDurationReadout: Bool
    let notesHeight: CGFloat

    @Binding var selectedActivityID: UUID?
    @Binding var draftStart: Date
    @Binding var draftEnd: Date
    @Binding var draftNotes: String

    private var pickerMaxDate: Date {
        max(dayStart, dayEnd.addingTimeInterval(-60))
    }

    private var validationErrorMessage: String? {
        if case .failure(let error) = rangeValidation {
            return error.message
        }
        return nil
    }

    private var groupedActivities: [(areaName: String, items: [ActivityDescriptor])] {
        let grouped = Dictionary(grouping: activities, by: \.areaName)
        return grouped.keys
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            .map { areaName in
                let sortedItems = (grouped[areaName] ?? []).sorted {
                    $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                }
                return (areaName: areaName, items: sortedItems)
            }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !activities.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Activity")
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)

                    Picker("Activity", selection: $selectedActivityID) {
                        if let fallbackActivityName, selectedActivityID == nil {
                            Text(fallbackActivityName).tag(UUID?.none)
                        }
                        ForEach(groupedActivities, id: \.areaName) { group in
                            Section(group.areaName) {
                                ForEach(group.items) { activity in
                                    Text(activity.name)
                                        .tag(UUID?.some(activity.id))
                                }
                            }
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: showDurationReadout ? 14 : 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Start")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundStyle(.secondary)
                        DatePicker(
                            "Start",
                            selection: $draftStart,
                            in: dayStart...pickerMaxDate,
                            displayedComponents: .hourAndMinute
                        )
                        .labelsHidden()
                        .datePickerStyle(.stepperField)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("End")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundStyle(.secondary)
                        DatePicker(
                            "End",
                            selection: $draftEnd,
                            in: dayStart...pickerMaxDate,
                            displayedComponents: .hourAndMinute
                        )
                        .labelsHidden()
                        .datePickerStyle(.stepperField)
                    }

                    if showDurationReadout {
                        Spacer()
                        if case .success(let validRange) = rangeValidation {
                            Text(DurationFormatter.humanReadable(seconds: Int(validRange.duration.rounded())))
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }

                if let errorMessage = validationErrorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Session Notes")
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)

                TextEditor(text: $draftNotes)
                    .font(.callout)
                    .frame(height: notesHeight)
                    .padding(4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(.separator, lineWidth: 0.75)
                    )
            }
        }
    }
}

/// Shared range-normalization and validation helper for timed-session forms.
enum TrackedSessionFormValidator {
    static func effectiveRange(
        draftStart: Date,
        draftEnd: Date,
        dayStart: Date,
        dayEnd: Date
    ) -> (start: Date, end: Date) {
        let start = draftStart.normalizedToDay(dayStart)
        let end = draftEnd >= dayEnd ? dayEnd : draftEnd.normalizedToDay(dayStart)
        return (start, end)
    }

    static func validate(
        draftStart: Date,
        draftEnd: Date,
        dayStart: Date,
        dayEnd: Date,
        occupiedRanges: [TimeRange]
    ) -> Result<TimeRange, EditedRangeValidationError> {
        let range = effectiveRange(draftStart: draftStart, draftEnd: draftEnd, dayStart: dayStart, dayEnd: dayEnd)
        return PlannerCollisionResolver.validateEditedRange(
            start: range.start,
            end: range.end,
            occupied: occupiedRanges,
            dayStart: dayStart,
            dayEnd: dayEnd,
            minimumDuration: PlannerCollisionResolver.minimumTrackedResizeDuration
        )
    }
}
