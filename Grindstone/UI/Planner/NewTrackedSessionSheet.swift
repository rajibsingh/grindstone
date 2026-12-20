import SwiftUI

/// Sheet for creating a new timed Activity session directly on the Planner timeline.
struct NewTrackedSessionSheet: View {
    let activities: [ActivityDescriptor]
    let defaultActivityID: UUID?
    let initialRange: TimeRange
    let dayStart: Date
    let dayEnd: Date
    let occupiedRanges: [TimeRange]
    let onCreate: (_ activity: ActivityDescriptor, _ startedAt: Date, _ endedAt: Date, _ notes: String) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var selectedActivityID: UUID?
    @State private var draftStart: Date = Date()
    @State private var draftEnd: Date = Date()
    @State private var draftNotes: String = ""
    @State private var hasLoaded = false

    private var selectedActivity: ActivityDescriptor? {
        guard let selectedActivityID else { return activities.first }
        return activities.first { $0.id == selectedActivityID } ?? activities.first
    }

    private var accentColor: Color {
        selectedActivity?.color ?? .accentColor
    }

    private var rangeValidation: Result<TimeRange, EditedRangeValidationError> {
        TrackedSessionFormValidator.validate(
            draftStart: draftStart,
            draftEnd: draftEnd,
            dayStart: dayStart,
            dayEnd: dayEnd,
            occupiedRanges: occupiedRanges
        )
    }

    private var canCreate: Bool {
        guard selectedActivity != nil else { return false }
        if case .success = rangeValidation { return true }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Circle()
                    .fill(accentColor)
                    .frame(width: 10, height: 10)
                Text("New Timed Session")
                    .font(.headline)
                Spacer()
                Text(TimeFormatters.dayHeader.string(from: dayStart))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            TrackedSessionFormFields(
                activities: activities,
                fallbackActivityName: nil,
                dayStart: dayStart,
                dayEnd: dayEnd,
                rangeValidation: rangeValidation,
                showDurationReadout: true,
                notesHeight: 68,
                selectedActivityID: $selectedActivityID,
                draftStart: $draftStart,
                draftEnd: $draftEnd,
                draftNotes: $draftNotes
            )

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Add Session") {
                    guard let activity = selectedActivity,
                          case .success(let validRange) = rangeValidation else { return }
                    onCreate(activity, validRange.start, validRange.end, draftNotes)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(accentColor)
                .keyboardShortcut(.defaultAction)
                .disabled(!canCreate)
            }
        }
        .padding(16)
        .frame(width: 330)
        .onAppear {
            guard !hasLoaded else { return }
            hasLoaded = true
            selectedActivityID = defaultActivityID ?? activities.first?.id
            draftStart = initialRange.start
            draftEnd = initialRange.end
        }
    }
}
