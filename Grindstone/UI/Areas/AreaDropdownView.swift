import SwiftUI

/// Reusable coordinator-backed Area picker that handles opening the New/Edit Area window,
/// falling back to the default Area on delete, and auto-selecting a newly created Area.
struct CoordinatorAreaPicker: View {
    let coordinator: AppCoordinator
    @Binding var selectedAreaID: UUID?
    var compact: Bool = false
    var allowNone: Bool = false

    @Environment(\.openWindow) private var openWindow
    @State private var awaitingNewArea = false

    private var selectedArea: AreaDescriptor? {
        if let selectedAreaID, let area = coordinator.areaDescriptor(byID: selectedAreaID) {
            return area
        }
        return allowNone ? nil : coordinator.defaultArea
    }

    var body: some View {
        AreaDropdownView(
            areas: coordinator.areas,
            selectedArea: selectedArea,
            compact: compact,
            allowNone: allowNone,
            onSelect: { area in
                selectedAreaID = area?.id
            },
            onCreateNew: {
                awaitingNewArea = true
                openWindow(id: SceneID.areaEditor, value: AreaEditorRequest.create)
            },
            onEdit: { area in
                openWindow(id: SceneID.areaEditor, value: AreaEditorRequest.edit(area.id))
            },
            onDelete: { area in
                coordinator.deleteArea(id: area.id)
                if selectedAreaID == area.id {
                    selectedAreaID = allowNone ? nil : coordinator.defaultArea.id
                }
            }
        )
        .onChange(of: coordinator.lastCreatedAreaID) { _, newAreaID in
            guard awaitingNewArea, let newAreaID else { return }
            awaitingNewArea = false
            selectedAreaID = newAreaID
        }
    }
}

/// HIG-styled custom popover dropdown for picking, creating, editing, and deleting Areas.
/// Mirrors `ActivityDropdownView` mechanics, with `New Area…` pinned at the top and inline
/// Edit/Delete actions (indicating clearly that the default Area cannot be deleted).
struct AreaDropdownView: View {
    let areas: [AreaDescriptor]
    let selectedArea: AreaDescriptor?
    var compact: Bool = false
    var allowNone: Bool = false
    let onSelect: (AreaDescriptor?) -> Void
    let onCreateNew: () -> Void
    let onEdit: (AreaDescriptor) -> Void
    let onDelete: (AreaDescriptor) -> Void

    @State private var isPopoverPresented = false

    var body: some View {
        Button {
            isPopoverPresented.toggle()
        } label: {
            HStack(spacing: compact ? 5 : 7) {
                if let selectedArea {
                    Circle()
                        .fill(selectedArea.color)
                        .frame(width: compact ? 8 : 9, height: compact ? 8 : 9)
                } else {
                    Image(systemName: allowNone ? "square.dashed" : "tag")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }

                Text(selectedArea?.name ?? (allowNone ? "None (Neutral)" : "Select Area…"))
                    .font(compact ? .caption.weight(.medium) : .subheadline.weight(.medium))
                    .foregroundStyle(selectedArea == nil && allowNone ? .secondary : .primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if !compact {
                    Spacer(minLength: 4)
                }

                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, compact ? 8 : 10)
            .padding(.vertical, compact ? 5 : 6)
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
            areaListPopover
        }
    }

    private var areaListPopover: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                isPopoverPresented = false
                onCreateNew()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(Color.accentColor)
                    Text("New Area…")
                        .fontWeight(.medium)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Divider()

            ScrollView {
                LazyVStack(spacing: 2) {
                    if allowNone {
                        Button {
                            isPopoverPresented = false
                            onSelect(nil)
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "checkmark")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                                    .opacity(selectedArea == nil ? 1 : 0)
                                    .frame(width: 12)

                                Image(systemName: "square.dashed")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 9, height: 9)

                                Text("None (Neutral)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)

                                Spacer(minLength: 4)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Divider()
                            .padding(.vertical, 2)
                    }

                    ForEach(areas) { area in
                        AreaDropdownRow(
                            area: area,
                            isSelected: area.id == selectedArea?.id,
                            onSelect: {
                                isPopoverPresented = false
                                onSelect(area)
                            },
                            onEdit: {
                                isPopoverPresented = false
                                onEdit(area)
                            },
                            onDelete: {
                                onDelete(area)
                            }
                        )
                    }
                }
                .padding(6)
            }
            .frame(maxHeight: 240)
        }
        .frame(width: 265)
    }
}

private struct AreaDropdownRow: View {
    let area: AreaDescriptor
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
                        .fill(area.color)
                        .frame(width: 9, height: 9)

                    Text(area.name)
                        .font(.subheadline)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if area.isDefault {
                        Text("Default")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(
                                Capsule()
                                    .fill(Color.secondary.opacity(0.14))
                            )
                    }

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
                .help("Edit \(area.name)")

                if area.isDefault {
                    Image(systemName: "lock.fill")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .frame(width: 22, height: 22)
                        .help("Default area cannot be deleted")
                } else {
                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .help("Delete \(area.name) (items will fall back to default area)")
                }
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
