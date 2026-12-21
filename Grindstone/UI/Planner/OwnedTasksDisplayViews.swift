import SwiftUI

/// Compact checklist count indicator for Planner blocks (Manual or Tracked) that own tasks.
struct BlockOwnedTasksBadge: View {
    let count: Int
    let tint: Color
    var fontSize: CGFloat = 9

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "checklist")
                .font(.system(size: max(8, fontSize - 0.5)))
            Text("\(count)")
                .font(.system(size: fontSize, weight: .semibold))
                .monospacedDigit()
        }
        .foregroundStyle(tint)
    }
}

/// Compact inline list of owned tasks rendered inside taller Manual or Tracked Planner blocks.
struct BlockOwnedTasksInlineList: View {
    let ownedTasks: [ManualBlockOwnedTask]
    let maxVisible: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 1.5) {
            ForEach(ownedTasks.prefix(maxVisible)) { owned in
                HStack(spacing: 4) {
                    Image(systemName: owned.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 8.5))
                        .foregroundStyle(owned.areaColorRGBA.color)
                    Text(owned.name)
                        .font(.caption2)
                        .foregroundStyle(owned.isCompleted ? Color.secondary : Color.primary.opacity(0.85))
                        .strikethrough(owned.isCompleted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            if ownedTasks.count > maxVisible {
                Text("+\(ownedTasks.count - maxVisible) more")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 1)
    }
}

/// Reusable Inspector Popover section displaying tasks owned by a Manual Block or Tracked Session,
/// with one-click detach/unlink.
struct OwnedTasksInspectorSection: View {
    let ownedTasks: [ManualBlockOwnedTask]
    let onUnlinkTask: (ManualBlockOwnedTask) -> Void

    var body: some View {
        if !ownedTasks.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Text("Tasks (\(ownedTasks.count))")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                VStack(spacing: 4) {
                    ForEach(ownedTasks) { owned in
                        HStack(spacing: 6) {
                            Image(systemName: owned.isCompleted ? "checkmark.circle.fill" : "circle")
                                .font(.caption)
                                .foregroundStyle(owned.areaColorRGBA.color)

                            Text(owned.name)
                                .font(.caption)
                                .foregroundStyle(owned.isCompleted ? Color.secondary : Color.primary)
                                .strikethrough(owned.isCompleted)
                                .lineLimit(1)
                                .truncationMode(.tail)

                            Spacer(minLength: 4)

                            Text(owned.isCompleted ? "Done" : "Open")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.secondary)

                            Button {
                                onUnlinkTask(owned)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                            .help(owned.isCompleted ? "Detach from block (stays completed)" : "Unlink from block")
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(.quaternary.opacity(0.45))
                        )
                    }
                }
            }
        }
    }
}
