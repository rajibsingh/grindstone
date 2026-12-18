import Foundation
import SwiftData

enum SceneID {
    static let main = "main-timer"
    static let taskEditor = "task-editor"
    static let dayReport = "day-report"
    static let pastReports = "past-reports"
}

enum TaskEditorRequest: Codable, Hashable, Sendable {
    case create
    case edit(UUID)
}

/// Interactive prompt shown 1 minute before a running timer reaches a scheduled manual block.
struct ScheduledBlockCollisionPrompt: Identifiable, Equatable, Sendable {
    let id: UUID
    let manualBlock: ManualTimeBlockRecord
}

/// Thin composition root wiring repositories, count-up timer engine, Planner collision prompts/pushes,
/// and macOS system services. Caches today's persisted records and `tasksByID` in memory so live timer
/// ticks and Planner redraws execute zero SQLite fetches.
@MainActor
@Observable
final class AppCoordinator {
    let modelContainer: ModelContainer
    let preferences: PreferencesStore
    let timerEngine: PomodoroTimerEngine
    let launchAtLoginService: LaunchAtLoginService
    let hotKeyService: GlobalHotKeyService
    let windowController: MainWindowController

    private let taskRepository: TaskRepository
    private let sessionRepository: SessionRepository
    private let manualBlockRepository: ManualBlockRepository
    private let lifecycleMonitor: SystemLifecycleMonitor

    private(set) var tasks: [TaskDescriptor] = []
    private(set) var tasksByID: [UUID: TaskDescriptor] = [:]
    private(set) var sessionsRevision: Int = 0
    private(set) var manualBlocksRevision: Int = 0
    private(set) var pendingCollisionPrompt: ScheduledBlockCollisionPrompt?

    @ObservationIgnored private var approvedPushBlockIDs: Set<UUID> = []
    @ObservationIgnored private var cachedDayStart: Date?
    @ObservationIgnored private var cachedSessionsDay: [FocusSessionRecord] = []
    @ObservationIgnored private var cachedManualBlocksDay: [ManualTimeBlockRecord] = []

    init(
        modelContainer: ModelContainer? = nil,
        defaults: UserDefaults = .standard
    ) {
        let container: ModelContainer
        if let modelContainer {
            container = modelContainer
        } else {
            let schema = Schema([PomodoroTask.self, FocusSession.self, ManualTimeBlock.self])
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
            do {
                container = try ModelContainer(for: schema, configurations: [config])
            } catch {
                let fallback = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                container = try! ModelContainer(for: schema, configurations: [fallback])
            }
        }
        self.modelContainer = container

        self.preferences = PreferencesStore(defaults: defaults)
        self.taskRepository = TaskRepository(modelContext: container.mainContext)
        self.sessionRepository = SessionRepository(modelContext: container.mainContext)
        self.manualBlockRepository = ManualBlockRepository(modelContext: container.mainContext)
        self.launchAtLoginService = LaunchAtLoginService()
        self.hotKeyService = GlobalHotKeyService()
        self.lifecycleMonitor = SystemLifecycleMonitor()
        self.windowController = MainWindowController()

        let snapshotStore = UserDefaultsTimerSnapshotStore(defaults: defaults)
        self.timerEngine = PomodoroTimerEngine(snapshotStore: snapshotStore)

        wireDependencies()
        bootstrap()
    }

    // MARK: - Task Actions

    func taskDescriptor(byID id: UUID) -> TaskDescriptor? {
        tasksByID[id]
    }

    func nextDefaultTaskColor() -> RGBAColor {
        taskRepository.nextDefaultColor(preferredFirst: preferences.defaultTaskColorRGBA)
    }

    func createTask(name: String, colorRGBA: RGBAColor) {
        let created = taskRepository.create(name: name, colorRGBA: colorRGBA)
        refreshTasks()
        timerEngine.selectTask(created.descriptor)
    }

    func updateTask(id: UUID, name: String, colorRGBA: RGBAColor) {
        guard let updated = taskRepository.update(id: id, name: name, colorRGBA: colorRGBA) else { return }
        refreshTasks()
        timerEngine.handleTaskUpdated(updated.descriptor)
        sessionsRevision += 1
    }

    func deleteTask(id: UUID) {
        taskRepository.delete(id: id)
        refreshTasks()
        timerEngine.handleTaskDeleted(id: id, remainingTasks: tasks)
    }

    func selectTask(_ task: TaskDescriptor) {
        clearCollisionState()
        timerEngine.selectTask(task)
    }

    func stopAndLogTimer() {
        clearCollisionState()
        timerEngine.stopAndLog()
    }

    func discardTimer() {
        clearCollisionState()
        timerEngine.discardSession()
    }

    // MARK: - Window Actions

    func togglePin() {
        preferences.alwaysOnTop.toggle()
    }

    // MARK: - Planner Queries & Mutations

    func plannerTrackedBlocks(
        forDay date: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [PlannerTrackedBlock] {
        let sessions = cachedOrFetchSessions(onDay: date, calendar: calendar)
        let liveBlock = calendar.isDate(date, inSameDayAs: now)
            ? timerEngine.liveBlock(at: now)
            : nil
        return PlannerTimelineBuilder.buildTrackedBlocks(
            forDay: date,
            now: now,
            sessions: sessions,
            tasksByID: tasksByID,
            liveBlock: liveBlock,
            calendar: calendar
        )
    }

    func manualBlocks(onDay date: Date, calendar: Calendar = .current) -> [ManualTimeBlockRecord] {
        cachedOrFetchManualBlocks(onDay: date, calendar: calendar)
    }

    @discardableResult
    func createManualBlock(
        title: String = "Untitled",
        startedAt: Date,
        endedAt: Date
    ) -> ManualTimeBlockRecord {
        let created = manualBlockRepository.create(
            title: title,
            startedAt: startedAt,
            endedAt: endedAt
        )
        invalidateDayCache()
        manualBlocksRevision += 1
        return created.record
    }

    func updateManualBlock(
        id: UUID,
        title: String? = nil,
        startedAt: Date? = nil,
        endedAt: Date? = nil
    ) {
        guard manualBlockRepository.update(
            id: id,
            title: title,
            startedAt: startedAt,
            endedAt: endedAt
        ) != nil else { return }
        invalidateDayCache()
        manualBlocksRevision += 1
    }

    func deleteManualBlock(id: UUID) {
        manualBlockRepository.delete(id: id)
        approvedPushBlockIDs.remove(id)
        if pendingCollisionPrompt?.manualBlock.id == id {
            pendingCollisionPrompt = nil
        }
        invalidateDayCache()
        manualBlocksRevision += 1
    }

    // MARK: - Tracked Session Edits (Planner View)

    func updateTrackedSession(id: UUID, task: TaskDescriptor?, notes: String) {
        if let task {
            sessionRepository.updateSession(
                id: id,
                taskID: task.id,
                taskNameSnapshot: task.name,
                colorSnapshotRGBA: task.colorRGBA,
                notes: notes
            )
        } else {
            sessionRepository.updateNotes(id: id, notes: notes)
        }
        invalidateDayCache()
        sessionsRevision += 1
    }

    func updateTrackedSessionTimeRange(id: UUID, startedAt: Date, endedAt: Date) {
        sessionRepository.updateSessionTimeRange(id: id, startedAt: startedAt, endedAt: endedAt)
        invalidateDayCache()
        sessionsRevision += 1
    }

    func deleteSession(id: UUID) {
        sessionRepository.delete(id: id)
        invalidateDayCache()
        sessionsRevision += 1
    }

    // MARK: - Interactive Collision Prompt & Incremental Push

    func evaluateScheduledBlockCollisions(at now: Date = Date(), calendar: Calendar = .current) {
        guard let live = timerEngine.liveBlock(at: now) else {
            clearCollisionState()
            return
        }

        // Uses in-memory cache so 1 Hz timer ticks execute zero SQLite queries.
        let todayBlocks = cachedOrFetchManualBlocks(onDay: live.startedAt, calendar: calendar)

        // Clear prompt if the targeted manual block was deleted or moved out of range.
        if let currentPrompt = pendingCollisionPrompt {
            let stillColliding = todayBlocks.first(where: { $0.id == currentPrompt.manualBlock.id })
                .map {
                    now >= $0.startedAt.addingTimeInterval(-PlannerCollisionResolver.collisionPromptLeadTime)
                        && $0.endedAt > live.startedAt
                } ?? false
            if !stillColliding {
                pendingCollisionPrompt = nil
            }
        }

        // Surface prompt 1 minute before an unapproved scheduled manual block starts.
        if pendingCollisionPrompt == nil,
           let upcoming = PlannerCollisionResolver.upcomingCollisionBlock(
               liveStart: live.startedAt,
               now: now,
               manualBlocks: todayBlocks,
               approvedPushBlockIDs: approvedPushBlockIDs
           ) {
            pendingCollisionPrompt = ScheduledBlockCollisionPrompt(id: upcoming.id, manualBlock: upcoming)
        }

        // Incrementally push approved manual blocks once `now` reaches or crosses their start.
        guard !approvedPushBlockIDs.isEmpty else { return }
        let activeRange = TimeRange(start: live.startedAt, end: now)
        let hasApprovedIntersection = todayBlocks.contains { block in
            approvedPushBlockIDs.contains(block.id)
                && TimeRange(start: block.startedAt, end: block.endedAt).intersects(activeRange)
        }
        guard hasApprovedIntersection else { return }

        let dayBounds = calendar.dayBounds(for: live.startedAt)
        let resolution = PlannerCollisionResolver.resolveTimerPush(
            activeRange: activeRange,
            manualBlocks: todayBlocks,
            dayEnd: dayBounds.end
        )
        guard resolution.hasChanges else { return }

        for updated in resolution.updatedBlocks {
            approvedPushBlockIDs.insert(updated.id)
        }
        manualBlockRepository.applyMutationBatch(
            updated: resolution.updatedBlocks,
            created: resolution.createdNextDayBlocks
        )
        invalidateDayCache()
        manualBlocksRevision += 1
    }

    func resolveCollisionStopAndLog() {
        guard let prompt = pendingCollisionPrompt else { return }
        clearCollisionState()
        timerEngine.stopAndLog(cappedAt: prompt.manualBlock.startedAt)
    }

    func resolveCollisionKeepTrackingAndPush(at now: Date = Date()) {
        guard let prompt = pendingCollisionPrompt else { return }
        approvedPushBlockIDs.insert(prompt.manualBlock.id)
        pendingCollisionPrompt = nil
        evaluateScheduledBlockCollisions(at: now)
    }

    func resolveCollisionDeleteScheduledBlock() {
        guard let prompt = pendingCollisionPrompt else { return }
        deleteManualBlock(id: prompt.manualBlock.id)
    }

    // MARK: - Report Queries (Read-Only)

    func dayReport(for date: Date, asOf now: Date = Date(), calendar: Calendar = .current) -> DailyReportSummary {
        let sessions = cachedOrFetchSessions(onDay: date, calendar: calendar)
        let blocks = cachedOrFetchManualBlocks(onDay: date, calendar: calendar)
        return ReportAggregator.summarizeDay(
            date: date,
            sessions: sessions,
            manualBlocks: blocks,
            asOf: now
        )
    }

    func activeDayNumbers(inMonthContaining date: Date, asOf now: Date = Date()) -> Set<Int> {
        let sessions = sessionRepository.fetchSessions(inMonthContaining: date).map(\.record)
        let blocks = manualBlockRepository.fetchBlocks(inMonthContaining: date).map(\.record)
        return ReportAggregator.activeDayNumbers(
            for: sessions,
            manualBlocks: blocks,
            asOf: now,
            inMonthContaining: date
        )
    }

    // MARK: - Day Cache Helpers

    private func ensureCache(forDay date: Date, calendar: Calendar) -> Bool {
        let targetStart = calendar.startOfDay(for: date)
        guard calendar.isDateInToday(date) else { return false }
        if cachedDayStart != targetStart {
            cachedDayStart = targetStart
            cachedSessionsDay = sessionRepository.fetchSessions(onDay: targetStart, calendar: calendar).map(\.record)
            cachedManualBlocksDay = manualBlockRepository.fetchBlocks(onDay: targetStart, calendar: calendar).map(\.record)
        }
        return true
    }

    private func cachedOrFetchSessions(onDay date: Date, calendar: Calendar) -> [FocusSessionRecord] {
        if ensureCache(forDay: date, calendar: calendar) {
            return cachedSessionsDay
        }
        return sessionRepository.fetchSessions(onDay: date, calendar: calendar).map(\.record)
    }

    private func cachedOrFetchManualBlocks(onDay date: Date, calendar: Calendar) -> [ManualTimeBlockRecord] {
        if ensureCache(forDay: date, calendar: calendar) {
            return cachedManualBlocksDay
        }
        return manualBlockRepository.fetchBlocks(onDay: date, calendar: calendar).map(\.record)
    }

    private func invalidateDayCache() {
        cachedDayStart = nil
    }

    // MARK: - Private Setup

    private func clearCollisionState() {
        pendingCollisionPrompt = nil
        approvedPushBlockIDs.removeAll()
    }

    private func wireDependencies() {
        timerEngine.onRecordSession = { [weak self] payload in
            guard let self else { return }
            self.sessionRepository.record(
                id: payload.id,
                taskID: payload.taskID,
                taskNameSnapshot: payload.taskNameSnapshot,
                colorSnapshotRGBA: payload.colorSnapshotRGBA,
                startedAt: payload.startedAt,
                endedAt: payload.endedAt,
                durationSeconds: payload.durationSeconds,
                notes: payload.notes,
                pauseIntervals: payload.pauseIntervals
            )
            self.invalidateDayCache()
            self.sessionsRevision += 1
        }

        timerEngine.onTick = { [weak self] now in
            self?.evaluateScheduledBlockCollisions(at: now)
        }

        preferences.onAlwaysOnTopChanged = { [weak self] enabled in
            self?.windowController.applyAlwaysOnTop(enabled)
        }

        preferences.onShortcutsChanged = { [weak self] shortcuts in
            self?.registerHotKeys(shortcuts)
        }

        lifecycleMonitor.start(
            onSleep: { [weak self] in
                self?.timerEngine.handleSystemSleep()
            },
            onTerminate: { [weak self] in
                self?.timerEngine.handleAppWillTerminate()
            }
        )
    }

    private func bootstrap() {
        let seeded = taskRepository.seedDefaultTaskIfNeeded(defaultColor: preferences.defaultTaskColorRGBA)
        applyTasks(seeded.map(\.descriptor))
        timerEngine.bootstrap(with: tasks)
        registerHotKeys(preferences.shortcuts)
    }

    private func refreshTasks() {
        applyTasks(taskRepository.fetchAll().map(\.descriptor))
    }

    private func applyTasks(_ descriptors: [TaskDescriptor]) {
        tasks = descriptors
        tasksByID = Dictionary(uniqueKeysWithValues: descriptors.map { ($0.id, $0) })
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
