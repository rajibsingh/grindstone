import SwiftUI

struct TaskDropdownView: View {
    let tasks: [TaskDescriptor]
    let selectedTask: TaskDescriptor?
    let onSelect: (TaskDescriptor) -> Void
    let onCreateNew: () -> Void
    let onEdit: (TaskDescriptor) -> Void
    let onDelete: (TaskDescriptor) -> Void

    @State private var isPopoverPresented = false

    var body: some View {
        Button {
            isPopoverPresented.toggle()
        } label: {
            HStack(spacing: 7) {
                if let selectedTask {
                    Circle()
                        .fill(selectedTask.color)
                        .frame(width: 9, height: 9)
                } else {
                    Image(systemName: "checklist")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }

                Text(selectedTask?.name ?? "Select a Task…")
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 4)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(.quaternary.opacity(0.6))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(.separator.opacity(0.5), lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .popover(isPresented: $isPopoverPresented, arrowEdge: .bottom) {
            taskListPopover
        }
    }

    private var taskListPopover: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                isPopoverPresented = false
                onCreateNew()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(Color.accentColor)
                    Text("New Task…")
                        .fontWeight(.medium)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Divider()

            if tasks.isEmpty {
                Text("No saved tasks yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(tasks) { task in
                            TaskDropdownRow(
                                task: task,
                                isSelected: task.id == selectedTask?.id,
                                onSelect: {
                                    isPopoverPresented = false
                                    onSelect(task)
                                },
                                onEdit: {
                                    isPopoverPresented = false
                                    onEdit(task)
                                },
                                onDelete: {
                                    onDelete(task)
                                }
                            )
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: 240)
            }
        }
        .frame(width: 260)
    }
}

private struct TaskDropdownRow: View {
    let task: TaskDescriptor
    let isSelected: Bool
    let onSelect: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onSelect) {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .opacity(isSelected ? 1 : 0)
                        .frame(width: 12)

                    Circle()
                        .fill(task.color)
                        .frame(width: 9, height: 9)

                    Text(task.name)
                        .font(.subheadline)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 4) {
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .help("Edit \(task.name)")

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .help("Delete \(task.name)")
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isHovering ? Color.primary.opacity(0.08) : Color.clear)
        )
        .onHover { hovering in
            isHovering = hovering
        }
    }
}
