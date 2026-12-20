import Foundation

/// Interactive prompt shown 1 minute before a running timer reaches a scheduled manual block.
struct ScheduledBlockCollisionPrompt: Identifiable, Equatable, Sendable {
    let id: UUID
    let manualBlock: ManualTimeBlockRecord
}

/// Manages 1-minute advance scheduled-block collision prompts and incremental push-forward
/// resolution while a timer session is actively running.
@MainActor
@Observable
final class PlannerCollisionCoordinator {
    private(set) var pendingPrompt: ScheduledBlockCollisionPrompt?

    @ObservationIgnored private var approvedPushBlockIDs: Set<UUID> = []

    func clear() {
        pendingPrompt = nil
        approvedPushBlockIDs.removeAll()
    }

    func handleManualBlockDeleted(id: UUID) {
        approvedPushBlockIDs.remove(id)
        if pendingPrompt?.manualBlock.id == id {
            pendingPrompt = nil
        }
    }

    func evaluate(
        liveBlock: LiveTimerBlock?,
        isTimerRunning: Bool,
        at now: Date,
        manualBlocksProvider: (_ day: Date) -> [ManualTimeBlockRecord],
        applyPushBatch: (_ updated: [ManualTimeBlockRecord], _ created: [ManualTimeBlockRecord]) -> Void,
        calendar: Calendar = .current
    ) {
        guard isTimerRunning, let live = liveBlock else {
            if liveBlock == nil {
                clear()
            }
            return
        }

        let todayBlocks = manualBlocksProvider(live.startedAt)
        pruneStalePromptIfNeeded(liveStart: live.startedAt, now: now, todayBlocks: todayBlocks)
        surfaceUpcomingPromptIfNeeded(liveStart: live.startedAt, now: now, todayBlocks: todayBlocks)
        pushApprovedCollisionsIfNeeded(
            liveStart: live.startedAt,
            now: now,
            todayBlocks: todayBlocks,
            calendar: calendar,
            applyPushBatch: applyPushBatch
        )
    }

    func approveCurrentPromptForPush() -> Bool {
        guard let prompt = pendingPrompt else { return false }
        approvedPushBlockIDs.insert(prompt.manualBlock.id)
        pendingPrompt = nil
        return true
    }

    func takeCurrentPrompt() -> ScheduledBlockCollisionPrompt? {
        guard let prompt = pendingPrompt else { return nil }
        clear()
        return prompt
    }

    // MARK: - Private Helpers

    private func pruneStalePromptIfNeeded(
        liveStart: Date,
        now: Date,
        todayBlocks: [ManualTimeBlockRecord]
    ) {
        guard let currentPrompt = pendingPrompt else { return }
        let stillColliding = todayBlocks
            .first(where: { $0.id == currentPrompt.manualBlock.id })
            .map {
                now >= $0.startedAt.addingTimeInterval(-PlannerCollisionResolver.collisionPromptLeadTime)
                    && $0.endedAt > liveStart
            } ?? false
        if !stillColliding {
            pendingPrompt = nil
        }
    }

    private func surfaceUpcomingPromptIfNeeded(
        liveStart: Date,
        now: Date,
        todayBlocks: [ManualTimeBlockRecord]
    ) {
        guard pendingPrompt == nil,
              let upcoming = PlannerCollisionResolver.upcomingCollisionBlock(
                  liveStart: liveStart,
                  now: now,
                  manualBlocks: todayBlocks,
                  approvedPushBlockIDs: approvedPushBlockIDs
              ) else {
            return
        }
        pendingPrompt = ScheduledBlockCollisionPrompt(id: upcoming.id, manualBlock: upcoming)
    }

    private func pushApprovedCollisionsIfNeeded(
        liveStart: Date,
        now: Date,
        todayBlocks: [ManualTimeBlockRecord],
        calendar: Calendar,
        applyPushBatch: (_ updated: [ManualTimeBlockRecord], _ created: [ManualTimeBlockRecord]) -> Void
    ) {
        guard !approvedPushBlockIDs.isEmpty else { return }
        let activeRange = TimeRange(start: liveStart, end: now)
        let hasApprovedIntersection = todayBlocks.contains { block in
            approvedPushBlockIDs.contains(block.id) && block.timeRange.intersects(activeRange)
        }
        guard hasApprovedIntersection else { return }

        let dayBounds = calendar.dayBounds(for: liveStart)
        let resolution = PlannerCollisionResolver.resolveTimerPush(
            activeRange: activeRange,
            manualBlocks: todayBlocks,
            dayEnd: dayBounds.end
        )
        guard resolution.hasChanges else { return }

        for updated in resolution.updatedBlocks {
            approvedPushBlockIDs.insert(updated.id)
        }
        applyPushBatch(resolution.updatedBlocks, resolution.createdNextDayBlocks)
    }
}
