import SwiftUI

/// Unified single-window workspace with the Timer panel pinned on top,
/// the 24-hour Planner timeline in the middle, and quick Report triggers at the bottom.
struct MainTimerView: View {
    let coordinator: AppCoordinator

    @Environment(\.openWindow) private var openWindow

    private var engine: PomodoroTimerEngine { coordinator.timerEngine }
    private var preferences: PreferencesStore { coordinator.preferences }
    private var activeColor: Color {
        engine.selectedTask?.color ?? preferences.defaultTaskColor
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top section: Timer controls & active session
            VStack(spacing: 10) {
                topBar

                if engine.selectedTask == nil {
                    emptyTaskPrompt
                } else {
                    elapsedTimerCard
                    if let prompt = coordinator.pendingCollisionPrompt {
                        ScheduledBlockCollisionBanner(
                            prompt: prompt,
                            pauseColor: preferences.pauseColor,
                            onStopAndLog: { coordinator.resolveCollisionStopAndLog() },
                            onPushForward: { coordinator.resolveCollisionKeepTrackingAndPush() },
                            onDeleteBlock: { coordinator.resolveCollisionDeleteScheduledBlock() }
                        )
                    }
                    sessionNoteField
                }

                TimerControlsView(
                    isRunning: engine.isRunning,
                    hasActiveSession: engine.hasActiveSession,
                    primaryButtonTitle: engine.primaryControlTitle,
                    isEnabled: engine.selectedTask != nil,
                    activeColor: activeColor,
                    onDiscard: { coordinator.discardTimer() },
                    onTogglePlayPause: { engine.togglePlayPause() },
                    onStopAndLog: { coordinator.stopAndLogTimer() }
                )
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.45))

            Divider()

            // Middle section: Full 24-hour Today Planner timeline
            PlannerWindowView(coordinator: coordinator)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 6)

            Divider()

            // Bottom bar: Today's Report & Past Reports
            ReportsFooterView(
                onOpenTodayReport: {
                    let today = Calendar.current.startOfDay(for: Date())
                    openWindow(id: SceneID.dayReport, value: today)
                },
                onOpenPastReports: {
                    openWindow(id: SceneID.pastReports)
                }
            )
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .frame(minWidth: 360, idealWidth: 440, minHeight: 560, idealHeight: 780)
        .background(
            MainWindowAccessor(
                controller: coordinator.windowController,
                alwaysOnTop: preferences.alwaysOnTop
            )
        )
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            TaskDropdownView(
                tasks: coordinator.tasks,
                selectedTask: engine.selectedTask,
                onSelect: { coordinator.selectTask($0) },
                onCreateNew: { openWindow(id: SceneID.taskEditor, value: TaskEditorRequest.create) },
                onEdit: { openWindow(id: SceneID.taskEditor, value: TaskEditorRequest.edit($0.id)) },
                onDelete: { coordinator.deleteTask(id: $0.id) }
            )

            Button {
                coordinator.togglePin()
            } label: {
                Image(systemName: preferences.alwaysOnTop ? "pin.fill" : "pin.slash")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(preferences.alwaysOnTop ? activeColor : .secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(preferences.alwaysOnTop ? activeColor.opacity(0.14) : Color.primary.opacity(0.05))
                    )
            }
            .buttonStyle(.plain)
            .help(preferences.alwaysOnTop ? "Pinned on top (click to unpin)" : "Not pinned (click to keep on top)")
        }
    }

    private var elapsedTimerCard: some View {
        let isPausedMidSession = !engine.isRunning && engine.hasActiveSession
        let statusTint: Color = isPausedMidSession ? preferences.pauseColor : activeColor

        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(statusTint)
                        .frame(width: 8, height: 8)

                    if let taskName = engine.selectedTask?.name {
                        Text(taskName)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }

                HStack(spacing: 6) {
                    Text(engine.statusTitle)
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(statusTint.opacity(0.18))
                        )
                        .foregroundStyle(statusTint)

                    if engine.hasActiveSession && !engine.canLogCurrentSession {
                        Text("< 1m not logged")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer(minLength: 8)

            Text(engine.formattedElapsedTime)
                .font(.system(size: 32, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(engine.hasActiveSession ? .primary : .secondary)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(activeColor.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    isPausedMidSession ? preferences.pauseColor.opacity(0.5) : activeColor.opacity(0.28),
                    lineWidth: 1
                )
        )
    }

    private var sessionNoteField: some View {
        @Bindable var bindableEngine = engine
        return HStack(spacing: 6) {
            Image(systemName: "note.text")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextField("Add session note…", text: $bindableEngine.sessionNotes)
                .textFieldStyle(.plain)
                .font(.caption)
                .onSubmit {
                    engine.persistSnapshot()
                }

            if !engine.sessionNotes.isEmpty {
                Button {
                    engine.sessionNotes = ""
                    engine.persistSnapshot()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Clear note")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(.quaternary.opacity(0.45))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(.separator.opacity(0.4), lineWidth: 0.75)
        )
    }

    private var emptyTaskPrompt: some View {
        HStack(spacing: 12) {
            Image(systemName: "timer")
                .font(.title3)
                .foregroundStyle(.secondary)
            Text("Create a task to start tracking")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Button("New Task…") {
                openWindow(id: SceneID.taskEditor, value: TaskEditorRequest.create)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.quaternary.opacity(0.45))
        )
    }
}
