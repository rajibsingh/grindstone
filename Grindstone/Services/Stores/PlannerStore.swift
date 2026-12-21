import Foundation

/// Focused domain store owning Planner tracked sessions, manual blocks, bounded 2-day caching,
/// and read-only daily/monthly reporting queries.
@MainActor
@Observable
final class PlannerStore {
    private let sessionRepository: SessionRepository
    private let manualBlockRepository: ManualBlockRepository
    private let dayCache: DayRecordCache

    private(set) var sessionsRevision: Int = 0
    private(set) var manualBlocksRevision: Int = 0

    init(
        sessionRepository: SessionRepository,
        manualBlockRepository: ManualBlockRepository,
        dayCache: DayRecordCache? = nil
    ) {
        self.sessionRepository = sessionRepository
        self.manualBlockRepository = manualBlockRepository
        self.dayCache = dayCache ?? DayRecordCache(
            sessionRepository: sessionRepository,
            manualBlockRepository: manualBlockRepository
        )
    }

    // MARK: - Queries

    func trackedBlocks(
        forDay date: Date,
        now: Date = Date(),
        activitiesByID: [UUID: ActivityDescriptor],
        liveBlock: LiveTimerBlock?,
        calendar: Calendar = .current
    ) -> [PlannerTrackedBlock] {
        let sessions = dayCache.sessions(onDay: date, calendar: calendar)
        return PlannerTimelineBuilder.buildTrackedBlocks(
            forDay: date,
            now: now,
            sessions: sessions,
            activitiesByID: activitiesByID,
            liveBlock: liveBlock,
            calendar: calendar
        )
    }

    func manualBlocks(onDay date: Date, calendar: Calendar = .current) -> [ManualTimeBlockRecord] {
        dayCache.manualBlocks(onDay: date, calendar: calendar)
    }

    func sessions(onDay date: Date, calendar: Calendar = .current) -> [FocusSessionRecord] {
        dayCache.sessions(onDay: date, calendar: calendar)
    }

    // MARK: - Manual Blocks

    @discardableResult
    func createManualBlock(
        title: String = "Untitled",
        areaID: UUID? = nil,
        notes: String = "",
        startedAt: Date,
        endedAt: Date
    ) -> ManualTimeBlockRecord {
        let created = manualBlockRepository.create(
            title: title,
            areaID: areaID,
            notes: notes,
            startedAt: startedAt,
            endedAt: endedAt
        )
        invalidateManualBlocks()
        return created.record
    }

    func updateManualBlock(
        id: UUID,
        title: String? = nil,
        areaID: UUID?? = nil,
        notes: String? = nil,
        startedAt: Date? = nil,
        endedAt: Date? = nil
    ) {
        guard manualBlockRepository.update(
            id: id,
            title: title,
            areaID: areaID,
            notes: notes,
            startedAt: startedAt,
            endedAt: endedAt
        ) != nil else { return }
        invalidateManualBlocks()
    }

    func deleteManualBlock(id: UUID) {
        manualBlockRepository.delete(id: id)
        invalidateManualBlocks()
    }

    func reassignManualBlocks(fromAreaID: UUID, toAreaID: UUID) {
        manualBlockRepository.reassignBlocks(fromAreaID: fromAreaID, toAreaID: toAreaID)
        invalidateManualBlocks()
    }

    func bumpManualBlocksRevision() {
        manualBlocksRevision += 1
    }

    func applyManualBlockPushBatch(updated: [ManualTimeBlockRecord], created: [ManualTimeBlockRecord]) {
        manualBlockRepository.applyMutationBatch(updated: updated, created: created)
        invalidateManualBlocks()
    }

    // MARK: - Tracked Sessions

    func recordCompletedTimerSession(_ payload: CompletedSessionPayload) {
        sessionRepository.record(
            id: payload.id,
            activityID: payload.activityID,
            activityNameSnapshot: payload.activityNameSnapshot,
            areaNameSnapshot: payload.areaNameSnapshot,
            colorSnapshotRGBA: payload.colorSnapshotRGBA,
            startedAt: payload.startedAt,
            endedAt: payload.endedAt,
            durationSeconds: payload.durationSeconds,
            notes: payload.notes,
            pauseIntervals: payload.pauseIntervals
        )
        invalidateSessions()
    }

    @discardableResult
    func createTrackedSession(
        activity: ActivityDescriptor,
        startedAt: Date,
        endedAt: Date,
        notes: String = ""
    ) -> FocusSessionRecord {
        let durationSeconds = max(60, Int(endedAt.timeIntervalSince(startedAt).rounded()))
        let created = sessionRepository.record(
            activityID: activity.id,
            activityNameSnapshot: activity.name,
            areaNameSnapshot: activity.areaName,
            colorSnapshotRGBA: activity.colorRGBA,
            startedAt: startedAt,
            endedAt: endedAt,
            durationSeconds: durationSeconds,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        invalidateSessions()
        return created.record
    }

    func updateTrackedSession(
        id: UUID,
        activity: ActivityDescriptor?,
        notes: String,
        startedAt: Date? = nil,
        endedAt: Date? = nil
    ) {
        if let activity {
            sessionRepository.updateSession(
                id: id,
                activityID: activity.id,
                activityNameSnapshot: activity.name,
                areaNameSnapshot: activity.areaName,
                colorSnapshotRGBA: activity.colorRGBA,
                notes: notes
            )
        } else {
            sessionRepository.updateNotes(id: id, notes: notes)
        }
        if let startedAt, let endedAt, endedAt > startedAt {
            sessionRepository.updateSessionTimeRange(
                id: id,
                startedAt: startedAt,
                endedAt: endedAt,
                shiftPauses: false
            )
        }
        invalidateSessions()
    }

    func updateTrackedSessionTimeRange(
        id: UUID,
        startedAt: Date,
        endedAt: Date,
        shiftPauses: Bool = false
    ) {
        sessionRepository.updateSessionTimeRange(
            id: id,
            startedAt: startedAt,
            endedAt: endedAt,
            shiftPauses: shiftPauses
        )
        invalidateSessions()
    }

    func deleteSession(id: UUID) {
        sessionRepository.delete(id: id)
        invalidateSessions()
    }

    func bumpSessionsRevision() {
        sessionsRevision += 1
    }

    // MARK: - Reporting

    func dayReport(
        for date: Date,
        completedTasks: [CompletedTaskReportEntry],
        blockCompletedTasks: [UUID: [CompletedTaskReportEntry]] = [:],
        activitiesByID: [UUID: ActivityDescriptor],
        areasByID: [UUID: AreaDescriptor] = [:],
        asOf now: Date = Date(),
        calendar: Calendar = .current
    ) -> DailyReportSummary {
        let sessions = dayCache.sessions(onDay: date, calendar: calendar)
        let blocks = dayCache.manualBlocks(onDay: date, calendar: calendar)
        return ReportAggregator.summarizeDay(
            date: date,
            sessions: sessions,
            manualBlocks: blocks,
            completedTasks: completedTasks,
            blockCompletedTasks: blockCompletedTasks,
            activitiesByID: activitiesByID,
            areasByID: areasByID,
            asOf: now,
            calendar: calendar
        )
    }

    func activeDayNumbers(inMonthContaining date: Date, asOf now: Date = Date()) -> Set<Int> {
        let sessionStamps = sessionRepository
            .fetchSessions(inMonthContaining: date)
            .map {
                ReportAggregator.SessionDayStamp(
                    startedAt: $0.startedAt,
                    isLegacyRest: $0.isLegacyRest,
                    durationSeconds: $0.durationSeconds
                )
            }
        let blockStamps = manualBlockRepository
            .fetchBlocks(inMonthContaining: date)
            .map {
                ReportAggregator.ManualBlockDayStamp(
                    startedAt: $0.startedAt,
                    endedAt: $0.endedAt
                )
            }
        return ReportAggregator.activeDayNumbers(
            forSessionStamps: sessionStamps,
            manualBlockStamps: blockStamps,
            asOf: now,
            inMonthContaining: date
        )
    }

    private func invalidateSessions() {
        dayCache.invalidate()
        sessionsRevision += 1
    }

    private func invalidateManualBlocks() {
        dayCache.invalidate()
        manualBlocksRevision += 1
    }
}
