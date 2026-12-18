import SwiftUI

/// Interactive 24-hour timeline canvas composing the grid, tracked Task blocks, manual blocks,
/// drag-to-create selection box, floating copy-snap overlay, and canvas keyboard shortcuts.
struct PlannerTimelineCanvasView: View {
    let dayStart: Date
    let dayEnd: Date
    let now: Date
    let trackedBlocks: [PlannerTrackedBlock]
    let manualBlocks: [ManualTimeBlockRecord]
    let tasks: [TaskDescriptor]
    let pauseColor: Color
    @Binding var selectedBlockID: UUID?
    @Binding var editingBlockID: UUID?
    @Binding var newlyCreatedBlockID: UUID?
    @Binding var floatingCopySource: ManualTimeBlockRecord?
    @Binding var clipboardBlock: ManualTimeBlockRecord?

    let onCreateManualBlock: (_ start: Date, _ end: Date) -> ManualTimeBlockRecord
    let onUpdateManualBlockTitle: (_ id: UUID, _ title: String) -> Void
    let onUpdateManualBlockRange: (_ id: UUID, _ start: Date, _ end: Date) -> Void
    let onDeleteManualBlock: (_ id: UUID) -> Void
    let onCommitCopiedBlock: (_ title: String, _ start: Date, _ end: Date) -> Void
    let onUpdateTrackedSession: (_ id: UUID, _ task: TaskDescriptor?, _ notes: String) -> Void
    let onUpdateTrackedSessionRange: (_ id: UUID, _ start: Date, _ end: Date) -> Void
    let onDeleteTrackedSession: (_ id: UUID) -> Void

    @State private var creationAnchorDate: Date?
    @State private var creationPreviewRange: TimeRange?

    @State private var activeManualEditID: UUID?
    @State private var activeManualEditRange: TimeRange?

    @State private var activeTrackedResizeID: UUID?
    @State private var activeTrackedResizeRange: TimeRange?

    @State private var floatingCursorY: CGFloat?
    @State private var optionDragCopySource: ManualTimeBlockRecord?

    private var allOccupiedRanges: [TimeRange] {
        trackedBlocks.map(\.timeRange) + manualBlocks.map { TimeRange(start: $0.startedAt, end: $0.endedAt) }
    }

    private func occupiedRanges(excludingManualID excludedID: UUID) -> [TimeRange] {
        trackedBlocks.map(\.timeRange) + manualBlocks
            .filter { $0.id != excludedID }
            .map { TimeRange(start: $0.startedAt, end: $0.endedAt) }
    }

    private func occupiedRanges(excludingSessionID excludedID: UUID) -> [TimeRange] {
        trackedBlocks
            .filter { $0.sessionID != excludedID }
            .map(\.timeRange)
            + manualBlocks.map { TimeRange(start: $0.startedAt, end: $0.endedAt) }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            PlannerHourGutterView()

            ZStack(alignment: .topLeading) {
                PlannerGridLinesView()
                creationBackgroundLayer
                trackedBlocksLayer
                manualBlocksLayer
                creationPreviewLayer
                PlannerCurrentTimeLineView(now: now, dayStart: dayStart, dayEnd: dayEnd)

                if let activeCopy = floatingCopySource ?? optionDragCopySource {
                    PlannerFloatingCopyOverlay(
                        sourceBlock: activeCopy,
                        isInteractiveOverlay: floatingCopySource != nil,
                        dayStart: dayStart,
                        dayEnd: dayEnd,
                        now: now,
                        occupiedRanges: allOccupiedRanges,
                        cursorY: $floatingCursorY,
                        onCommit: { title, start, end in
                            onCommitCopiedBlock(title, start, end)
                            floatingCopySource = nil
                            floatingCursorY = nil
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: PlannerTimelineMetrics.totalHeight, alignment: .topLeading)
            .coordinateSpace(name: "planner-grid")
            .padding(.trailing, 14)
        }
        .padding(.vertical, 14)
        .background(hiddenShortcutButtons)
    }

    // MARK: - Drag-to-Create Empty Space Layer

    private var creationBackgroundLayer: some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture {
                selectedBlockID = nil
                editingBlockID = nil
            }
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named("planner-grid"))
                    .onChanged { value in
                        guard floatingCopySource == nil else { return }
                        editingBlockID = nil
                        let anchor = creationAnchorDate
                            ?? PlannerTimelineMetrics.date(forY: value.startLocation.y, dayStart: dayStart)
                        if creationAnchorDate == nil {
                            creationAnchorDate = anchor
                        }
                        let current = PlannerTimelineMetrics.date(forY: value.location.y, dayStart: dayStart)
                        creationPreviewRange = PlannerCollisionResolver.clampedCreationRange(
                            anchor: anchor,
                            current: current,
                            occupied: allOccupiedRanges,
                            dayStart: dayStart,
                            dayEnd: dayEnd
                        )
                    }
                    .onEnded { _ in
                        if let range = creationPreviewRange {
                            let created = onCreateManualBlock(range.start, range.end)
                            selectedBlockID = created.id
                            newlyCreatedBlockID = created.id
                            editingBlockID = created.id
                        }
                        creationAnchorDate = nil
                        creationPreviewRange = nil
                    }
            )
    }

    @ViewBuilder
    private var creationPreviewLayer: some View {
        if let range = creationPreviewRange {
            let topY = PlannerTimelineMetrics.yPosition(for: range.start, dayStart: dayStart)
            let height = max(12, PlannerTimelineMetrics.yPosition(for: range.end, dayStart: dayStart) - topY)
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.accentColor.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(
                            Color.accentColor.opacity(0.85),
                            style: StrokeStyle(lineWidth: 1.5, dash: [5, 3])
                        )
                )
                .overlay(alignment: .topLeading) {
                    Text(TimeFormatters.compactRangeWithMinutes(from: range.start, to: range.end))
                        .font(.caption2)
                        .fontWeight(.medium)
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                }
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .padding(.horizontal, 4)
                .offset(y: topY)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Tracked & Manual Block Layers

    private var trackedBlocksLayer: some View {
        ForEach(trackedBlocks) { block in
            let effectiveRange: TimeRange = (
                block.sessionID != nil && activeTrackedResizeID == block.sessionID
                    ? activeTrackedResizeRange
                    : nil
            ) ?? block.timeRange
            let topY = PlannerTimelineMetrics.yPosition(for: effectiveRange.start, dayStart: dayStart)
            let height = max(8, PlannerTimelineMetrics.yPosition(for: effectiveRange.end, dayStart: dayStart) - topY)

            PomodoroBlockView(
                block: block,
                displayRange: effectiveRange,
                tasks: tasks,
                pauseColor: pauseColor,
                blockHeight: height,
                onSaveEdits: { updatedTask, updatedNotes in
                    if let sessionID = block.sessionID {
                        onUpdateTrackedSession(sessionID, updatedTask, updatedNotes)
                    }
                },
                onDelete: {
                    if let sessionID = block.sessionID {
                        onDeleteTrackedSession(sessionID)
                    }
                },
                onResizeChanged: { edge, targetY in
                    guard let sessionID = block.sessionID else { return }
                    let targetDate = PlannerTimelineMetrics.date(forY: targetY, dayStart: dayStart)
                    let resolved = PlannerCollisionResolver.clampedResizeRange(
                        original: block.timeRange,
                        edge: edge,
                        target: targetDate,
                        occupied: occupiedRanges(excludingSessionID: sessionID),
                        dayStart: dayStart,
                        dayEnd: dayEnd,
                        minimumDuration: PlannerCollisionResolver.minimumTrackedResizeDuration
                    )
                    activeTrackedResizeID = sessionID
                    activeTrackedResizeRange = resolved
                },
                onResizeEnded: { _, _ in
                    if let sessionID = block.sessionID,
                       activeTrackedResizeID == sessionID,
                       let resolved = activeTrackedResizeRange {
                        onUpdateTrackedSessionRange(sessionID, resolved.start, resolved.end)
                    }
                    activeTrackedResizeID = nil
                    activeTrackedResizeRange = nil
                }
            )
            .padding(.horizontal, 4)
            .offset(y: topY)
        }
    }

    private var manualBlocksLayer: some View {
        ForEach(manualBlocks) { block in
            let effectiveRange: TimeRange = (activeManualEditID == block.id ? activeManualEditRange : nil)
                ?? TimeRange(start: block.startedAt, end: block.endedAt)
            let topY = PlannerTimelineMetrics.yPosition(for: effectiveRange.start, dayStart: dayStart)
            let height = max(12, PlannerTimelineMetrics.yPosition(for: effectiveRange.end, dayStart: dayStart) - topY)

            ManualBlockView(
                block: block,
                displayRange: effectiveRange,
                blockHeight: height,
                isSelected: selectedBlockID == block.id,
                isEditing: editingBlockID == block.id,
                isNewlyCreated: newlyCreatedBlockID == block.id,
                onSelect: {
                    selectedBlockID = block.id
                    if editingBlockID != block.id {
                        editingBlockID = nil
                    }
                },
                onBeginEdit: {
                    selectedBlockID = block.id
                    newlyCreatedBlockID = nil
                    editingBlockID = block.id
                },
                onCommitEdit: { updatedTitle in
                    onUpdateManualBlockTitle(block.id, updatedTitle)
                    if editingBlockID == block.id { editingBlockID = nil }
                    if newlyCreatedBlockID == block.id { newlyCreatedBlockID = nil }
                },
                onCopy: { beginFloatingCopy(from: block) },
                onDelete: {
                    if selectedBlockID == block.id { selectedBlockID = nil }
                    if editingBlockID == block.id { editingBlockID = nil }
                    onDeleteManualBlock(block.id)
                },
                onMoveChanged: { deltaY, cursorY, isOptionPressed in
                    handleManualMoveChanged(block: block, deltaY: deltaY, cursorY: cursorY, isOptionPressed: isOptionPressed)
                },
                onMoveEnded: { _, cursorY in
                    handleManualMoveEnded(block: block, cursorY: cursorY)
                },
                onResizeChanged: { edge, targetY in
                    let targetDate = PlannerTimelineMetrics.date(forY: targetY, dayStart: dayStart)
                    activeManualEditID = block.id
                    activeManualEditRange = PlannerCollisionResolver.clampedResizeRange(
                        original: TimeRange(start: block.startedAt, end: block.endedAt),
                        edge: edge,
                        target: targetDate,
                        occupied: occupiedRanges(excludingManualID: block.id),
                        dayStart: dayStart,
                        dayEnd: dayEnd
                    )
                },
                onResizeEnded: { _, _ in
                    if activeManualEditID == block.id, let resolved = activeManualEditRange {
                        onUpdateManualBlockRange(block.id, resolved.start, resolved.end)
                    }
                    activeManualEditID = nil
                    activeManualEditRange = nil
                }
            )
            .padding(.horizontal, 4)
            .offset(y: topY)
        }
    }

    // MARK: - Keyboard Shortcuts

    private var hiddenShortcutButtons: some View {
        Group {
            if editingBlockID == nil {
                Button("") {
                    if let selectedID = selectedBlockID,
                       let block = manualBlocks.first(where: { $0.id == selectedID }) {
                        clipboardBlock = block
                    }
                }
                .keyboardShortcut("c", modifiers: .command)

                Button("") {
                    if let copied = clipboardBlock {
                        floatingCopySource = copied
                    } else if let selectedID = selectedBlockID,
                              let block = manualBlocks.first(where: { $0.id == selectedID }) {
                        beginFloatingCopy(from: block)
                    }
                }
                .keyboardShortcut("v", modifiers: .command)

                Button("") {
                    if let selectedID = selectedBlockID {
                        onDeleteManualBlock(selectedID)
                        selectedBlockID = nil
                    }
                }
                .keyboardShortcut(.delete, modifiers: [])
            }

            Button("") {
                if floatingCopySource != nil {
                    floatingCopySource = nil
                    floatingCursorY = nil
                } else if editingBlockID != nil {
                    editingBlockID = nil
                } else {
                    selectedBlockID = nil
                }
            }
            .keyboardShortcut(.escape, modifiers: [])
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .allowsHitTesting(false)
    }

    // MARK: - Interaction Helpers

    private func beginFloatingCopy(from block: ManualTimeBlockRecord) {
        clipboardBlock = block
        floatingCopySource = block
        editingBlockID = nil
    }

    private func handleManualMoveChanged(
        block: ManualTimeBlockRecord,
        deltaY: CGFloat,
        cursorY: CGFloat,
        isOptionPressed: Bool
    ) {
        if isOptionPressed {
            if optionDragCopySource == nil {
                optionDragCopySource = block
                clipboardBlock = block
            }
            floatingCursorY = cursorY
            return
        }

        let deltaSeconds = PlannerTimelineMetrics.seconds(forDeltaY: deltaY)
        let proposedStart = block.startedAt.addingTimeInterval(deltaSeconds)
        if let resolved = PlannerCollisionResolver.clampedMoveRange(
            duration: block.durationInterval,
            proposedStart: proposedStart,
            occupied: occupiedRanges(excludingManualID: block.id),
            dayStart: dayStart,
            dayEnd: dayEnd
        ) {
            activeManualEditID = block.id
            activeManualEditRange = resolved
        }
    }

    private func handleManualMoveEnded(block: ManualTimeBlockRecord, cursorY: CGFloat) {
        if let source = optionDragCopySource {
            let cursorDate = PlannerTimelineMetrics.date(forY: cursorY, dayStart: dayStart)
            if let snapped = PlannerCollisionResolver.floatingSnapRange(
                duration: source.durationInterval,
                cursorTime: cursorDate,
                occupied: allOccupiedRanges,
                dayStart: dayStart,
                dayEnd: dayEnd
            ) {
                onCommitCopiedBlock(source.title, snapped.start, snapped.end)
            }
            optionDragCopySource = nil
            floatingCursorY = nil
        } else if activeManualEditID == block.id, let resolved = activeManualEditRange {
            onUpdateManualBlockRange(block.id, resolved.start, resolved.end)
            activeManualEditID = nil
            activeManualEditRange = nil
        }
    }
}
