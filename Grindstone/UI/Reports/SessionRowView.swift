import SwiftUI

/// Read-only report row for a tracked Activity session (editing and deleting happen in the Planner View).
struct SessionRowView: View {
    let session: FocusSessionRecord
    let activityColor: Color
    let areaName: String?
    var completedTasks: [CompletedTaskReportEntry] = []
    let pauseColor: Color

    private var timeRangeText: String {
        TimeFormatters.timeRange(from: session.startedAt, to: session.endedAt)
    }

    private var pauseSummary: String? {
        MarkdownReportFormatter.pauseSummaryText(for: session.pauseIntervals, timeFormatter: TimeFormatters.shortTime)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(session.isLegacyRest ? Color.secondary.opacity(0.5) : activityColor)
                .frame(width: 8, height: 8)
                .padding(.top, 6)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(session.activityNameSnapshot)
                        .font(.body)
                        .fontWeight(.medium)
                        .lineLimit(1)

                    if let areaName, !areaName.isEmpty, !session.isLegacyRest {
                        Text(areaName)
                            .font(.caption2)
                            .fontWeight(.medium)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(activityColor.opacity(0.14)))
                            .foregroundStyle(activityColor)
                    }

                    if session.isLegacyRest {
                        Text("Legacy Rest")
                            .font(.caption2)
                            .fontWeight(.medium)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.secondary.opacity(0.16)))
                            .foregroundStyle(.secondary)
                    }
                }

                Text(timeRangeText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                if let pauseSummary {
                    Label(pauseSummary, systemImage: "pause.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(pauseColor)
                        .padding(.top, 1)
                }

                ReportInlineCompletedTasksView(completedTasks: completedTasks)

                if !session.notes.isEmpty {
                    Text(session.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }

            Spacer(minLength: 8)

            Text(DurationFormatter.humanReadable(seconds: session.durationSeconds))
                .font(.subheadline)
                .fontWeight(.medium)
                .monospacedDigit()
                .padding(.top, 2)
        }
        .padding(.vertical, 6)
    }
}

/// Read-only report row for a Manual / Scheduled Time Block (editing and deleting happen in the Planner View).
struct ManualBlockReportRowView: View {
    let block: ManualTimeBlockRecord
    var area: AreaDescriptor? = nil
    var completedTasks: [CompletedTaskReportEntry] = []
    var badgeLabel: String = "Manual"

    private var timeRangeText: String {
        TimeFormatters.timeRange(from: block.startedAt, to: block.endedAt)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.25, dash: [2.5, 2]))
                .foregroundStyle(area?.color ?? .secondary)
                .frame(width: 9, height: 9)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(block.title)
                        .font(.body)
                        .fontWeight(.medium)
                        .lineLimit(1)

                    if let area {
                        Text(area.name)
                            .font(.caption2)
                            .fontWeight(.medium)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(area.color.opacity(0.14)))
                            .foregroundStyle(area.color)
                    }

                    Text(badgeLabel)
                        .font(.caption2)
                        .fontWeight(.medium)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .strokeBorder(style: StrokeStyle(lineWidth: 0.75, dash: [3, 2]))
                                .foregroundStyle(.secondary.opacity(0.6))
                        )
                        .foregroundStyle(.secondary)
                }

                Text(timeRangeText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                ReportInlineCompletedTasksView(completedTasks: completedTasks)

                if !block.notes.isEmpty {
                    Text(block.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }

            Spacer(minLength: 8)

            Text(DurationFormatter.humanReadable(seconds: block.durationSeconds))
                .font(.subheadline)
                .fontWeight(.medium)
                .monospacedDigit()
                .padding(.top, 2)
        }
        .padding(.vertical, 6)
    }
}

/// Read-only report row for a Completed Task shown in the Daily Report window.
struct CompletedTaskReportRowView: View {
    let task: CompletedTaskReportEntry

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(task.areaColorRGBA.color)
                .padding(.top, 4)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(task.name)
                        .font(.body)
                        .fontWeight(.medium)
                        .lineLimit(2)

                    Text(task.areaName)
                        .font(.caption2)
                        .fontWeight(.medium)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(task.areaColorRGBA.color.opacity(0.14)))
                        .foregroundStyle(task.areaColorRGBA.color)

                    if task.wasRecurring {
                        Image(systemName: "repeat")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                if !task.details.isEmpty {
                    Text(task.details)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 8)
        }
        .padding(.vertical, 5)
    }
}

/// Shared inline list of completed tasks owned by a Tracked Session or Manual Block in Daily Reports.
private struct ReportInlineCompletedTasksView: View {
    let completedTasks: [CompletedTaskReportEntry]

    var body: some View {
        if !completedTasks.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(completedTasks) { task in
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(task.areaColorRGBA.color)
                        Text(task.name)
                            .font(.caption)
                            .foregroundStyle(.primary.opacity(0.85))
                            .lineLimit(2)
                    }
                }
            }
            .padding(.top, 2)
        }
    }
}
