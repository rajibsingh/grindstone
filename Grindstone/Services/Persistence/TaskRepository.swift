import Foundation
import SwiftData

@MainActor
final class TaskRepository {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    func fetchAll() -> [PomodoroTask] {
        let descriptor = FetchDescriptor<PomodoroTask>(
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    func task(byID id: UUID) -> PomodoroTask? {
        let predicate = #Predicate<PomodoroTask> { $0.id == id }
        var descriptor = FetchDescriptor<PomodoroTask>(predicate: predicate)
        descriptor.fetchLimit = 1
        return (try? modelContext.fetch(descriptor))?.first
    }

    func nextDefaultColor(preferredFirst: RGBAColor = .defaultFocusBlue) -> RGBAColor {
        let existingColors = fetchAll().map(\.colorRGBA)
        return RGBAColor.nextDistinctTaskColor(existing: existingColors, preferredFirst: preferredFirst)
    }

    @discardableResult
    func seedDefaultTaskIfNeeded(defaultColor: RGBAColor = .defaultFocusBlue) -> [PomodoroTask] {
        let existing = fetchAll()
        if !existing.isEmpty {
            return existing
        }
        let defaultTask = PomodoroTask(name: "Focus", colorRGBA: defaultColor)
        modelContext.insert(defaultTask)
        saveContext()
        return [defaultTask]
    }

    @discardableResult
    func create(name: String, colorRGBA: RGBAColor) -> PomodoroTask {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let task = PomodoroTask(
            name: trimmed.isEmpty ? "Untitled" : trimmed,
            colorRGBA: colorRGBA
        )
        modelContext.insert(task)
        saveContext()
        return task
    }

    func update(id: UUID, name: String, colorRGBA: RGBAColor) -> PomodoroTask? {
        guard let task = task(byID: id) else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        task.name = trimmed.isEmpty ? task.name : trimmed
        task.colorRGBA = colorRGBA
        saveContext()
        return task
    }

    func delete(id: UUID) {
        guard let task = task(byID: id) else { return }
        modelContext.delete(task)
        saveContext()
    }

    private func saveContext() {
        try? modelContext.save()
    }
}
