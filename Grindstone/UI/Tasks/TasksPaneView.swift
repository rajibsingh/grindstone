import SwiftUI

/// Collapsible Tasks management panel displayed to the right of the Timer and Planner panels.
/// Synced directly to `coordinator.plannerDisplayedDay`:
/// - Top: Compact expandable Task Creation form
/// - Middle: Active tasks for that day (initially sorted by Area, supporting drag-to-reorder)
/// - Bottom: Completed tasks for that day (grayed out with strikethrough, editable completion date)
struct TasksPaneView: View {
    let coordinator: AppCoordinator

    private var viewedDay: Date {
        coordinator.plannerDisplayedDay
    }

    var body: some View {
        let _ = coordinator.tasksRevision
        let _ = coordinator.areas
        let now = Date()
        let calendar = Calendar.current
        let resolved = coordinator.taskStore.resolvedTasks(forDay: viewedDay, now: now, calendar: calendar)
        let isFutureDay = calendar.startOfDay(for: viewedDay) > calendar.startOfDay(for: now)
        let labels = PlannerDayHeader.labels(for: viewedDay, relativeTo: now, calendar: calendar)

        VStack(spacing: 0) {
            headerBar(
                labels: labels,
                activeCount: resolved.activeTasks.count,
                completedCount: resolved.completedTasks.count
            )

            Divider()

            // Top section: Task creation
            TaskQuickCreateView(coordinator: coordinator, viewedDay: viewedDay)

            Divider()

            // Middle section: Active tasks for the viewed day
            activeTasksSection(resolved.activeTasks, isFutureDay: isFutureDay)

            Divider()

            // Bottom section: Completed tasks for the viewed day
            completedTasksSection(resolved.completedTasks, isFutureDay: isFutureDay)
        }
        .frame(minWidth: 300, idealWidth: 340, maxWidth: .infinity, maxHeight: .infinity)
    }

    private func headerBar(
        labels: PlannerDayHeaderLabels,
        activeCount: Int,
        completedCount: Int
    ) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("TASKS · \(labels.eyebrow)")
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                    .tracking(0.6)

                Text(labels.title)
                    .font(.headline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Text("\(activeCount) open")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(.quaternary.opacity(0.6)))

                if completedCount > 0 {
                    Text("\(completedCount) done")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(Color.green.opacity(0.14)))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func activeTasksSection(_ items: [ResolvedActiveTask], isFutureDay: Bool) -> some View {
        if items.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: isFutureDay ? "calendar" : "checkmark.circle")
                    .font(.title2)
                    .foregroundStyle(.tertiary)
                Text(isFutureDay ? "No tasks scheduled" : "No open tasks for this day")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text("Add a task above to plan this day.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(20)
        } else {
            List {
                ForEach(items) { item in
                    ActiveTaskRowView(
                        coordinator: coordinator,
                        item: item,
                        viewedDay: viewedDay
                    )
                    .listRowInsets(EdgeInsets(top: 3, leading: 10, bottom: 3, trailing: 10))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .moveDisabled(!item.isEditable)
                }
                .onMove { source, destination in
                    var reordered = items
                    reordered.move(fromOffsets: source, toOffset: destination)
                    let orderedIDs = reordered.map(\.task.id)
                    coordinator.taskStore.reorderActiveTasks(orderedTaskIDs: orderedIDs)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .padding(.vertical, 4)
        }
    }

    private func completedTasksSection(_ items: [ResolvedCompletedTask], isFutureDay: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text("Completed")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text("\(items.count)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(.quaternary.opacity(0.7)))

                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 6)

            if items.isEmpty {
                Text(isFutureDay ? "Tasks completed on this day will appear here." : "No tasks completed on this day yet.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: 2) {
                        ForEach(items) { item in
                            CompletedTaskRowView(
                                coordinator: coordinator,
                                item: item
                            )
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
                .frame(minHeight: 72, maxHeight: 210)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.3))
    }
}
