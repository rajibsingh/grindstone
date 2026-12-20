import Foundation
import SwiftData

@MainActor
final class ManualBlockRepository {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    @discardableResult
    func create(
        id: UUID = UUID(),
        title: String = "Untitled",
        startedAt: Date,
        endedAt: Date,
        createdAt: Date = Date()
    ) -> ManualTimeBlock {
        let block = ManualTimeBlock(
            id: id,
            title: title,
            startedAt: startedAt,
            endedAt: endedAt,
            createdAt: createdAt
        )
        modelContext.insert(block)
        saveContext()
        return block
    }

    func fetchBlocks(from startDate: Date, to endDate: Date) -> [ManualTimeBlock] {
        let predicate = #Predicate<ManualTimeBlock> { block in
            block.startedAt >= startDate && block.startedAt < endDate
        }
        let descriptor = FetchDescriptor<ManualTimeBlock>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.startedAt, order: .forward)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    func fetchBlocks(onDay date: Date, calendar: Calendar = .current) -> [ManualTimeBlock] {
        let bounds = calendar.dayBounds(for: date)
        return fetchBlocks(from: bounds.start, to: bounds.end)
    }

    func fetchBlocks(inMonthContaining date: Date, calendar: Calendar = .current) -> [ManualTimeBlock] {
        guard let bounds = calendar.monthBounds(containing: date) else { return [] }
        return fetchBlocks(from: bounds.start, to: bounds.end)
    }

    func block(byID id: UUID) -> ManualTimeBlock? {
        let predicate = #Predicate<ManualTimeBlock> { $0.id == id }
        var descriptor = FetchDescriptor<ManualTimeBlock>(predicate: predicate)
        descriptor.fetchLimit = 1
        return (try? modelContext.fetch(descriptor))?.first
    }

    @discardableResult
    func update(id: UUID, title: String? = nil, startedAt: Date? = nil, endedAt: Date? = nil) -> ManualTimeBlock? {
        guard let existing = block(byID: id) else { return nil }
        if let title {
            existing.title = ManualTimeBlockRecord.normalizedTitle(title)
        }
        if let startedAt {
            existing.startedAt = startedAt
        }
        if let endedAt {
            existing.endedAt = max(existing.startedAt, endedAt)
        }
        saveContext()
        return existing
    }

    func delete(id: UUID) {
        guard let existing = block(byID: id) else { return }
        modelContext.delete(existing)
        saveContext()
    }

    /// Atomically applies push-forward updates and newly split next-day manual blocks in a single save,
    /// fetching all blocks to update in one batch query (no N+1 lookups).
    func applyMutationBatch(
        updated: [ManualTimeBlockRecord],
        created: [ManualTimeBlockRecord]
    ) {
        if !updated.isEmpty {
            let updatedIDs = Set(updated.map(\.id))
            let predicate = #Predicate<ManualTimeBlock> { updatedIDs.contains($0.id) }
            let fetched = (try? modelContext.fetch(FetchDescriptor<ManualTimeBlock>(predicate: predicate))) ?? []
            let existingByID = Dictionary(uniqueKeysWithValues: fetched.map { ($0.id, $0) })

            for record in updated {
                if let existing = existingByID[record.id] {
                    existing.title = record.title
                    existing.startedAt = record.startedAt
                    existing.endedAt = record.endedAt
                }
            }
        }
        for record in created {
            let block = ManualTimeBlock(
                id: record.id,
                title: record.title,
                startedAt: record.startedAt,
                endedAt: record.endedAt,
                createdAt: record.createdAt
            )
            modelContext.insert(block)
        }
        saveContext()
    }

    private func saveContext() {
        try? modelContext.save()
    }
}
