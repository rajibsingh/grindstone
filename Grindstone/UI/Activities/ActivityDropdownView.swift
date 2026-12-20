import SwiftUI

struct ActivityDropdownView: View {
    let groupedActivities: [(area: AreaDescriptor, activities: [ActivityDescriptor])]
    let selectedActivity: ActivityDescriptor?
    let onSelect: (ActivityDescriptor) -> Void
    let onCreateNew: () -> Void
    let onEdit: (ActivityDescriptor) -> Void
    let onDelete: (ActivityDescriptor) -> Void

    @State private var isPopoverPresented = false

    private var hasAnyActivities: Bool {
        groupedActivities.contains { !$0.activities.isEmpty }
    }

    var body: some View {
        Button {
            isPopoverPresented.toggle()
        } label: {
            HStack(spacing: 7) {
                if let selectedActivity {
                    Circle()
                        .fill(selectedActivity.color)
                        .frame(width: 9, height: 9)
                } else {
                    Image(systemName: "checklist")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }

                Text(selectedActivity?.name ?? "Select an Activity…")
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
            activityListPopover
        }
    }

    private var activityListPopover: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                isPopoverPresented = false
                onCreateNew()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(Color.accentColor)
                    Text("New Activity…")
                        .fontWeight(.medium)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Divider()

            if !hasAnyActivities {
                Text("No saved activities yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(groupedActivities, id: \.area.id) { group in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(group.area.color)
                                    .frame(width: 7, height: 7)
                                Text(group.area.name)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .textCase(.uppercase)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 8)
                            .padding(.top, 6)
                            .padding(.bottom, 2)

                            ForEach(group.activities) { activity in
                                ActivityDropdownRow(
                                    activity: activity,
                                    isSelected: activity.id == selectedActivity?.id,
                                    onSelect: {
                                        isPopoverPresented = false
                                        onSelect(activity)
                                    },
                                    onEdit: {
                                        isPopoverPresented = false
                                        onEdit(activity)
                                    },
                                    onDelete: {
                                        onDelete(activity)
                                    }
                                )
                            }
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: 280)
            }
        }
        .frame(width: 270)
    }
}

private struct ActivityDropdownRow: View {
    let activity: ActivityDescriptor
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
                        .fill(activity.color)
                        .frame(width: 9, height: 9)

                    Text(activity.name)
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
                .help("Edit \(activity.name)")

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .help("Delete \(activity.name)")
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
