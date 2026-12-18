import SwiftUI

/// Read-only Daily Report window (editing and deleting of blocks is done in the Planner View).
struct DayReportWindowView: View {
    let coordinator: AppCoordinator
    let date: Date

    @State private var isExportSheetPresented = false

    private var summary: DailyReportSummary {
        _ = coordinator.sessionsRevision
        _ = coordinator.manualBlocksRevision
        _ = coordinator.tasks
        return coordinator.dayReport(for: date)
    }

    private var titleText: String {
        if Calendar.current.isDateInToday(date) {
            return "Today's Report"
        }
        return TimeFormatters.fullDate.string(from: date)
    }

    private var trackedSubtitle: String? {
        guard summary.totalPausedSeconds > 0 else { return nil }
        return "Paused \(summary.formattedTotalPaused)"
    }

    private var manualSubtitle: String? {
        guard summary.manualBlockCount > 0 else { return nil }
        return summary.manualBlockCount == 1 ? "1 block" : "\(summary.manualBlockCount) blocks"
    }

    var body: some View {
        let tasksByID = coordinator.tasksByID
        return VStack(alignment: .leading, spacing: 0) {
            headerView
            Divider()

            if summary.isEmpty {
                emptyState
            } else {
                List {
                    ForEach(summary.entries) { entry in
                        switch entry {
                        case .session(let session):
                            SessionRowView(
                                session: session,
                                taskColor: session.resolvedColor(tasksByID: tasksByID),
                                pauseColor: coordinator.preferences.pauseColor
                            )

                        case .manualBlock(let block):
                            ManualBlockReportRowView(block: block)
                        }
                    }
                }
                .listStyle(.inset)
            }

            Divider()

            HStack {
                Text("Reports are read-only · Edit or delete blocks in the Planner View.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .frame(minWidth: 460, idealWidth: 520, minHeight: 360, idealHeight: 480)
        .navigationTitle(titleText)
        .sheet(isPresented: $isExportSheetPresented) {
            MarkdownExportSheet(
                markdown: MarkdownReportFormatter.format(summary: summary)
            )
        }
    }

    private var headerView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(titleText)
                    .font(.title3)
                    .fontWeight(.semibold)

                Spacer()

                Button {
                    isExportSheetPresented = true
                } label: {
                    Label("Export Markdown", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(summary.isEmpty)
                .help("View and copy this report as a Markdown table")
            }

            HStack(spacing: 10) {
                SummaryMetricCard(
                    title: "Tracked Work",
                    value: summary.formattedTotalTracked,
                    subtitle: trackedSubtitle,
                    icon: "clock.fill",
                    tint: coordinator.preferences.defaultTaskColor
                )

                SummaryMetricCard(
                    title: "Sessions",
                    value: "\(summary.trackedSessionCount)",
                    subtitle: nil,
                    icon: "checkmark.circle.fill",
                    tint: coordinator.preferences.defaultTaskColor
                )

                SummaryMetricCard(
                    title: "Other Work",
                    value: summary.formattedTotalManual,
                    subtitle: manualSubtitle,
                    icon: "square.dashed",
                    tint: .secondary
                )
            }
        }
        .padding(16)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "clock.badge.checkmark")
                .font(.largeTitle)
                .foregroundStyle(.tertiary)
            Text("No Activity Recorded")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text("Tracked sessions and elapsed manual blocks for this day will appear here in chronological order.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}

private struct SummaryMetricCard: View {
    let title: String
    let value: String
    let subtitle: String?
    let icon: String
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(tint)
                .font(.title3)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(value)
                    .font(.headline)
                    .monospacedDigit()
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.quaternary.opacity(0.5))
        )
    }
}
