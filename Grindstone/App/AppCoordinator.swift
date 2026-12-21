import Foundation
import SwiftData

enum SceneID {
    static let main = "main-timer"
    static let activityEditor = "activity-editor"
    static let areaEditor = "area-editor"
    static let newTask = "new-task"
    static let dayReport = "day-report"
    static let pastReports = "past-reports"
}

enum ActivityEditorRequest: Codable, Hashable, Sendable {
    case create
    case edit(UUID)
}

enum AreaEditorRequest: Codable, Hashable, Sendable {
    case create
    case edit(UUID)
}

/// Thin composition root wiring domain stores (`AreaActivityStore`, `TaskStore`, `PlannerStore`),
/// count-up timer engine, collision coordinator, and macOS system services.
@MainActor
@Observable
final class AppCoordinator {
    let modelContainer: ModelContainer
    let preferences: PreferencesStore
    let areaActivityStore: AreaActivityStore
    let taskStore: TaskStore
    let plannerStore: PlannerStore
    let timerEngine: PomodoroTimerEngine
    let launchAtLoginService: LaunchAtLoginService
    let hotKeyService: GlobalHotKeyService
    let windowController: MainWindowController
    let collisionCoordinator: PlannerCollisionCoordinator

    private let lifecycleMonitor: SystemLifecycleMonitor

    /// Currently displayed day in the Planner pager (shared with Tasks pane and View Report).
    var plannerDisplayedDay: Date = Calendar.current.startOfDay(for: Date())
    /// Currently displayed date in the single reusable Daily Report window.
    var selectedReportDate: Date = Calendar.current.startOfDay(for: Date())

    // MARK: - Domain Projections

    var areas: [AreaDescriptor] { areaActivityStore.areas }
    var areasByID: [UUID: AreaDescriptor] { areaActivityStore.areasByID }
    var defaultArea: AreaDescriptor { areaActivityStore.defaultArea }
    var lastCreatedAreaID: UUID? { areaActivityStore.lastCreatedAreaID }

    var activities: [ActivityDescriptor] { areaActivityStore.activities }
    var activitiesByID: [UUID: ActivityDescriptor] { areaActivityStore.activitiesByID }
    var groupedActivitiesByArea: [(area: AreaDescriptor, activities: [ActivityDescriptor])] {
        areaActivityStore.groupedActivitiesByArea
    }

    var sessionsRevision: Int { plannerStore.sessionsRevision }
    var manualBlocksRevision: Int { plannerStore.manualBlocksRevision }
    var tasksRevision: Int { taskStore.revision }

    var pendingCollisionPrompt: ScheduledBlockCollisionPrompt? {
        collisionCoordinator.pendingPrompt
    }

    init(
        modelContainer: ModelContainer? = nil,
        defaults: UserDefaults = .standard
    ) {
        let container: ModelContainer
        if let modelContainer {
            container = modelContainer
        } else {
            let schema = Schema([
                Area.self,
                Activity.self,
                FocusSession.self,
                ManualTimeBlock.self,
                TaskItem.self,
                TaskCompletion.self
            ])
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
            do {
                container = try ModelContainer(for: schema, configurations: [config])
            } catch {
                let fallback = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                container = try! ModelContainer(for: schema, configurations: [fallback])
            }
        }
        self.modelContainer = container

        let context = container.mainContext
        let areaStore = AreaActivityStore(
            areaRepository: AreaRepository(modelContext: context),
            activityRepository: ActivityRepository(modelContext: context)
        )

        self.preferences = PreferencesStore(defaults: defaults)
        self.areaActivityStore = areaStore
        self.taskStore = TaskStore(taskRepository: TaskRepository(modelContext: context)) {
            (areasByID: areaStore.areasByID, defaultArea: areaStore.defaultArea)
        }
        self.plannerStore = PlannerStore(
            sessionRepository: SessionRepository(modelContext: context),
            manualBlockRepository: ManualBlockRepository(modelContext: context)
        )
        self.collisionCoordinator = PlannerCollisionCoordinator()
        self.launchAtLoginService = LaunchAtLoginService()
        self.hotKeyService = GlobalHotKeyService()
        self.lifecycleMonitor = SystemLifecycleMonitor()
        self.windowController = MainWindowController()
        self.timerEngine = PomodoroTimerEngine(
            snapshotStore: UserDefaultsTimerSnapshotStore(defaults: defaults)
        )

        wireDependencies()
        bootstrap()
    }

    // MARK: - Area & Activity Actions

    func areaDescriptor(byID id: UUID) -> AreaDescriptor? { areaActivityStore.areaDescriptor(byID: id) }
    func nextDefaultAreaColor() -> RGBAColor {
        areaActivityStore.nextDefaultAreaColor(preferredFirst: preferences.defaultAreaColorRGBA)
    }

    @discardableResult
    func createArea(name: String, colorRGBA: RGBAColor) -> AreaDescriptor {
        areaActivityStore.createArea(name: name, colorRGBA: colorRGBA)
    }

    func updateArea(id: UUID, name: String, colorRGBA: RGBAColor) {
        areaActivityStore.updateArea(id: id, name: name, colorRGBA: colorRGBA)
    }

    @discardableResult
    func deleteArea(id: UUID) -> Bool {
        areaActivityStore.deleteArea(id: id)
    }

    func activityDescriptor(byID id: UUID) -> ActivityDescriptor? { areaActivityStore.activityDescriptor(byID: id) }
    func createActivity(name: String, areaID: UUID? = nil) { areaActivityStore.createActivity(name: name, areaID: areaID) }
    func updateActivity(id: UUID, name: String, areaID: UUID) { areaActivityStore.updateActivity(id: id, name: name, areaID: areaID) }
    func deleteActivity(id: UUID) { areaActivityStore.deleteActivity(id: id) }

    // MARK: - Timer & Window Actions

    func selectActivity(_ activity: ActivityDescriptor) {
        collisionCoordinator.clear()
        timerEngine.selectActivity(activity)
    }

    func stopAndLogTimer() {
        collisionCoordinator.clear()
        timerEngine.stopAndLog()
    }

    func discardTimer() {
        collisionCoordinator.clear()
        timerEngine.discardSession()
    }

    func togglePin() { preferences.alwaysOnTop.toggle() }
    func toggleTasksPane() { preferences.isTasksPaneVisible.toggle() }

    // MARK: - Planner & Collision Coordination

    func plannerTrackedBlocks(
        forDay date: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [PlannerTrackedBlock] {
        let liveBlock = calendar.isDate(date, inSameDayAs: now) ? timerEngine.liveBlock(at: now) : nil
        return plannerStore.trackedBlocks(
            forDay: date,
            now: now,
            activitiesByID: activitiesByID,
            liveBlock: liveBlock,
            calendar: calendar
        )
    }

    func manualBlocks(onDay date: Date, calendar: Calendar = .current) -> [ManualTimeBlockRecord] {
        plannerStore.manualBlocks(onDay: date, calendar: calendar)
    }

    @discardableResult
    func createManualBlock(
        title: String = "Untitled",
        areaID: UUID? = nil,
        notes: String = "",
        startedAt: Date,
        endedAt: Date
    ) -> ManualTimeBlockRecord {
        plannerStore.createManualBlock(
            title: title,
            areaID: areaID,
            notes: notes,
            startedAt: startedAt,
            endedAt: endedAt
        )
    }

    func updateManualBlock(
        id: UUID,
        title: String? = nil,
        areaID: UUID?? = nil,
        notes: String? = nil,
        startedAt: Date? = nil,
        endedAt: Date? = nil
    ) {
        plannerStore.updateManualBlock(
            id: id,
            title: title,
            areaID: areaID,
            notes: notes,
            startedAt: startedAt,
            endedAt: endedAt
        )
    }

    func deleteManualBlock(id: UUID) {
        taskStore.detachTasksFromManualBlock(manualBlockID: id)
        plannerStore.deleteManualBlock(id: id)
        collisionCoordinator.handleManualBlockDeleted(id: id)
    }

    // MARK: - Task ↔ Planner Block Integration (Manual & Tracked Blocks)

    func ownedTasksByBlockID(
        for manualBlocks: [ManualTimeBlockRecord],
        trackedBlocks: [PlannerTrackedBlock]
    ) -> [UUID: [ManualBlockOwnedTask]] {
        var ids = Set(manualBlocks.map(\.id))
        for tracked in trackedBlocks {
            if let id = tracked.sessionID ?? tracked.liveBlock?.sessionID {
                ids.insert(id)
            }
        }
        return taskStore.ownedTasks(forManualBlockIDs: ids)
    }

    /// Associates a dragged task (active or already-completed) with an existing Manual Time Block.
    /// Past blocks (`endedAt <= now`) mark an active task completed immediately; in-progress or
    /// future blocks (`endedAt > now`) keep an active task open and linked until checked off.
    func dropTask(_ payload: TaskDragPayload, ontoManualBlock block: ManualTimeBlockRecord, now: Date = Date(), calendar: Calendar = .current) {
        attachTask(
            payload,
            toBlockID: block.id,
            blockStartedAt: block.startedAt,
            isPastBlock: block.endedAt <= now,
            now: now,
            calendar: calendar
        )
        plannerStore.bumpManualBlocksRevision()
    }

    /// Associates a dragged task (active or already-completed) with a Tracked Timer Session block
    /// (completed or currently running/paused live block).
    func dropTask(_ payload: TaskDragPayload, ontoTrackedBlock block: PlannerTrackedBlock, now: Date = Date(), calendar: Calendar = .current) {
        guard let blockID = block.sessionID ?? block.liveBlock?.sessionID else { return }
        let isPastBlock = !block.isLive && block.end <= now
        attachTask(
            payload,
            toBlockID: blockID,
            blockStartedAt: block.start,
            isPastBlock: isPastBlock,
            now: now,
            calendar: calendar
        )
        plannerStore.bumpSessionsRevision()
    }

    private func attachTask(
        _ payload: TaskDragPayload,
        toBlockID blockID: UUID,
        blockStartedAt: Date,
        isPastBlock: Bool,
        now: Date,
        calendar: Calendar
    ) {
        switch payload {
        case .active(let taskID, let scheduledDate, _, _, _, _):
            if isPastBlock {
                let completedDay = calendar.startOfDay(for: blockStartedAt)
                taskStore.completeTaskByID(
                    taskID: taskID,
                    scheduledDate: scheduledDate,
                    completedDate: completedDay,
                    manualBlockID: blockID,
                    now: now,
                    calendar: calendar
                )
            } else {
                taskStore.linkOpenTask(
                    taskID: taskID,
                    toManualBlockID: blockID,
                    scheduledDate: scheduledDate,
                    calendar: calendar
                )
            }
        case .completed(let completionID, _, _, _, _, _):
            taskStore.linkCompletion(completionID: completionID, toManualBlockID: blockID)
        }
    }

    /// Attempts to drop a dragged task onto empty timeline space at `cursorTime`.
    /// Requires an open gap >= the task's duration; otherwise refuses and returns `.failure(TaskDropFitError)`.
    /// On success, creates a new Manual Block named `<<Task Area>> - <<Task Name>> Activity`
    /// with the task's Area/color and attaches the task using the past-vs-future rule.
    @discardableResult
    func dropTaskOntoEmptyTimeline(
        _ payload: TaskDragPayload,
        atCursorTime cursorTime: Date,
        onDay viewedDay: Date,
        occupiedRanges: [TimeRange],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Result<ManualTimeBlockRecord, TaskDropFitError> {
        let durationMinutes = payload.durationMinutes
        let duration = TimeInterval(durationMinutes * 60)
        let dayBounds = calendar.dayBounds(for: viewedDay)

        guard let snapped = PlannerCollisionResolver.floatingSnapRange(
            duration: duration,
            cursorTime: cursorTime,
            occupied: occupiedRanges,
            dayStart: dayBounds.start,
            dayEnd: dayBounds.end
        ) else {
            return .failure(TaskDropFitError(taskName: payload.name, requiredMinutes: durationMinutes))
        }

        let resolvedArea = areasByID[payload.areaID] ?? defaultArea
        let blockTitle = "\(resolvedArea.name) - \(payload.name) Activity"
        let created = plannerStore.createManualBlock(
            title: blockTitle,
            areaID: resolvedArea.id,
            notes: "",
            startedAt: snapped.start,
            endedAt: snapped.end
        )
        dropTask(payload, ontoManualBlock: created, now: now, calendar: calendar)
        return .success(created)
    }

    func unlinkOwnedTask(_ owned: ManualBlockOwnedTask) {
        if let completionID = owned.completionID {
            taskStore.unlinkCompletion(completionID: completionID)
        } else {
            taskStore.unlinkOpenTask(taskID: owned.taskID)
        }
        plannerStore.bumpManualBlocksRevision()
        plannerStore.bumpSessionsRevision()
    }

    @discardableResult
    func createTrackedSession(
        activity: ActivityDescriptor,
        startedAt: Date,
        endedAt: Date,
        notes: String = ""
    ) -> FocusSessionRecord {
        plannerStore.createTrackedSession(activity: activity, startedAt: startedAt, endedAt: endedAt, notes: notes)
    }

    func updateTrackedSession(
        id: UUID,
        activity: ActivityDescriptor?,
        notes: String,
        startedAt: Date? = nil,
        endedAt: Date? = nil
    ) {
        plannerStore.updateTrackedSession(id: id, activity: activity, notes: notes, startedAt: startedAt, endedAt: endedAt)
    }

    func updateTrackedSessionTimeRange(id: UUID, startedAt: Date, endedAt: Date, shiftPauses: Bool = false) {
        plannerStore.updateTrackedSessionTimeRange(id: id, startedAt: startedAt, endedAt: endedAt, shiftPauses: shiftPauses)
    }

    func deleteSession(id: UUID) {
        taskStore.detachTasksFromManualBlock(manualBlockID: id)
        plannerStore.deleteSession(id: id)
    }

    func evaluateScheduledBlockCollisions(at now: Date = Date(), calendar: Calendar = .current) {
        collisionCoordinator.evaluate(
            liveBlock: timerEngine.liveBlock(at: now),
            isTimerRunning: timerEngine.isRunning,
            at: now,
            manualBlocksProvider: { [weak self] day in
                self?.plannerStore.manualBlocks(onDay: day, calendar: calendar) ?? []
            },
            applyPushBatch: { [weak self] updated, created in
                self?.plannerStore.applyManualBlockPushBatch(updated: updated, created: created)
            },
            calendar: calendar
        )
    }

    func resolveCollisionStopAndLog() {
        guard let prompt = collisionCoordinator.takeCurrentPrompt() else { return }
        timerEngine.stopAndLog(cappedAt: prompt.manualBlock.startedAt)
    }

    func resolveCollisionKeepTrackingAndPush(at now: Date = Date()) {
        guard collisionCoordinator.approveCurrentPromptForPush() else { return }
        evaluateScheduledBlockCollisions(at: now)
    }

    func resolveCollisionDeleteScheduledBlock() {
        guard let prompt = collisionCoordinator.pendingPrompt else { return }
        deleteManualBlock(id: prompt.manualBlock.id)
    }

    // MARK: - Reports

    func dayReport(for date: Date, asOf now: Date = Date(), calendar: Calendar = .current) -> DailyReportSummary {
        let dayManualBlocks = plannerStore.manualBlocks(onDay: date, calendar: calendar)
        let daySessions = plannerStore.sessions(onDay: date, calendar: calendar)
        let allBlockIDs = Set(dayManualBlocks.map(\.id)).union(daySessions.map(\.id))
        let taskBreakdown = taskStore.reportCompletedTasks(
            onDay: date,
            manualBlockIDs: allBlockIDs,
            asOf: now,
            calendar: calendar
        )
        return plannerStore.dayReport(
            for: date,
            completedTasks: taskBreakdown.standalone,
            blockCompletedTasks: taskBreakdown.byManualBlockID,
            activitiesByID: activitiesByID,
            areasByID: areasByID,
            asOf: now,
            calendar: calendar
        )
    }

    func activeDayNumbers(inMonthContaining date: Date, asOf now: Date = Date()) -> Set<Int> {
        plannerStore.activeDayNumbers(inMonthContaining: date, asOf: now)
    }

    // MARK: - Private Composition & Wiring

    private func wireDependencies() {
        areaActivityStore.onAreaUpdated = { [weak self] in
            guard let self else { return }
            if let selectedID = self.timerEngine.selectedActivity?.id,
               let updated = self.areaActivityStore.activitiesByID[selectedID] {
                self.timerEngine.handleActivityUpdated(updated)
            }
            self.plannerStore.bumpSessionsRevision()
            self.plannerStore.bumpManualBlocksRevision()
            self.taskStore.invalidateCacheAndBumpRevision()
        }

        areaActivityStore.onAreaDeleted = { [weak self] deletedID, fallbackID in
            self?.taskStore.reassignTasks(fromAreaID: deletedID, toAreaID: fallbackID)
            self?.plannerStore.reassignManualBlocks(fromAreaID: deletedID, toAreaID: fallbackID)
        }

        areaActivityStore.onActivitySelectedForCreate = { [weak self] created in
            self?.timerEngine.selectActivity(created)
        }

        areaActivityStore.onActivityUpdated = { [weak self] updated in
            guard let self else { return }
            self.timerEngine.handleActivityUpdated(updated)
            self.plannerStore.bumpSessionsRevision()
        }

        areaActivityStore.onActivityDeleted = { [weak self] deletedID, remaining in
            self?.timerEngine.handleActivityDeleted(id: deletedID, remainingActivities: remaining)
        }

        timerEngine.onRecordSession = { [weak self] payload in
            self?.plannerStore.recordCompletedTimerSession(payload)
        }

        timerEngine.onDiscardSession = { [weak self] discardedID in
            self?.taskStore.detachTasksFromManualBlock(manualBlockID: discardedID)
            self?.plannerStore.bumpSessionsRevision()
        }

        timerEngine.onTick = { [weak self] now in
            self?.evaluateScheduledBlockCollisions(at: now)
        }

        preferences.onAlwaysOnTopChanged = { [weak self] enabled in
            self?.windowController.applyAlwaysOnTop(enabled)
        }

        preferences.onTasksPaneVisibilityChanged = { [weak self] visible in
            self?.windowController.adjustWidthForTasksPane(visible: visible)
        }

        preferences.onShortcutsChanged = { [weak self] shortcuts in
            self?.registerHotKeys(shortcuts)
        }

        lifecycleMonitor.start(
            onSleep: { [weak self] in self?.timerEngine.handleSystemSleep() },
            onTerminate: { [weak self] in self?.timerEngine.handleAppWillTerminate() }
        )
    }

    private func bootstrap() {
        areaActivityStore.bootstrap(defaultAreaColor: preferences.defaultAreaColorRGBA)
        timerEngine.bootstrap(with: activities)
        registerHotKeys(preferences.shortcuts)
    }

    private func registerHotKeys(_ shortcuts: [HotKeyAction: HotKeyShortcut]) {
        hotKeyService.register(shortcuts: shortcuts) { [weak self] action in
            self?.handleHotKeyAction(action)
        }
    }

    private func handleHotKeyAction(_ action: HotKeyAction) {
        switch action {
        case .playPause:
            timerEngine.togglePlayPause()
        case .restart:
            discardTimer()
        case .fastForward:
            stopAndLogTimer()
        case .toggleWindow:
            windowController.toggleVisibility()
        case .togglePin:
            togglePin()
        }
    }
}
