import SwiftUI

/// Embeddable 24-hour Today Planner panel placed directly below the Timer inside the main window.
/// Refreshes on a lightweight 15-second cadence (and immediately on state/data mutations)
/// rather than per-second timer ticks to keep CPU usage minimal.
struct PlannerWindowView: View {
    let coordinator: AppCoordinator

    @State private var selectedBlockID: UUID?
    @State private var editingBlockID: UUID?
    @State private var newlyCreatedBlockID: UUID?
    @State private var floatingCopySource: ManualTimeBlockRecord?
    @State private var clipboardBlock: ManualTimeBlockRecord?
    @State private var hasScrolledInitially = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            let now = context.date
            let calendar = Calendar.current
            let dayBounds = calendar.dayBounds(for: now)

            // Observe mutations and phase transitions without observing per-second `elapsedSeconds`.
            let _ = coordinator.sessionsRevision
            let _ = coordinator.manualBlocksRevision
            let _ = coordinator.tasks
            let _ = coordinator.timerEngine.runState
            let _ = coordinator.timerEngine.activePeriodStartedAt
            let _ = coordinator.timerEngine.selectedTask

            let trackedBlocks = coordinator.plannerTrackedBlocks(forDay: now, now: now, calendar: calendar)
            let manualBlocks = coordinator.manualBlocks(onDay: now, calendar: calendar)

            ScrollViewReader { proxy in
                VStack(spacing: 0) {
                    headerBar(now: now, onJumpToNow: {
                        scrollToCurrentTime(proxy: proxy, now: now, animated: true)
                    })

                    if floatingCopySource != nil {
                        floatingCopyBanner
                    }

                    Divider()

                    ScrollView(.vertical) {
                        PlannerTimelineCanvasView(
                            dayStart: dayBounds.start,
                            dayEnd: dayBounds.end,
                            now: now,
                            trackedBlocks: trackedBlocks,
                            manualBlocks: manualBlocks,
                            tasks: coordinator.tasks,
                            pauseColor: coordinator.preferences.pauseColor,
                            selectedBlockID: $selectedBlockID,
                            editingBlockID: $editingBlockID,
                            newlyCreatedBlockID: $newlyCreatedBlockID,
                            floatingCopySource: $floatingCopySource,
                            clipboardBlock: $clipboardBlock,
                            onCreateManualBlock: { start, end in
                                coordinator.createManualBlock(title: "Untitled", startedAt: start, endedAt: end)
                            },
                            onUpdateManualBlockTitle: { id, title in
                                coordinator.updateManualBlock(id: id, title: title)
                            },
                            onUpdateManualBlockRange: { id, start, end in
                                coordinator.updateManualBlock(id: id, startedAt: start, endedAt: end)
                            },
                            onDeleteManualBlock: { id in
                                coordinator.deleteManualBlock(id: id)
                            },
                            onCommitCopiedBlock: { title, start, end in
                                let created = coordinator.createManualBlock(title: title, startedAt: start, endedAt: end)
                                selectedBlockID = created.id
                            },
                            onUpdateTrackedSession: { id, task, notes in
                                coordinator.updateTrackedSession(id: id, task: task, notes: notes)
                            },
                            onUpdateTrackedSessionRange: { id, start, end in
                                coordinator.updateTrackedSessionTimeRange(id: id, startedAt: start, endedAt: end)
                            },
                            onDeleteTrackedSession: { id in
                                coordinator.deleteSession(id: id)
                            }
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
                        coordinator.evaluateScheduledBlockCollisions(at: updatedDate)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func headerBar(now: Date, onJumpToNow: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("TODAY")
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)
                        .tracking(0.6)

                    Text(TimeFormatters.dayHeader.string(from: now))
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(.primary)
                }

                Spacer()

                Button(action: onJumpToNow) {
                    Label("Now", systemImage: "clock")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Scroll to current time")
            }

            HStack(spacing: 10) {
                legendDot(color: coordinator.preferences.defaultTaskColor, label: "Task")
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

                Text("Drag empty space to add")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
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
