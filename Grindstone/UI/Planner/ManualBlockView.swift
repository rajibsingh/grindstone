import AppKit
import SwiftUI

/// Renders a manual/unplanned time block with a distinct dashed border and soft fill
/// (tinted with its associated Area's highlight color when assigned, or neutral otherwise),
/// supporting full inspector popover editing (title, Area, exact times, notes), top/bottom resizing,
/// drag moving, Option-drag copy, hover actions, and a right-click context menu.
struct ManualBlockView: View {
    let coordinator: AppCoordinator
    let block: ManualTimeBlockRecord
    let area: AreaDescriptor?
    let ownedTasks: [ManualBlockOwnedTask]
    let displayRange: TimeRange
    let blockHeight: CGFloat
    let isSelected: Bool
    let isEditing: Bool
    let isNewlyCreated: Bool
    let dayStart: Date
    let dayEnd: Date
    let occupiedRanges: [TimeRange]
    let onSelect: () -> Void
    let onBeginEdit: () -> Void
    let onDismissEdit: () -> Void
    let onSaveEdits: (_ title: String, _ areaID: UUID?, _ notes: String, _ startedAt: Date, _ endedAt: Date) -> Void
    let onDropTask: (TaskDragPayload) -> Void
    let onUnlinkTask: (ManualBlockOwnedTask) -> Void
    let onCopy: () -> Void
    let onDelete: () -> Void
    let onMoveChanged: (_ dragDeltaY: CGFloat, _ cursorY: CGFloat, _ isOptionPressed: Bool) -> Void
    let onMoveEnded: (_ cursorY: CGFloat) -> Void
    let onResizeChanged: (_ edge: ManualBlockResizeEdge, _ targetY: CGFloat) -> Void
    let onResizeEnded: () -> Void

    @State private var isHovered = false
    @State private var isDropTargeted = false
    @State private var activeDragStartedWithOption: Bool?
    @State private var activeDragStartY: CGFloat?

    private var showShortBlockActionPill: Bool {
        blockHeight < 18 && (isHovered || isSelected)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            backgroundShape

            contentBody
                .padding(.horizontal, 9)
                .padding(.vertical, blockHeight < 22 ? 1 : 4)
        }
        .frame(maxWidth: .infinity)
        .frame(height: max(12, blockHeight))
        .overlay(alignment: .trailing) {
            if showShortBlockActionPill {
                hoverActionButtons
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(.regularMaterial))
                    .overlay(Capsule().strokeBorder(.separator.opacity(0.6), lineWidth: 0.75))
                    .shadow(color: .black.opacity(0.14), radius: 3, y: 1)
                    .padding(.trailing, 6)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .onHover { hovering in
            isHovered = hovering
        }
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                onBeginEdit()
            }
        )
        .onTapGesture {
            onSelect()
        }
        .gesture(bodyMoveOrOptionCopyGesture)
        .overlay(alignment: .top) {
            TimelineResizeHandle(
                edge: .top,
                isEnabled: !isEditing,
                onChanged: onResizeChanged,
                onEnded: onResizeEnded
            )
        }
        .overlay(alignment: .bottom) {
            TimelineResizeHandle(
                edge: .bottom,
                isEnabled: !isEditing,
                onChanged: onResizeChanged,
                onEnded: onResizeEnded
            )
        }
        .contextMenu {
            Button("Edit Block…") {
                onBeginEdit()
            }
            Button("Copy Block") {
                onCopy()
            }
            Divider()
            Button("Delete Block", role: .destructive) {
                onDelete()
            }
        }
        .popover(
            isPresented: Binding(
                get: { isEditing },
                set: { presented in
                    if !presented {
                        onDismissEdit()
                    }
                }
            ),
            arrowEdge: .leading
        ) {
            ManualBlockInspectorPopover(
                coordinator: coordinator,
                block: block,
                ownedTasks: ownedTasks,
                isNewlyCreated: isNewlyCreated,
                dayStart: dayStart,
                dayEnd: dayEnd,
                occupiedRanges: occupiedRanges,
                onSave: onSaveEdits,
                onUnlinkTask: onUnlinkTask,
                onDelete: onDelete,
                onDismiss: onDismissEdit
            )
        }
        .dropDestination(for: String.self) { droppedStrings, _ in
            isDropTargeted = false
            guard let first = droppedStrings.first,
                  let payload = TaskDragPayload.decode(from: first) else {
                return false
            }
            onDropTask(payload)
            return true
        } isTargeted: { targeted in
            isDropTargeted = targeted
        }
    }

    private var backgroundShape: some View {
        let fillColor: Color
        let strokeColor: Color
        if isDropTargeted {
            let tint = area?.color ?? .accentColor
            fillColor = tint.opacity(0.24)
            strokeColor = tint
        } else if let area {
            fillColor = area.color.opacity(isSelected ? 0.18 : (isHovered ? 0.14 : 0.10))
            strokeColor = isSelected ? area.color.opacity(0.95) : area.color.opacity(isHovered ? 0.78 : 0.62)
        } else {
            fillColor = isSelected
                ? Color.primary.opacity(0.085)
                : Color.secondary.opacity(isHovered ? 0.13 : 0.09)
            strokeColor = isSelected ? Color.accentColor.opacity(0.85) : Color.secondary.opacity(0.55)
        }

        return RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(fillColor)
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        strokeColor,
                        style: isDropTargeted
                            ? StrokeStyle(lineWidth: 2)
                            : StrokeStyle(lineWidth: isSelected ? 1.5 : 1.15, dash: [5, 3])
                    )
            )
    }

    @ViewBuilder
    private var contentBody: some View {
        if blockHeight < 24 {
            compactRow
        } else {
            standardRow
        }
    }

    private var compactRow: some View {
        HStack(spacing: 5) {
            if let area {
                Circle()
                    .fill(area.color)
                    .frame(width: 6, height: 6)
            }

            Text(block.title)
                .font(.caption2)
                .fontWeight(.medium)
                .foregroundStyle(.primary.opacity(0.88))
                .lineLimit(1)

            if !ownedTasks.isEmpty {
                HStack(spacing: 2) {
                    Image(systemName: "checklist")
                        .font(.system(size: 8.5))
                    Text("\(ownedTasks.count)")
                        .font(.system(size: 8.5, weight: .semibold))
                        .monospacedDigit()
                }
                .foregroundStyle(area?.color ?? .secondary)
            }

            if !block.notes.isEmpty {
                Image(systemName: "note.text")
                    .font(.system(size: 8.5))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            if (isHovered || isSelected) && !showShortBlockActionPill {
                hoverActionButtons
            } else if !showShortBlockActionPill {
                Text(compactRangeText)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private var standardRow: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                if let area {
                    Circle()
                        .fill(area.color)
                        .frame(width: 7, height: 7)
                }

                Text(block.title)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.primary.opacity(0.9))
                    .lineLimit(2)

                Spacer(minLength: 4)

                if isHovered || isSelected {
                    hoverActionButtons
                }
            }

            HStack(spacing: 5) {
                Text(compactRangeText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)

                if let area, blockHeight >= 34 {
                    Text(area.name)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(area.color)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 0.5)
                        .background(Capsule().fill(area.color.opacity(0.14)))
                        .lineLimit(1)
                }

                if !ownedTasks.isEmpty && blockHeight < 52 {
                    HStack(spacing: 2) {
                        Image(systemName: "checklist")
                            .font(.system(size: 8.5))
                        Text("\(ownedTasks.count)")
                            .font(.system(size: 9, weight: .semibold))
                            .monospacedDigit()
                    }
                    .foregroundStyle(area?.color ?? .secondary)
                }

                if !block.notes.isEmpty && blockHeight < 50 {
                    Image(systemName: "note.text")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
            }

            if !ownedTasks.isEmpty && blockHeight >= 52 {
                let maxVisible = blockHeight >= 86 ? 3 : 1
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
            } else if !block.notes.isEmpty && blockHeight >= 50 {
                Text(block.notes)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(blockHeight >= 76 ? 2 : 1)
                    .truncationMode(.tail)
            }
        }
    }

    private var hoverActionButtons: some View {
        HStack(spacing: 4) {
            Button(action: onBeginEdit) {
                Image(systemName: "pencil")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.plain)
            .help("Edit block (title, area, time, notes)")

            Button(action: onCopy) {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.plain)
            .help("Copy block (⌘C / ⌥-drag)")

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.plain)
            .help("Delete block")
        }
    }

    private var bodyMoveOrOptionCopyGesture: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("planner-grid"))
            .onChanged { value in
                guard !isEditing else { return }
                let isOption: Bool
                if let captured = activeDragStartedWithOption {
                    isOption = captured
                } else {
                    isOption = NSEvent.modifierFlags.contains(.option)
                    activeDragStartedWithOption = isOption
                    activeDragStartY = value.startLocation.y
                }
                let deltaY = value.location.y - (activeDragStartY ?? value.startLocation.y)
                onMoveChanged(deltaY, value.location.y, isOption)
            }
            .onEnded { value in
                guard !isEditing else { return }
                let wasActive = activeDragStartedWithOption != nil
                activeDragStartedWithOption = nil
                activeDragStartY = nil
                guard wasActive else { return }
                onMoveEnded(value.location.y)
            }
    }

    private var compactRangeText: String {
        TimeFormatters.compactRangeWithMinutes(from: displayRange.start, to: displayRange.end)
    }
}
