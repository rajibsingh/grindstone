import SwiftUI

/// Active task row for the Tasks pane with Area color accent, overdue/incomplete/upcoming badges,
/// checkbox completion, and edit popover trigger.
struct ActiveTaskRowView: View {
    let coordinator: AppCoordinator
    let item: ResolvedActiveTask
    let viewedDay: Date

    @State private var isHovering = false
    @State private var isInspectorPresented = false

    private var areaColor: Color {
        item.area.color
    }

    private var dragPayload: TaskDragPayload {
        TaskDragPayload.active(
            taskID: item.task.id,
            scheduledDate: item.scheduledDate,
            name: item.task.name,
            areaID: item.area.id,
            areaName: item.area.name,
            durationMinutes: item.task.durationMinutes
        )
    }

    var body: some View {
        rowContent
            .modifier(ConditionalTaskDraggableModifier(
                isEnabled: item.isEditable,
                payload: dragPayload,
                tint: areaColor
            ))
    }

    private var rowContent: some View {
        HStack(alignment: .top, spacing: 8) {
            // Left Area color accent bar
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(areaColor.opacity(item.isEditable ? 0.9 : 0.45))
                .frame(width: 3)
                .padding(.vertical, 2)

            // Completion checkbox
            Button {
                coordinator.taskStore.completeTask(item, onViewedDay: viewedDay)
            } label: {
                Image(systemName: item.isCompletable ? "circle" : "circle.dashed")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(item.isCompletable ? areaColor : Color.secondary.opacity(0.5))
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!item.isCompletable)
            .padding(.top, 1)
            .help(item.isCompletable ? "Mark task complete" : "Upcoming recurring tasks cannot be completed early")

            VStack(alignment: .leading, spacing: 3) {
                Text(item.task.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(item.isEditable ? .primary : .secondary)
                    .lineLimit(2)

                if !item.task.details.isEmpty {
                    Text(item.task.details)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                HStack(spacing: 5) {
                    // Area badge
                    HStack(spacing: 4) {
                        Circle()
                            .fill(areaColor)
                            .frame(width: 6, height: 6)
                        Text(item.area.name)
                            .font(.caption2.weight(.medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(areaColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(areaColor.opacity(0.12)))

                    // Duration badge
                    HStack(spacing: 2.5) {
                        Image(systemName: "clock")
                            .font(.system(size: 8.5))
                        Text(item.task.formattedDuration)
                            .font(.caption2)
                            .monospacedDigit()
                    }
                    .foregroundStyle(.secondary)

                    // Linked-to-block indicator for planned open tasks
                    if item.task.linkedManualBlockID != nil {
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 9.5))
                            .foregroundStyle(areaColor)
                            .help("Linked to a scheduled Manual Block")
                    }

                    // Recurrence badge
                    if let recurrence = item.task.recurrence {
                        HStack(spacing: 3) {
                            Image(systemName: "repeat")
                                .font(.system(size: 9))
                            Text(recurrence.summaryText)
                                .font(.caption2)
                                .lineLimit(1)
                        }
                        .foregroundStyle(.secondary)
                    }

                    statusBadge
                }
            }

            Spacer(minLength: 4)

            if item.isEditable {
                Button {
                    isInspectorPresented = true
                } label: {
                    Image(systemName: "pencil")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .opacity(isHovering || isInspectorPresented ? 1 : 0.001)
                .help("Edit task")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    isHovering && item.isEditable
                        ? Color.primary.opacity(0.05)
                        : Color(nsColor: .controlBackgroundColor).opacity(item.isEditable ? 0.45 : 0.25)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    item.isOverdue ? Color.red.opacity(0.32) : Color.primary.opacity(0.06),
                    lineWidth: 0.75
                )
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
        }
        .onTapGesture(count: 2) {
            if item.isEditable {
                isInspectorPresented = true
            }
        }
        .popover(isPresented: $isInspectorPresented, arrowEdge: .leading) {
            TaskEditPopover(
                coordinator: coordinator,
                resolvedTask: item,
                onDismiss: { isInspectorPresented = false }
            )
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        switch item.status {
        case .due:
            EmptyView()
        case .overdue(let originalDate):
            let formatted = TimeFormatters.shortMonthDay.string(from: originalDate)
            Text("Overdue · \(formatted)")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.red)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(Color.red.opacity(0.12)))
        case .incomplete:
            Text("Incomplete")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(Color.secondary.opacity(0.14)))
        case .upcomingReadOnly:
            Text("Upcoming")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(Color.secondary.opacity(0.12)))
        }
    }
}

/// Completed task row shown grayed out with strikethrough at the bottom of the Tasks pane.
/// Clicking the checkbox un-completes the task; clicking the calendar/edit button lets the user
/// backdate the completion date.
struct CompletedTaskRowView: View {
    let coordinator: AppCoordinator
    let item: ResolvedCompletedTask

    @State private var isHovering = false
    @State private var isInspectorPresented = false

    private var dragPayload: TaskDragPayload {
        TaskDragPayload.completed(
            completionID: item.completion.id,
            taskID: item.completion.taskID,
            name: item.completion.taskNameSnapshot,
            areaID: item.completion.areaID,
            areaName: item.areaName,
            durationMinutes: item.sourceTask?.durationMinutes ?? TaskItemRecord.defaultDurationMinutes
        )
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Button {
                coordinator.taskStore.uncompleteTask(completionID: item.completion.id)
            } label: {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary.opacity(0.75))
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Mark incomplete")

            VStack(alignment: .leading, spacing: 2) {
                Text(item.completion.taskNameSnapshot)
                    .font(.caption.weight(.medium))
                    .strikethrough(true, color: .secondary)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                HStack(spacing: 4) {
                    Circle()
                        .fill(item.areaColorRGBA.color.opacity(0.55))
                        .frame(width: 6, height: 6)
                    Text(item.areaName)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                    if item.completion.wasRecurring {
                        Image(systemName: "repeat")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.tertiary)
                    }
                    if item.completion.manualBlockID != nil {
                        Image(systemName: "link")
                            .font(.system(size: 8.5))
                            .foregroundStyle(item.areaColorRGBA.color.opacity(0.75))
                            .help("Completed as part of a Manual Block")
                    }
                }
            }

            Spacer(minLength: 4)

            Button {
                isInspectorPresented = true
            } label: {
                Image(systemName: "calendar.badge.clock")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .opacity(isHovering || isInspectorPresented ? 1 : 0.001)
            .help("Edit completion date")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isHovering ? Color.primary.opacity(0.05) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
        }
        .onTapGesture(count: 2) {
            isInspectorPresented = true
        }
        .popover(isPresented: $isInspectorPresented, arrowEdge: .leading) {
            CompletedTaskInspectorPopover(
                coordinator: coordinator,
                item: item,
                onDismiss: { isInspectorPresented = false }
            )
        }
        .draggable(dragPayload.encodedString()) {
            TaskDragPreviewBadge(
                name: item.completion.taskNameSnapshot,
                areaName: item.areaName,
                durationMinutes: dragPayload.durationMinutes,
                tint: item.areaColorRGBA.color
            )
        }
    }
}

private struct ConditionalTaskDraggableModifier: ViewModifier {
    let isEnabled: Bool
    let payload: TaskDragPayload
    let tint: Color

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content.draggable(payload.encodedString()) {
                TaskDragPreviewBadge(
                    name: payload.name,
                    areaName: payload.areaName,
                    durationMinutes: payload.durationMinutes,
                    tint: tint
                )
            }
        } else {
            content
        }
    }
}

private struct TaskDragPreviewBadge: View {
    let name: String
    let areaName: String
    let durationMinutes: Int
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(tint)
                .frame(width: 8, height: 8)
            Text(name)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Text("· \(DurationFormatter.humanReadable(seconds: durationMinutes * 60))")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(tint.opacity(0.75), style: StrokeStyle(lineWidth: 1.25, dash: [4, 2.5]))
        )
    }
}
