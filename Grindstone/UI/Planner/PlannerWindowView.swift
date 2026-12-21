import SwiftUI

private struct NewTrackedSessionDraft: Identifiable {
    let id = UUID()
    let initialRange: TimeRange
    let dayStart: Date
    let dayEnd: Date
    let occupiedRanges: [TimeRange]
}

/// Embeddable 24-hour Planner panel placed directly below the Timer inside the main window.
/// Supports paging across previous and future days, full editing/creating/deleting of timed
/// and manual blocks, and refreshing on a lightweight 15-second cadence.
struct PlannerWindowView: View {
    let coordinator: AppCoordinator

    @State private var lastObservedToday: Date = Calendar.current.startOfDay(for: Date())
    @State private var selectedItem: PlannerSelection?
    @State private var editingBlockID: UUID?
    @State private var newlyCreatedBlockID: UUID?
    @State private var floatingCopySource: ManualTimeBlockRecord?
    @State private var clipboardBlock: ManualTimeBlockRecord?
    @State private var pendingDeleteSession: PlannerTrackedBlock?
    @State private var pendingTaskDropFitError: TaskDropFitError?
    @State private var newTrackedSessionDraft: NewTrackedSessionDraft?
    @State private var hasScrolledInitially = false

    private var displayedDay: Date {
        coordinator.plannerDisplayedDay
    }

    /// 15s cadence while a live session is active on Today; 60s when idle or off-Today (4x fewer wakeups).
    private var refreshInterval: TimeInterval {
        let isViewingToday = Calendar.current.isDate(displayedDay, inSameDayAs: lastObservedToday)
        return (isViewingToday && coordinator.timerEngine.hasActiveSession) ? 15 : 60
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: refreshInterval)) { context in
            let now = context.date
            let calendar = Calendar.current
            let dayBounds = calendar.dayBounds(for: displayedDay)
            let isViewingToday = calendar.isDate(displayedDay, inSameDayAs: now)

            // Observe mutations and phase transitions without observing per-second `elapsedSeconds`.
            let _ = coordinator.sessionsRevision
            let _ = coordinator.manualBlocksRevision
            let _ = coordinator.tasksRevision
            let _ = coordinator.areas
            let _ = coordinator.activities
            let _ = coordinator.timerEngine.runState
            let _ = coordinator.timerEngine.activePeriodStartedAt
            let _ = coordinator.timerEngine.selectedActivity

            let trackedBlocks = coordinator.plannerTrackedBlocks(forDay: displayedDay, now: now, calendar: calendar)
            let manualBlocks = coordinator.manualBlocks(onDay: displayedDay, calendar: calendar)
            let ownedTasksByBlockID = coordinator.ownedTasksByBlockID(for: manualBlocks, trackedBlocks: trackedBlocks)
            let allOccupied = trackedBlocks.map(\.timeRange) + manualBlocks.map(\.timeRange)
            let canvasActions = PlannerCanvasActions(
                createManualBlock: { start, end in
                    coordinator.createManualBlock(title: "Untitled", startedAt: start, endedAt: end)
                },
                requestCreateTrackedSession: { preferredStart in
                    openNewTrackedSessionSheet(
                        preferredStart: preferredStart,
                        dayBounds: dayBounds,
                        occupied: allOccupied
                    )
                },
                updateManualBlock: { id, title, areaID, notes, start, end in
                    coordinator.updateManualBlock(
                        id: id,
                        title: title,
                        areaID: .some(areaID),
                        notes: notes,
                        startedAt: start,
                        endedAt: end
                    )
                },
                updateManualBlockRange: { id, start, end in
                    coordinator.updateManualBlock(id: id, startedAt: start, endedAt: end)
                },
                deleteManualBlock: { id in
                    coordinator.deleteManualBlock(id: id)
                },
                commitCopiedBlock: { source, start, end in
                    let created = coordinator.createManualBlock(
                        title: source.title,
                        areaID: source.areaID,
                        notes: source.notes,
                        startedAt: start,
                        endedAt: end
                    )
                    selectedItem = .manual(created.id)
                },
                updateTrackedSession: { id, activity, notes, startedAt, endedAt in
                    coordinator.updateTrackedSession(
                        id: id,
                        activity: activity,
                        notes: notes,
                        startedAt: startedAt,
                        endedAt: endedAt
                    )
                },
                updateTrackedSessionRange: { id, start, end, shiftPauses in
                    coordinator.updateTrackedSessionTimeRange(
                        id: id,
                        startedAt: start,
                        endedAt: end,
                        shiftPauses: shiftPauses
                    )
                },
                requestDeleteTrackedSession: { block in
                    guard !block.isLive, block.sessionID != nil else { return }
                    pendingDeleteSession = block
                },
                dropTaskOntoManualBlock: { payload, block in
                    coordinator.dropTask(payload, ontoManualBlock: block, now: Date(), calendar: calendar)
                    selectedItem = .manual(block.id)
                },
                dropTaskOntoTrackedBlock: { payload, block in
                    coordinator.dropTask(payload, ontoTrackedBlock: block, now: Date(), calendar: calendar)
                    if let sessionID = block.sessionID {
                        selectedItem = .session(sessionID)
                    }
                },
                dropTaskOntoEmptySpace: { payload, cursorTime in
                    let result = coordinator.dropTaskOntoEmptyTimeline(
                        payload,
                        atCursorTime: cursorTime,
                        onDay: displayedDay,
                        occupiedRanges: allOccupied,
                        now: Date(),
                        calendar: calendar
                    )
                    switch result {
                    case .success(let created):
                        selectedItem = .manual(created.id)
                    case .failure(let error):
                        pendingTaskDropFitError = error
                    }
                },
                unlinkOwnedTask: { owned in
                    coordinator.unlinkOwnedTask(owned)
                }
            )

            ScrollViewReader { proxy in
                VStack(spacing: 0) {
                    headerBar(
                        displayedDay: displayedDay,
                        now: now,
                        isViewingToday: isViewingToday,
                        onPreviousDay: {
                            navigateToDay(PlannerDayHeader.shiftedDay(from: displayedDay, byDays: -1, calendar: calendar))
                        },
                        onNextDay: {
                            navigateToDay(PlannerDayHeader.shiftedDay(from: displayedDay, byDays: 1, calendar: calendar))
                        },
                        onJumpToTodayOrNow: {
                            if !isViewingToday {
                                navigateToDay(calendar.startOfDay(for: now))
                            }
                            scrollToCurrentTime(proxy: proxy, now: now, animated: true)
                        },
                        onAddTimedSession: {
                            let preferredStart = isViewingToday ? now : dayBounds.start.addingTimeInterval(9 * 3600)
                            openNewTrackedSessionSheet(
                                preferredStart: preferredStart,
                                dayBounds: dayBounds,
                                occupied: allOccupied
                            )
                        }
                    )

                    if floatingCopySource != nil {
                        floatingCopyBanner
                    }

                    Divider()

                    ScrollView(.vertical) {
                        PlannerTimelineCanvasView(
                            coordinator: coordinator,
                            dayStart: dayBounds.start,
                            dayEnd: dayBounds.end,
                            now: now,
                            trackedBlocks: trackedBlocks,
                            manualBlocks: manualBlocks,
                            ownedTasksByBlockID: ownedTasksByBlockID,
                            activities: coordinator.activities,
                            areasByID: coordinator.areasByID,
                            pauseColor: coordinator.preferences.pauseColor,
                            selectedItem: $selectedItem,
                            editingBlockID: $editingBlockID,
                            newlyCreatedBlockID: $newlyCreatedBlockID,
                            floatingCopySource: $floatingCopySource,
                            clipboardBlock: $clipboardBlock,
                            actions: canvasActions
                        )
                    }
                    .onAppear {
                        if !hasScrolledInitially {
                            hasScrolledInitially = true
                            DispatchQueue.main.async {
                                scrollToCurrentTime(proxy: proxy, now: now, animated: false)
                            }
                        }
                    }
                    .onChange(of: context.date) { _, updatedDate in
                        let updatedToday = calendar.startOfDay(for: updatedDate)
                        if updatedToday != lastObservedToday {
                            lastObservedToday = updatedToday
                            navigateToDay(updatedToday)
                            scrollToCurrentTime(proxy: proxy, now: updatedDate, animated: false)
                        }
                    }
                    .onChange(of: coordinator.timerEngine.isRunning) { wasRunning, isRunning in
                        guard !wasRunning && isRunning else { return }
                        let currentNow = Date()
                        let today = calendar.startOfDay(for: currentNow)
                        if !calendar.isDate(displayedDay, inSameDayAs: today) {
                            navigateToDay(today)
                            scrollToCurrentTime(proxy: proxy, now: currentNow, animated: true)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(item: $newTrackedSessionDraft) { draft in
            NewTrackedSessionSheet(
                activities: coordinator.activities,
                defaultActivityID: coordinator.timerEngine.selectedActivity?.id,
                initialRange: draft.initialRange,
                dayStart: draft.dayStart,
                dayEnd: draft.dayEnd,
                occupiedRanges: draft.occupiedRanges,
                onCreate: { activity, startedAt, endedAt, notes in
                    let created = coordinator.createTrackedSession(
                        activity: activity,
                        startedAt: startedAt,
                        endedAt: endedAt,
                        notes: notes
                    )
                    selectedItem = .session(created.id)
                }
            )
        }
        .alert(
            "Delete Timed Session?",
            isPresented: Binding(
                get: { pendingDeleteSession != nil },
                set: { if !$0 { pendingDeleteSession = nil } }
            ),
            presenting: pendingDeleteSession
        ) { block in
            Button("Cancel", role: .cancel) {
                pendingDeleteSession = nil
            }
            Button("Delete", role: .destructive) {
                if let sessionID = block.sessionID {
                    if selectedItem == .session(sessionID) {
                        selectedItem = nil
                    }
                    coordinator.deleteSession(id: sessionID)
                }
                pendingDeleteSession = nil
            }
        } message: { block in
            Text("Delete \"\(block.activityName)\" (\(TimeFormatters.compactRangeWithMinutes(from: block.start, to: block.end)))? This cannot be undone.")
        }
        .alert(
            "Task Doesn't Fit Here",
            isPresented: Binding(
                get: { pendingTaskDropFitError != nil },
                set: { if !$0 { pendingTaskDropFitError = nil } }
            ),
            presenting: pendingTaskDropFitError
        ) { _ in
            Button("OK", role: .cancel) {
                pendingTaskDropFitError = nil
            }
        } message: { error in
            Text(error.message)
        }
    }

    private func headerBar(
        displayedDay: Date,
        now: Date,
        isViewingToday: Bool,
        onPreviousDay: @escaping () -> Void,
        onNextDay: @escaping () -> Void,
        onJumpToTodayOrNow: @escaping () -> Void,
        onAddTimedSession: @escaping () -> Void
    ) -> some View {
        let labels = PlannerDayHeader.labels(for: displayedDay, relativeTo: now)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(labels.eyebrow)
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)
                        .tracking(0.6)

                    Text(labels.title)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    Button(action: onPreviousDay) {
                        Image(systemName: "chevron.left")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Previous day")

                    Button(action: onJumpToTodayOrNow) {
                        Label(
                            isViewingToday ? "Now" : "Today",
                            systemImage: isViewingToday ? "clock" : "calendar"
                        )
                        .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(isViewingToday ? "Scroll to current time" : "Return to today")

                    Button(action: onNextDay) {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Next day")
                }
            }

            HStack(spacing: 10) {
                legendDot(color: coordinator.preferences.defaultAreaColor, label: "Activity")
                legendDot(color: coordinator.preferences.pauseColor, label: "Paused")
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [2.5, 1.5]))
                        .foregroundStyle(.secondary)
                        .frame(width: 8, height: 8)
                    Text("Manual")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button(action: onAddTimedSession) {
                    Label("Add Timed", systemImage: "plus")
                        .font(.caption2)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Color.accentColor)
                .disabled(coordinator.activities.isEmpty)
                .help("Log a new timed activity session on this day")
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private func openNewTrackedSessionSheet(
        preferredStart: Date,
        dayBounds: TimeRange,
        occupied: [TimeRange]
    ) {
        guard !coordinator.activities.isEmpty else { return }
        guard let initialRange = PlannerCollisionResolver.suggestedOpenRange(
            preferredStart: preferredStart,
            preferredDuration: 30 * 60,
            occupied: occupied,
            dayStart: dayBounds.start,
            dayEnd: dayBounds.end,
            minimumDuration: PlannerCollisionResolver.minimumTrackedResizeDuration
        ) else { return }

        newTrackedSessionDraft = NewTrackedSessionDraft(
            initialRange: initialRange,
            dayStart: dayBounds.start,
            dayEnd: dayBounds.end,
            occupiedRanges: occupied
        )
    }

    private func navigateToDay(_ targetDay: Date) {
        let normalized = Calendar.current.startOfDay(for: targetDay)
        guard normalized != coordinator.plannerDisplayedDay else { return }
        coordinator.plannerDisplayedDay = normalized
        floatingCopySource = nil
        clipboardBlock = nil
        selectedItem = nil
        editingBlockID = nil
        newlyCreatedBlockID = nil
    }

    private var floatingCopyBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.on.doc.fill")
                .font(.caption)
                .foregroundStyle(Color.accentColor)

            Text("Move pointer over an open gap to snap copy · Click to place · Esc to cancel")
                .font(.caption2)
                .foregroundStyle(.primary)

            Spacer()

            Button("Cancel") {
                floatingCopySource = nil
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color.accentColor.opacity(0.10))
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func scrollToCurrentTime(proxy: ScrollViewProxy, now: Date, animated: Bool) {
        let currentHour = Calendar.current.component(.hour, from: now)
        let targetHour = max(0, currentHour - 2)
        if animated {
            withAnimation(.easeInOut(duration: 0.25)) {
                proxy.scrollTo("hour-\(targetHour)", anchor: .top)
            }
        } else {
            proxy.scrollTo("hour-\(targetHour)", anchor: .top)
        }
    }
}
