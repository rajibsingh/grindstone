import SwiftUI

/// Renders a tracked Task block on the Planner timeline in its Task's current color,
/// with inline Pause bands, live growth when active, and top/bottom edge resizing + edit/delete
/// actions for completed sessions.
struct PomodoroBlockView: View {
    let block: PlannerTrackedBlock
    let displayRange: TimeRange
    let tasks: [TaskDescriptor]
    let pauseColor: Color
    let blockHeight: CGFloat
    let onSaveEdits: (_ task: TaskDescriptor?, _ notes: String) -> Void
    let onDelete: () -> Void
    let onResizeChanged: (_ edge: ManualBlockResizeEdge, _ targetY: CGFloat) -> Void
    let onResizeEnded: (_ edge: ManualBlockResizeEdge, _ targetY: CGFloat) -> Void

    @State private var isInspectorPresented = false
    @State private var isHovered = false

    private var taskColor: Color {
        block.colorRGBA.color
    }

    private var totalDuration: TimeInterval {
        max(1, block.end.timeIntervalSince(block.start))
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
                    taskColor.opacity(block.isLive ? 0.85 : (isHovered ? 0.8 : 0.55)),
                    lineWidth: block.isLive ? 1.5 : 1
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            isInspectorPresented = true
        }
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
                    isInspectorPresented = true
                }
                Divider()
                Button("Delete Session", role: .destructive) {
                    onDelete()
                }
            }
        }
        .help("\(block.taskName) · \(compactRangeText)")
        .popover(isPresented: $isInspectorPresented, arrowEdge: .trailing) {
            PomodoroSessionInspectorPopover(
                block: block,
                tasks: tasks,
                pauseColor: pauseColor,
                onSave: onSaveEdits,
                onDelete: onDelete,
                onDismiss: { isInspectorPresented = false }
            )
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
        let color = segment.kind == .pause ? pauseColor : taskColor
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
            HStack(spacing: 5) {
                Text(block.taskName)
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if isHovered && !block.isLive {
                    hoverActionButtons
                } else {
                    Text(compactRangeText)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(block.taskName)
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
                                    .fill((block.isPaused ? pauseColor : taskColor).opacity(0.22))
                            )
                            .foregroundStyle(block.isPaused ? pauseColor : taskColor)
                    }

                    Spacer(minLength: 4)

                    if isHovered && !block.isLive {
                        hoverActionButtons
                    }
                }

                Text(compactRangeText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
    }

    private var hoverActionButtons: some View {
        HStack(spacing: 4) {
            Button {
                isInspectorPresented = true
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.plain)
            .help("Edit session")

            Button(action: onDelete) {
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
