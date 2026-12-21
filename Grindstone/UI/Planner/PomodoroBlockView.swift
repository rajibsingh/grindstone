import SwiftUI

/// Renders a tracked Activity block on the Planner timeline in its Activity's current color,
/// with inline Pause bands, live growth when active, and full drag-move, top/bottom edge resizing,
/// selection, exact-time editing, and delete actions for completed sessions.
struct PomodoroBlockView: View {
    let block: PlannerTrackedBlock
    let ownedTasks: [ManualBlockOwnedTask]
    let displayRange: TimeRange
    let activities: [ActivityDescriptor]
    let pauseColor: Color
    let blockHeight: CGFloat
    let isSelected: Bool
    let dayStart: Date
    let dayEnd: Date
    let occupiedRanges: [TimeRange]
    let onSelect: () -> Void
    let onSaveEdits: (_ activity: ActivityDescriptor?, _ notes: String, _ startedAt: Date, _ endedAt: Date) -> Void
    let onDropTask: (TaskDragPayload) -> Void
    let onUnlinkTask: (ManualBlockOwnedTask) -> Void
    let onRequestDelete: () -> Void
    let onMoveChanged: (_ dragDeltaY: CGFloat) -> Void
    let onMoveEnded: () -> Void
    let onResizeChanged: (_ edge: ManualBlockResizeEdge, _ targetY: CGFloat) -> Void
    let onResizeEnded: () -> Void

    @State private var isInspectorPresented = false
    @State private var isHovered = false
    @State private var isDropTargeted = false
    @State private var activeDragStartY: CGFloat?

    private var activityColor: Color {
        block.colorRGBA.color
    }

    private var totalDuration: TimeInterval {
        max(1, block.end.timeIntervalSince(block.start))
    }

    private var showShortBlockActionPill: Bool {
        !block.isLive && blockHeight < 18 && (isHovered || isSelected)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            segmentsBackground

            contentOverlay
                .padding(.leading, 10)
                .padding(.trailing, 8)
                .padding(.vertical, blockHeight < 24 ? 1 : 4)
        }
        .frame(maxWidth: .infinity)
        .frame(height: max(8, blockHeight))
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(
                    isDropTargeted
                        ? activityColor
                        : (isSelected && !block.isLive
                            ? Color.accentColor.opacity(0.95)
                            : activityColor.opacity(block.isLive ? 0.85 : (isHovered ? 0.8 : 0.55))),
                    lineWidth: isDropTargeted ? 2.25 : ((isSelected && !block.isLive) ? 1.75 : (block.isLive ? 1.5 : 1))
                )
        )
        .overlay(alignment: .trailing) {
            if showShortBlockActionPill {
                hoverActionButtons
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(.regularMaterial)
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(.separator.opacity(0.6), lineWidth: 0.75)
                    )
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
                if !block.isLive {
                    onSelect()
                    isInspectorPresented = true
                }
            }
        )
        .onTapGesture {
            if block.isLive {
                isInspectorPresented = true
            } else {
                onSelect()
            }
        }
        .gesture(bodyMoveGesture)
        .overlay(alignment: .top) {
            if !block.isLive {
                TimelineResizeHandle(
                    edge: .top,
                    isEnabled: true,
                    onChanged: onResizeChanged,
                    onEnded: onResizeEnded
                )
            }
        }
        .overlay(alignment: .bottom) {
            if !block.isLive {
                TimelineResizeHandle(
                    edge: .bottom,
                    isEnabled: true,
                    onChanged: onResizeChanged,
                    onEnded: onResizeEnded
                )
            }
        }
        .contextMenu {
            if !block.isLive {
                Button("Edit Session…") {
                    onSelect()
                    isInspectorPresented = true
                }
                Divider()
                Button("Delete Session", role: .destructive) {
                    onRequestDelete()
                }
            }
        }
        .help("\(block.activityName) · \(compactRangeText)")
        .popover(isPresented: $isInspectorPresented, arrowEdge: .trailing) {
            PomodoroSessionInspectorPopover(
                block: block,
                ownedTasks: ownedTasks,
                activities: activities,
                pauseColor: pauseColor,
                dayStart: dayStart,
                dayEnd: dayEnd,
                occupiedRanges: occupiedRanges,
                onSave: onSaveEdits,
                onUnlinkTask: onUnlinkTask,
                onRequestDelete: onRequestDelete,
                onDismiss: { isInspectorPresented = false }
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

    private var bodyMoveGesture: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("planner-grid"))
            .onChanged { value in
                guard !block.isLive else { return }
                if activeDragStartY == nil {
                    activeDragStartY = value.startLocation.y
                    onSelect()
                }
                let deltaY = value.location.y - (activeDragStartY ?? value.startLocation.y)
                onMoveChanged(deltaY)
            }
            .onEnded { _ in
                guard !block.isLive else { return }
                let wasActive = activeDragStartY != nil
                activeDragStartY = nil
                guard wasActive else { return }
                onMoveEnded()
            }
    }

    private var segmentsBackground: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                ForEach(block.segments) { segment in
                    let fraction = max(0, segment.duration / totalDuration)
                    let segHeight = max(1, geo.size.height * fraction)
                    segmentSlice(segment)
                        .frame(width: geo.size.width, height: segHeight)
                }
            }
        }
    }

    @ViewBuilder
    private func segmentSlice(_ segment: PlannerBlockSegment) -> some View {
        let color = segment.kind == .pause ? pauseColor : activityColor
        HStack(spacing: 0) {
            Rectangle()
                .fill(color)
                .frame(width: 4)

            Rectangle()
                .fill(color.opacity(segment.kind == .pause ? 0.38 : 0.24))
        }
    }

    @ViewBuilder
    private var contentOverlay: some View {
        if blockHeight < 13 {
            EmptyView()
        } else if blockHeight < 22 {
            compactRow
        } else {
            standardRow
        }
    }

    private var compactRow: some View {
        HStack(spacing: 5) {
            Text(block.activityName)
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(.primary)
                .lineLimit(1)
            if !ownedTasks.isEmpty {
                BlockOwnedTasksBadge(count: ownedTasks.count, tint: activityColor, fontSize: 8.5)
            }
            Spacer(minLength: 4)
            if (isHovered || isSelected) && !block.isLive && !showShortBlockActionPill {
                hoverActionButtons
            } else {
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
                Text(block.activityName)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if block.isLive {
                    Text(block.isPaused ? "Paused" : "Live")
                        .font(.system(size: 9, weight: .semibold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            Capsule()
                                .fill((block.isPaused ? pauseColor : activityColor).opacity(0.22))
                        )
                        .foregroundStyle(block.isPaused ? pauseColor : activityColor)
                }

                Spacer(minLength: 4)

                if (isHovered || isSelected) && !block.isLive {
                    hoverActionButtons
                }
            }

            HStack(spacing: 5) {
                Text(compactRangeText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)

                if !ownedTasks.isEmpty && blockHeight < 52 {
                    BlockOwnedTasksBadge(count: ownedTasks.count, tint: activityColor)
                }
            }

            if !ownedTasks.isEmpty && blockHeight >= 52 {
                BlockOwnedTasksInlineList(
                    ownedTasks: ownedTasks,
                    maxVisible: blockHeight >= 86 ? 3 : 1
                )
            }
        }
    }

    private var hoverActionButtons: some View {
        HStack(spacing: 4) {
            Button {
                onSelect()
                isInspectorPresented = true
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.plain)
            .help("Edit session")

            Button(action: onRequestDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.plain)
            .help("Delete session")
        }
    }

    private var compactRangeText: String {
        TimeFormatters.compactRangeWithMinutes(from: displayRange.start, to: displayRange.end)
    }
}
