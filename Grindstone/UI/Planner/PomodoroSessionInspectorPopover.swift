import SwiftUI

/// Editable popover for completed tracked sessions (edit notes, reassign task, delete)
/// and live details view for an actively running session.
struct PomodoroSessionInspectorPopover: View {
    let block: PlannerTrackedBlock
    let tasks: [TaskDescriptor]
    let pauseColor: Color
    let onSave: (_ task: TaskDescriptor?, _ notes: String) -> Void
    let onDelete: () -> Void
    let onDismiss: () -> Void

    @State private var selectedTaskID: UUID?
    @State private var draftNotes: String = ""
    @State private var hasLoaded = false

    private var selectedTask: TaskDescriptor? {
        guard let selectedTaskID else { return nil }
        return tasks.first { $0.id == selectedTaskID }
    }

    private var accentColor: Color {
        selectedTask?.color ?? block.colorRGBA.color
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
        .frame(width: 280)
        .onAppear {
            guard !hasLoaded else { return }
            hasLoaded = true
            selectedTaskID = block.taskID
            draftNotes = block.session?.notes ?? block.liveBlock?.notes ?? ""
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(accentColor)
                .frame(width: 9, height: 9)

            Text(selectedTask?.name ?? block.taskName)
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
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(TimeFormatters.timeRange(from: block.start, to: block.end))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Spacer()

                if let session = block.session {
                    Text(DurationFormatter.humanReadable(seconds: session.durationSeconds))
                        .font(.caption)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                } else {
                    let secs = max(0, Int(block.end.timeIntervalSince(block.start)))
                    Text(DurationFormatter.humanReadable(seconds: secs))
                        .font(.caption)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                }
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
        Divider()
        Text("Live session · Edit notes in the Timer pane or stop to adjust.")
            .font(.caption2)
            .foregroundStyle(.tertiary)
    }

    private var editableSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !tasks.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Task")
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)

                    Picker("Task", selection: $selectedTaskID) {
                        if selectedTaskID == nil {
                            Text(block.taskName).tag(UUID?.none)
                        }
                        ForEach(tasks) { task in
                            Text(task.name)
                                .tag(UUID?.some(task.id))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Session Notes")
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)

                TextEditor(text: $draftNotes)
                    .font(.callout)
                    .frame(height: 76)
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

            HStack {
                Button(role: .destructive) {
                    onDelete()
                    onDismiss()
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
                    onSave(selectedTask, draftNotes)
                    onDismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(accentColor)
                .controlSize(.small)
            }
        }
    }
}
