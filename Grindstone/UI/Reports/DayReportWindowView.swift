import SwiftUI

/// Read-only Daily Report window (editing and deleting of blocks is done in the Planner View).
struct DayReportWindowView: View {
    let coordinator: AppCoordinator

    @State private var isExportSheetPresented = false

    private var date: Date {
        coordinator.selectedReportDate
    }

    private var summary: DailyReportSummary {
        _ = coordinator.sessionsRevision
        _ = coordinator.manualBlocksRevision
        _ = coordinator.tasksRevision
        _ = coordinator.areas
        _ = coordinator.activities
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
        let activitiesByID = coordinator.activitiesByID
        let areasByID = coordinator.areasByID
        return VStack(alignment: .leading, spacing: 0) {
            headerView
            Divider()

            if summary.isEmpty {
                emptyState
            } else {
                List {
                    if !summary.entries.isEmpty {
                        Section(summary.isFutureSchedule ? "Scheduled Blocks" : "Time Log") {
                            ForEach(summary.entries) { entry in
                                switch entry {
                                case .session(let session):
                                    SessionRowView(
                                        session: session,
                                        activityColor: session.resolvedColor(activitiesByID: activitiesByID),
                                        areaName: summary.sessionAreaNames[session.id],
                                        completedTasks: summary.blockCompletedTasks[session.id] ?? [],
                                        pauseColor: coordinator.preferences.pauseColor
                                    )

                                case .manualBlock(let block):
                                    ManualBlockReportRowView(
                                        block: block,
                                        area: block.resolvedArea(areasByID: areasByID),
                                        completedTasks: summary.blockCompletedTasks[block.id] ?? [],
                                        badgeLabel: summary.isFutureSchedule ? "Scheduled" : "Manual"
                                    )
                                }
                            }
                        }
                    }

                    if !summary.completedTasks.isEmpty {
                        Section("Completed Tasks (\(summary.completedTaskCount))") {
                            ForEach(summary.completedTasks) { task in
                                CompletedTaskReportRowView(task: task)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }

            Divider()

            HStack {
                Text("Reports are read-only · Edit blocks in the Planner or tasks in the Tasks pane.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .frame(minWidth: 480, idealWidth: 540, minHeight: 380, idealHeight: 500)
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

            if summary.isFutureSchedule {
                HStack(spacing: 10) {
                    SummaryMetricCard(
                        title: "Scheduled Work",
                        value: summary.formattedTotalManual,
                        subtitle: manualSubtitle,
                        icon: "calendar.badge.clock",
                        tint: coordinator.preferences.defaultAreaColor
                    )

                    SummaryMetricCard(
                        title: "Scheduled Blocks",
                        value: "\(summary.manualBlockCount)",
                        subtitle: nil,
                        icon: "square.dashed",
                        tint: .secondary
                    )
                }
            } else {
                HStack(spacing: 10) {
                    SummaryMetricCard(
                        title: "Tracked Work",
                        value: summary.formattedTotalTracked,
                        subtitle: trackedSubtitle,
                        icon: "clock.fill",
                        tint: coordinator.preferences.defaultAreaColor
                    )

                    SummaryMetricCard(
                        title: "Sessions",
                        value: "\(summary.trackedSessionCount)",
                        subtitle: nil,
                        icon: "checkmark.circle.fill",
                        tint: coordinator.preferences.defaultAreaColor
                    )

                    SummaryMetricCard(
                        title: "Other Work",
                        value: summary.formattedTotalManual,
                        subtitle: manualSubtitle,
                        icon: "square.dashed",
                        tint: .secondary
                    )

                    SummaryMetricCard(
                        title: "Tasks Done",
                        value: "\(summary.totalCompletedTaskCount)",
                        subtitle: nil,
                        icon: "checklist.checked",
                        tint: coordinator.preferences.defaultAreaColor
                    )
                }
            }
        }
        .padding(16)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: summary.isFutureSchedule ? "calendar" : "clock.badge.checkmark")
                .font(.largeTitle)
                .foregroundStyle(.tertiary)
            Text(summary.isFutureSchedule ? "No Scheduled Blocks" : "No Activity Recorded")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text(
                summary.isFutureSchedule
                    ? "Scheduled manual blocks planned for this day will appear here."
                    : "Tracked sessions and elapsed manual blocks for this day will appear here in chronological order."
            )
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
