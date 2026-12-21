import SwiftUI

/// Collapsible Tasks management panel displayed to the right of the Timer and Planner panels.
/// Synced directly to `coordinator.plannerDisplayedDay`:
/// - Top header: Day context + `+` icon launcher for the floating New Task popup (`⌘N`)
/// - Middle: Active tasks for that day (initially sorted by Area, supporting drag-to-reorder and Planner drops)
/// - Bottom: Completed tasks for that day (grayed out with strikethrough, editable completion date)
struct TasksPaneView: View {
    let coordinator: AppCoordinator

    @Environment(\.openWindow) private var openWindow
    @State private var targetedReorderTaskID: UUID?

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

            // Active tasks for the viewed day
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

                Button {
                    openWindow(id: SceneID.newTask)
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(coordinator.preferences.defaultAreaColor)
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(coordinator.preferences.defaultAreaColor.opacity(0.14))
                        )
                }
                .buttonStyle(.plain)
                .help("New Task (⌘N)")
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
                Text("Press ⌘N or click + to add a task.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(20)
        } else {
            ScrollView(.vertical) {
                LazyVStack(spacing: 6) {
                    ForEach(items) { item in
                        ActiveTaskRowView(
                            coordinator: coordinator,
                            item: item,
                            viewedDay: viewedDay
                        )
                        .overlay(alignment: .top) {
                            if targetedReorderTaskID == item.task.id {
                                Capsule()
                                    .fill(Color.accentColor)
                                    .frame(height: 2.5)
                                    .padding(.horizontal, 4)
                                    .offset(y: -3)
                            }
                        }
                        .dropDestination(for: String.self) { droppedStrings, _ in
                            targetedReorderTaskID = nil
                            guard item.isEditable,
                                  let first = droppedStrings.first,
                                  let payload = TaskDragPayload.decode(from: first),
                                  case .active(let draggedTaskID, _, _, _, _, _) = payload,
                                  draggedTaskID != item.task.id,
                                  let fromIndex = items.firstIndex(where: { $0.task.id == draggedTaskID }),
                                  let toIndex = items.firstIndex(where: { $0.task.id == item.task.id }) else {
                                return false
                            }
                            var reordered = items
                            let moved = reordered.remove(at: fromIndex)
                            reordered.insert(moved, at: toIndex)
                            coordinator.taskStore.reorderActiveTasks(orderedTaskIDs: reordered.map(\.task.id))
                            return true
                        } isTargeted: { targeted in
                            if targeted && item.isEditable {
                                targetedReorderTaskID = item.task.id
                            } else if targetedReorderTaskID == item.task.id {
                                targetedReorderTaskID = nil
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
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
