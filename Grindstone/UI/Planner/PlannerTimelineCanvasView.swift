import SwiftUI

enum PlannerSelection: Equatable, Hashable {
    case manual(UUID)
    case session(UUID)
}

/// Groups timeline mutation callbacks passed from `PlannerWindowView` into `PlannerTimelineCanvasView`.
struct PlannerCanvasActions {
    let createManualBlock: (_ start: Date, _ end: Date) -> ManualTimeBlockRecord
    let requestCreateTrackedSession: (_ preferredStart: Date) -> Void
    let updateManualBlock: (_ id: UUID, _ title: String, _ areaID: UUID?, _ notes: String, _ start: Date, _ end: Date) -> Void
    let updateManualBlockRange: (_ id: UUID, _ start: Date, _ end: Date) -> Void
    let deleteManualBlock: (_ id: UUID) -> Void
    let commitCopiedBlock: (_ source: ManualTimeBlockRecord, _ start: Date, _ end: Date) -> Void
    let updateTrackedSession: (_ id: UUID, _ activity: ActivityDescriptor?, _ notes: String, _ startedAt: Date, _ endedAt: Date) -> Void
    let updateTrackedSessionRange: (_ id: UUID, _ start: Date, _ end: Date, _ shiftPauses: Bool) -> Void
    let requestDeleteTrackedSession: (_ block: PlannerTrackedBlock) -> Void
    let dropTaskOntoManualBlock: (_ payload: TaskDragPayload, _ block: ManualTimeBlockRecord) -> Void
    let dropTaskOntoTrackedBlock: (_ payload: TaskDragPayload, _ block: PlannerTrackedBlock) -> Void
    let dropTaskOntoEmptySpace: (_ payload: TaskDragPayload, _ cursorTime: Date) -> Void
    let unlinkOwnedTask: (_ owned: ManualBlockOwnedTask) -> Void
}

private enum ActiveCanvasDrag {
    case none
    case creating(anchor: Date, preview: TimeRange?)
    case manualEdit(id: UUID, range: TimeRange)
    case trackedEdit(id: UUID, range: TimeRange, isMove: Bool)
    case optionCopy(source: ManualTimeBlockRecord)
}

/// Interactive 24-hour timeline canvas composing the grid, tracked Activity blocks, manual blocks,
/// drag-to-create selection box, floating copy-snap overlay, and canvas keyboard shortcuts.
struct PlannerTimelineCanvasView: View {
    let coordinator: AppCoordinator
    let dayStart: Date
    let dayEnd: Date
    let now: Date
    let trackedBlocks: [PlannerTrackedBlock]
    let manualBlocks: [ManualTimeBlockRecord]
    let ownedTasksByBlockID: [UUID: [ManualBlockOwnedTask]]
    let activities: [ActivityDescriptor]
    let areasByID: [UUID: AreaDescriptor]
    let pauseColor: Color
    @Binding var selectedItem: PlannerSelection?
    @Binding var editingBlockID: UUID?
    @Binding var newlyCreatedBlockID: UUID?
    @Binding var floatingCopySource: ManualTimeBlockRecord?
    @Binding var clipboardBlock: ManualTimeBlockRecord?
    let actions: PlannerCanvasActions

    @State private var activeDrag: ActiveCanvasDrag = .none
    @State private var emptySpaceHoverY: CGFloat?
    @State private var floatingCursorY: CGFloat?

    private var allOccupiedRanges: [TimeRange] {
        trackedBlocks.map(\.timeRange) + manualBlocks.map(\.timeRange)
    }

    private var optionDragCopySource: ManualTimeBlockRecord? {
        if case .optionCopy(let source) = activeDrag { return source }
        return nil
    }

    private var creationPreviewRange: TimeRange? {
        if case .creating(_, let preview) = activeDrag { return preview }
        return nil
    }

    private func occupiedRanges(excludingManualID excludedID: UUID) -> [TimeRange] {
        trackedBlocks.map(\.timeRange) + manualBlocks
            .filter { $0.id != excludedID }
            .map(\.timeRange)
    }

    private func occupiedRanges(excludingSessionID excludedID: UUID) -> [TimeRange] {
        trackedBlocks
            .filter { $0.sessionID != excludedID }
            .map(\.timeRange)
            + manualBlocks.map(\.timeRange)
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
                        sourceAreaColor: activeCopy.resolvedArea(areasByID: areasByID)?.color,
                        isInteractiveOverlay: floatingCopySource != nil,
                        dayStart: dayStart,
                        dayEnd: dayEnd,
                        now: now,
                        occupiedRanges: allOccupiedRanges,
                        cursorY: $floatingCursorY,
                        onCommit: { source, start, end in
                            actions.commitCopiedBlock(source, start, end)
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
        .background(
            PlannerCanvasShortcuts(
                manualBlocks: manualBlocks,
                trackedBlocks: trackedBlocks,
                selectedItem: $selectedItem,
                editingBlockID: $editingBlockID,
                floatingCopySource: $floatingCopySource,
                clipboardBlock: $clipboardBlock,
                floatingCursorY: $floatingCursorY,
                onDeleteManualBlock: actions.deleteManualBlock,
                onRequestDeleteTrackedSession: actions.requestDeleteTrackedSession
            )
        )
    }

    // MARK: - Drag-to-Create Empty Space Layer

    private var creationBackgroundLayer: some View {
        Color.clear
            .contentShape(Rectangle())
            .onContinuousHover(coordinateSpace: .named("planner-grid")) { phase in
                if case .active(let location) = phase {
                    emptySpaceHoverY = location.y
                }
            }
            .onTapGesture {
                selectedItem = nil
                editingBlockID = nil
            }
            .contextMenu {
                let targetDate = emptySpaceHoverY.map {
                    PlannerTimelineMetrics.date(forY: $0, dayStart: dayStart)
                } ?? ((now >= dayStart && now < dayEnd) ? now : dayStart.addingTimeInterval(9 * 3600))

                Button("Add Timed Session Here…") {
                    actions.requestCreateTrackedSession(targetDate)
                }
                .disabled(activities.isEmpty)

                Button("Add Manual Block Here") {
                    if let range = PlannerCollisionResolver.suggestedOpenRange(
                        preferredStart: targetDate,
                        preferredDuration: 30 * 60,
                        occupied: allOccupiedRanges,
                        dayStart: dayStart,
                        dayEnd: dayEnd,
                        minimumDuration: PlannerCollisionResolver.minimumBlockDuration
                    ) {
                        let created = actions.createManualBlock(range.start, range.end)
                        selectedItem = .manual(created.id)
                        newlyCreatedBlockID = created.id
                        editingBlockID = created.id
                    }
                }
            }
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named("planner-grid"))
                    .onChanged { value in
                        guard floatingCopySource == nil else { return }
                        editingBlockID = nil
                        let anchor: Date
                        if case .creating(let existingAnchor, _) = activeDrag {
                            anchor = existingAnchor
                        } else {
                            anchor = PlannerTimelineMetrics.date(forY: value.startLocation.y, dayStart: dayStart)
                        }
                        let current = PlannerTimelineMetrics.date(forY: value.location.y, dayStart: dayStart)
                        let preview = PlannerCollisionResolver.clampedCreationRange(
                            anchor: anchor,
                            current: current,
                            occupied: allOccupiedRanges,
                            dayStart: dayStart,
                            dayEnd: dayEnd
                        )
                        activeDrag = .creating(anchor: anchor, preview: preview)
                    }
                    .onEnded { _ in
                        if case .creating(_, let range?) = activeDrag {
                            let created = actions.createManualBlock(range.start, range.end)
                            selectedItem = .manual(created.id)
                            newlyCreatedBlockID = created.id
                            editingBlockID = created.id
                        }
                        activeDrag = .none
                    }
            )
            .dropDestination(for: String.self) { droppedStrings, location in
                guard let first = droppedStrings.first,
                      let payload = TaskDragPayload.decode(from: first) else {
                    return false
                }
                let cursorTime = PlannerTimelineMetrics.date(forY: location.y, dayStart: dayStart)
                actions.dropTaskOntoEmptySpace(payload, cursorTime)
                return true
            }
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
            let effectiveRange = activeTrackedRange(for: block) ?? block.timeRange
            let topY = PlannerTimelineMetrics.yPosition(for: effectiveRange.start, dayStart: dayStart)
            let height = max(8, PlannerTimelineMetrics.yPosition(for: effectiveRange.end, dayStart: dayStart) - topY)
            let isSelected = block.sessionID.map { selectedItem == .session($0) } ?? false
            let otherOccupied = block.sessionID.map { occupiedRanges(excludingSessionID: $0) } ?? allOccupiedRanges
            let blockOwnerID = block.sessionID ?? block.liveBlock?.sessionID

            PomodoroBlockView(
                block: block,
                ownedTasks: blockOwnerID.flatMap { ownedTasksByBlockID[$0] } ?? [],
                displayRange: effectiveRange,
                activities: activities,
                pauseColor: pauseColor,
                blockHeight: height,
                isSelected: isSelected,
                dayStart: dayStart,
                dayEnd: dayEnd,
                occupiedRanges: otherOccupied,
                onSelect: {
                    if let sessionID = block.sessionID {
                        selectedItem = .session(sessionID)
                        editingBlockID = nil
                    }
                },
                onSaveEdits: { updatedActivity, updatedNotes, updatedStart, updatedEnd in
                    if let sessionID = block.sessionID {
                        actions.updateTrackedSession(sessionID, updatedActivity, updatedNotes, updatedStart, updatedEnd)
                    }
                },
                onDropTask: { payload in
                    actions.dropTaskOntoTrackedBlock(payload, block)
                },
                onUnlinkTask: { owned in
                    actions.unlinkOwnedTask(owned)
                },
                onRequestDelete: {
                    actions.requestDeleteTrackedSession(block)
                },
                onMoveChanged: { deltaY in
                    handleTrackedMoveChanged(block: block, deltaY: deltaY)
                },
                onMoveEnded: {
                    commitTrackedDragIfMatching(block: block)
                },
                onResizeChanged: { edge, targetY in
                    handleTrackedResizeChanged(block: block, edge: edge, targetY: targetY)
                },
                onResizeEnded: {
                    commitTrackedDragIfMatching(block: block)
                }
            )
            .padding(.horizontal, 4)
            .offset(y: topY)
        }
    }

    private var manualBlocksLayer: some View {
        ForEach(manualBlocks) { block in
            let effectiveRange = activeManualRange(for: block) ?? block.timeRange
            let topY = PlannerTimelineMetrics.yPosition(for: effectiveRange.start, dayStart: dayStart)
            let height = max(12, PlannerTimelineMetrics.yPosition(for: effectiveRange.end, dayStart: dayStart) - topY)
            let otherOccupied = occupiedRanges(excludingManualID: block.id)

            ManualBlockView(
                coordinator: coordinator,
                block: block,
                area: block.resolvedArea(areasByID: areasByID),
                ownedTasks: ownedTasksByBlockID[block.id] ?? [],
                displayRange: effectiveRange,
                blockHeight: height,
                isSelected: selectedItem == .manual(block.id),
                isEditing: editingBlockID == block.id,
                isNewlyCreated: newlyCreatedBlockID == block.id,
                dayStart: dayStart,
                dayEnd: dayEnd,
                occupiedRanges: otherOccupied,
                onSelect: {
                    selectedItem = .manual(block.id)
                    if editingBlockID != block.id {
                        editingBlockID = nil
                    }
                },
                onBeginEdit: {
                    selectedItem = .manual(block.id)
                    newlyCreatedBlockID = nil
                    editingBlockID = block.id
                },
                onDismissEdit: {
                    if editingBlockID == block.id { editingBlockID = nil }
                    if newlyCreatedBlockID == block.id { newlyCreatedBlockID = nil }
                },
                onSaveEdits: { updatedTitle, updatedAreaID, updatedNotes, updatedStart, updatedEnd in
                    actions.updateManualBlock(block.id, updatedTitle, updatedAreaID, updatedNotes, updatedStart, updatedEnd)
                    if editingBlockID == block.id { editingBlockID = nil }
                    if newlyCreatedBlockID == block.id { newlyCreatedBlockID = nil }
                },
                onDropTask: { payload in
                    actions.dropTaskOntoManualBlock(payload, block)
                },
                onUnlinkTask: { owned in
                    actions.unlinkOwnedTask(owned)
                },
                onCopy: { beginFloatingCopy(from: block) },
                onDelete: {
                    if selectedItem == .manual(block.id) { selectedItem = nil }
                    if editingBlockID == block.id { editingBlockID = nil }
                    actions.deleteManualBlock(block.id)
                },
                onMoveChanged: { deltaY, cursorY, isOptionPressed in
                    handleManualMoveChanged(block: block, deltaY: deltaY, cursorY: cursorY, isOptionPressed: isOptionPressed)
                },
                onMoveEnded: { cursorY in
                    handleManualMoveEnded(block: block, cursorY: cursorY)
                },
                onResizeChanged: { edge, targetY in
                    let targetDate = PlannerTimelineMetrics.date(forY: targetY, dayStart: dayStart)
                    let resolved = PlannerCollisionResolver.clampedResizeRange(
                        original: block.timeRange,
                        edge: edge,
                        target: targetDate,
                        occupied: otherOccupied,
                        dayStart: dayStart,
                        dayEnd: dayEnd
                    )
                    activeDrag = .manualEdit(id: block.id, range: resolved)
                },
                onResizeEnded: {
                    if case .manualEdit(let id, let resolved) = activeDrag, id == block.id {
                        actions.updateManualBlockRange(block.id, resolved.start, resolved.end)
                    }
                    activeDrag = .none
                }
            )
            .padding(.horizontal, 4)
            .offset(y: topY)
        }
    }

    // MARK: - Interaction Helpers

    private func activeTrackedRange(for block: PlannerTrackedBlock) -> TimeRange? {
        guard let sessionID = block.sessionID,
              case .trackedEdit(let id, let range, _) = activeDrag,
              id == sessionID else { return nil }
        return range
    }

    private func activeManualRange(for block: ManualTimeBlockRecord) -> TimeRange? {
        guard case .manualEdit(let id, let range) = activeDrag, id == block.id else { return nil }
        return range
    }

    private func beginFloatingCopy(from block: ManualTimeBlockRecord) {
        clipboardBlock = block
        floatingCopySource = block
        editingBlockID = nil
    }

    private func handleTrackedMoveChanged(block: PlannerTrackedBlock, deltaY: CGFloat) {
        guard let sessionID = block.sessionID else { return }
        let deltaSeconds = PlannerTimelineMetrics.seconds(forDeltaY: deltaY)
        let proposedStart = block.start.addingTimeInterval(deltaSeconds)
        if let resolved = PlannerCollisionResolver.clampedMoveRange(
            duration: block.timeRange.duration,
            proposedStart: proposedStart,
            occupied: occupiedRanges(excludingSessionID: sessionID),
            dayStart: dayStart,
            dayEnd: dayEnd,
            minimumDuration: PlannerCollisionResolver.minimumTrackedResizeDuration
        ) {
            activeDrag = .trackedEdit(id: sessionID, range: resolved, isMove: true)
        }
    }

    private func handleTrackedResizeChanged(block: PlannerTrackedBlock, edge: ManualBlockResizeEdge, targetY: CGFloat) {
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
        activeDrag = .trackedEdit(id: sessionID, range: resolved, isMove: false)
    }

    private func commitTrackedDragIfMatching(block: PlannerTrackedBlock) {
        if let sessionID = block.sessionID,
           case .trackedEdit(let id, let resolved, let isMove) = activeDrag,
           id == sessionID {
            actions.updateTrackedSessionRange(sessionID, resolved.start, resolved.end, isMove)
        }
        activeDrag = .none
    }

    private func handleManualMoveChanged(
        block: ManualTimeBlockRecord,
        deltaY: CGFloat,
        cursorY: CGFloat,
        isOptionPressed: Bool
    ) {
        if isOptionPressed {
            if case .optionCopy = activeDrag {
                // Keep existing copy source
            } else {
                activeDrag = .optionCopy(source: block)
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
            activeDrag = .manualEdit(id: block.id, range: resolved)
        }
    }

    private func handleManualMoveEnded(block: ManualTimeBlockRecord, cursorY: CGFloat) {
        switch activeDrag {
        case .optionCopy(let source):
            let cursorDate = PlannerTimelineMetrics.date(forY: cursorY, dayStart: dayStart)
            if let snapped = PlannerCollisionResolver.floatingSnapRange(
                duration: source.durationInterval,
                cursorTime: cursorDate,
                occupied: allOccupiedRanges,
                dayStart: dayStart,
                dayEnd: dayEnd
            ) {
                actions.commitCopiedBlock(source, snapped.start, snapped.end)
            }
            floatingCursorY = nil

        case .manualEdit(let id, let resolved) where id == block.id:
            actions.updateManualBlockRange(block.id, resolved.start, resolved.end)

        default:
            break
        }
        activeDrag = .none
    }
}

/// Hidden canvas keyboard shortcut responder (`⌘C`, `⌘V`, `Delete`, `Esc`).
private struct PlannerCanvasShortcuts: View {
    let manualBlocks: [ManualTimeBlockRecord]
    let trackedBlocks: [PlannerTrackedBlock]
    @Binding var selectedItem: PlannerSelection?
    @Binding var editingBlockID: UUID?
    @Binding var floatingCopySource: ManualTimeBlockRecord?
    @Binding var clipboardBlock: ManualTimeBlockRecord?
    @Binding var floatingCursorY: CGFloat?
    let onDeleteManualBlock: (_ id: UUID) -> Void
    let onRequestDeleteTrackedSession: (_ block: PlannerTrackedBlock) -> Void

    var body: some View {
        Group {
            if editingBlockID == nil {
                Button("") {
                    if case .manual(let selectedID) = selectedItem,
                       let block = manualBlocks.first(where: { $0.id == selectedID }) {
                        clipboardBlock = block
                    }
                }
                .keyboardShortcut("c", modifiers: .command)

                Button("") {
                    if let copied = clipboardBlock {
                        floatingCopySource = copied
                    } else if case .manual(let selectedID) = selectedItem,
                              let block = manualBlocks.first(where: { $0.id == selectedID }) {
                        clipboardBlock = block
                        floatingCopySource = block
                        editingBlockID = nil
                    }
                }
                .keyboardShortcut("v", modifiers: .command)

                Button("") {
                    switch selectedItem {
                    case .manual(let selectedID):
                        onDeleteManualBlock(selectedID)
                        selectedItem = nil
                    case .session(let sessionID):
                        if let block = trackedBlocks.first(where: { $0.sessionID == sessionID && !$0.isLive }) {
                            onRequestDeleteTrackedSession(block)
                        }
                    case nil:
                        break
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
                    selectedItem = nil
                }
            }
            .keyboardShortcut(.escape, modifiers: [])
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .allowsHitTesting(false)
    }
}
