import Foundation
import SwiftData

@MainActor
final class ActivityRepository {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    func fetchAll() -> [Activity] {
        let descriptor = FetchDescriptor<Activity>(
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    func activity(byID id: UUID) -> Activity? {
        let predicate = #Predicate<Activity> { $0.id == id }
        var descriptor = FetchDescriptor<Activity>(predicate: predicate)
        descriptor.fetchLimit = 1
        return (try? modelContext.fetch(descriptor))?.first
    }

    /// Assigns any legacy activities without an `areaID` to the default Area (`General`).
    func migrateLegacyActivitiesIfNeeded(defaultAreaID: UUID) {
        let all = fetchAll()
        var didMutate = false
        for activity in all where activity.areaID == nil {
            activity.areaID = defaultAreaID
            didMutate = true
        }
        if didMutate {
            saveContext()
        }
    }

    @discardableResult
    func seedDefaultActivityIfNeeded(
        defaultAreaID: UUID? = nil,
        defaultColor: RGBAColor = .defaultFocusBlue
    ) -> [Activity] {
        let existing = fetchAll()
        if !existing.isEmpty {
            if let defaultAreaID {
                migrateLegacyActivitiesIfNeeded(defaultAreaID: defaultAreaID)
            }
            return fetchAll()
        }
        let defaultActivity = Activity(name: "Focus", areaID: defaultAreaID, colorRGBA: defaultColor)
        modelContext.insert(defaultActivity)
        saveContext()
        return [defaultActivity]
    }

    @discardableResult
    func create(name: String, areaID: UUID? = nil, colorRGBA: RGBAColor = .defaultFocusBlue) -> Activity {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let activity = Activity(
            name: trimmed.isEmpty ? "Untitled" : trimmed,
            areaID: areaID,
            colorRGBA: colorRGBA
        )
        modelContext.insert(activity)
        saveContext()
        return activity
    }

    func update(id: UUID, name: String, areaID: UUID? = nil, colorRGBA: RGBAColor? = nil) -> Activity? {
        guard let activity = activity(byID: id) else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        activity.name = trimmed.isEmpty ? activity.name : trimmed
        if let areaID {
            activity.areaID = areaID
        }
        if let colorRGBA {
            activity.colorRGBA = colorRGBA
        }
        saveContext()
        return activity
    }

    /// Reassigns all activities belonging to a deleted Area onto the default fallback Area.
    func reassignActivities(fromAreaID: UUID, toAreaID: UUID) {
        let all = fetchAll()
        var didMutate = false
        for activity in all where activity.areaID == fromAreaID {
            activity.areaID = toAreaID
            didMutate = true
        }
        if didMutate {
            saveContext()
        }
    }

    func delete(id: UUID) {
        guard let activity = activity(byID: id) else { return }
        modelContext.delete(activity)
        saveContext()
    }

    private func saveContext() {
        try? modelContext.save()
    }
}
