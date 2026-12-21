import SwiftUI

/// Editable popover for completed tracked sessions (edit activity, exact start/end times, notes, delete)
/// and read-only live details view for an actively running session.
struct PomodoroSessionInspectorPopover: View {
    let block: PlannerTrackedBlock
    let ownedTasks: [ManualBlockOwnedTask]
    let activities: [ActivityDescriptor]
    let pauseColor: Color
    let dayStart: Date
    let dayEnd: Date
    let occupiedRanges: [TimeRange]
    let onSave: (_ activity: ActivityDescriptor?, _ notes: String, _ startedAt: Date, _ endedAt: Date) -> Void
    let onUnlinkTask: (ManualBlockOwnedTask) -> Void
    let onRequestDelete: () -> Void
    let onDismiss: () -> Void

    @State private var selectedActivityID: UUID?
    @State private var draftNotes: String = ""
    @State private var draftStart: Date = Date()
    @State private var draftEnd: Date = Date()
    @State private var hasLoaded = false

    private var selectedActivity: ActivityDescriptor? {
        guard let selectedActivityID else { return nil }
        return activities.first { $0.id == selectedActivityID }
    }

    private var accentColor: Color {
        selectedActivity?.color ?? block.colorRGBA.color
    }

    private var effectiveRange: (start: Date, end: Date) {
        TrackedSessionFormValidator.effectiveRange(
            draftStart: draftStart,
            draftEnd: draftEnd,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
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

    private var canSave: Bool {
        if case .success = rangeValidation { return true }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Divider()
            timeDetailsSection

            if block.isLive {
                liveNotesSection
            } else {
                editableSection
            }
        }
        .padding(12)
        .frame(width: 300)
        .onAppear {
            guard !hasLoaded else { return }
            hasLoaded = true
            selectedActivityID = block.activityID
            draftNotes = block.session?.notes ?? block.liveBlock?.notes ?? ""
            draftStart = block.start
            draftEnd = block.end
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(accentColor)
                .frame(width: 9, height: 9)

            Text(selectedActivity?.name ?? block.activityName)
                .font(.headline)
                .lineLimit(2)

            Spacer(minLength: 4)

            if block.isLive {
                Text(block.isPaused ? "Paused" : "Tracking")
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill((block.isPaused ? pauseColor : accentColor).opacity(0.18))
                    )
                    .foregroundStyle(block.isPaused ? pauseColor : accentColor)
            }
        }
    }

    private var timeDetailsSection: some View {
        let shownStart = block.isLive ? block.start : effectiveRange.start
        let shownEnd = block.isLive ? block.end : effectiveRange.end

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(TimeFormatters.timeRange(from: shownStart, to: shownEnd))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Spacer()

                Text(DurationFormatter.humanReadable(seconds: displayedActiveSeconds(from: shownStart, to: shownEnd)))
                    .font(.caption)
                    .fontWeight(.semibold)
                    .monospacedDigit()
            }

            let pauses = block.session?.pauseIntervals ?? block.liveBlock?.pauseIntervals ?? []
            if let summary = MarkdownReportFormatter.pauseSummaryText(for: pauses, timeFormatter: TimeFormatters.shortTime) {
                Label(summary, systemImage: "pause.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(pauseColor)
            }
        }
    }

    @ViewBuilder
    private var liveNotesSection: some View {
        if let notes = block.liveBlock?.notes, !notes.isEmpty {
            Divider()
            VStack(alignment: .leading, spacing: 3) {
                Text("Notes")
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                Text(notes)
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if !ownedTasks.isEmpty {
            Divider()
            OwnedTasksInspectorSection(
                ownedTasks: ownedTasks,
                onUnlinkTask: onUnlinkTask
            )
        }
        Divider()
        Text("Live session · Controlled from the Timer pane.")
            .font(.caption2)
            .foregroundStyle(.tertiary)
    }

    private var editableSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            TrackedSessionFormFields(
                activities: activities,
                fallbackActivityName: block.activityName,
                dayStart: dayStart,
                dayEnd: dayEnd,
                rangeValidation: rangeValidation,
                showDurationReadout: false,
                notesHeight: 70,
                selectedActivityID: $selectedActivityID,
                draftStart: $draftStart,
                draftEnd: $draftEnd,
                draftNotes: $draftNotes
            )

            OwnedTasksInspectorSection(
                ownedTasks: ownedTasks,
                onUnlinkTask: onUnlinkTask
            )

            HStack {
                Button(role: .destructive) {
                    onDismiss()
                    onRequestDelete()
                } label: {
                    Label("Delete", systemImage: "trash")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.red)

                Spacer()

                Button("Cancel") {
                    onDismiss()
                }
                .controlSize(.small)

                Button("Save") {
                    guard case .success(let validRange) = rangeValidation else { return }
                    onSave(selectedActivity, draftNotes, validRange.start, validRange.end)
                    onDismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(accentColor)
                .controlSize(.small)
                .disabled(!canSave)
            }
        }
    }

    private func displayedActiveSeconds(from start: Date, to end: Date) -> Int {
        let wallClock = max(0, Int(end.timeIntervalSince(start).rounded()))
        guard !block.isLive else { return wallClock }
        let clippedPauses = (block.session?.pauseIntervals ?? []).clipped(from: start, to: end)
        let paused = clippedPauses.reduce(0) { $0 + $1.durationSeconds }
        return max(0, wallClock - paused)
    }
}
