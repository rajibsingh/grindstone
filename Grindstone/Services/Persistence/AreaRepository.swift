import Foundation
import SwiftData

@MainActor
final class AreaRepository {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    func fetchAll() -> [Area] {
        let descriptor = FetchDescriptor<Area>(
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        let fetched = (try? modelContext.fetch(descriptor)) ?? []
        return fetched.sorted { lhs, rhs in
            let order = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            if order != .orderedSame {
                return order == .orderedAscending
            }
            return lhs.createdAt < rhs.createdAt
        }
    }

    func area(byID id: UUID) -> Area? {
        let predicate = #Predicate<Area> { $0.id == id }
        var descriptor = FetchDescriptor<Area>(predicate: predicate)
        descriptor.fetchLimit = 1
        return (try? modelContext.fetch(descriptor))?.first
    }

    func defaultArea() -> Area? {
        let all = fetchAll()
        return all.first(where: \.isDefault) ?? all.first
    }

    func nextDefaultColor(preferredFirst: RGBAColor = .defaultFocusBlue) -> RGBAColor {
        let existingColors = fetchAll().map(\.colorRGBA)
        return RGBAColor.nextDistinctAreaColor(existing: existingColors, preferredFirst: preferredFirst)
    }

    /// Seeds the starter set of Areas on first launch (`General` [default, undeletable],
    /// `Academic`, `Artistic`, `Family`, `Health`, `Professional`). Ensures a default Area always exists.
    @discardableResult
    func seedStarterAreasIfNeeded(defaultColor: RGBAColor = .defaultFocusBlue) -> [Area] {
        let existing = fetchAll()
        if !existing.isEmpty {
            if !existing.contains(where: \.isDefault), let first = existing.first {
                first.isDefault = true
                saveContext()
            }
            return fetchAll()
        }

        let definitions = Area.starterDefinitions(defaultColor: defaultColor)
        for def in definitions {
            let area = Area(name: def.name, colorRGBA: def.colorRGBA, isDefault: def.isDefault)
            modelContext.insert(area)
        }
        saveContext()
        return fetchAll()
    }

    @discardableResult
    func create(name: String, colorRGBA: RGBAColor) -> Area {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let area = Area(
            name: trimmed.isEmpty ? "Untitled" : trimmed,
            colorRGBA: colorRGBA,
            isDefault: false
        )
        modelContext.insert(area)
        saveContext()
        return area
    }

    func update(id: UUID, name: String, colorRGBA: RGBAColor) -> Area? {
        guard let area = area(byID: id) else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        area.name = trimmed.isEmpty ? area.name : trimmed
        area.colorRGBA = colorRGBA
        saveContext()
        return area
    }

    /// Deletes a non-default Area. Refuses to delete the default Area (`isDefault == true`).
    @discardableResult
    func delete(id: UUID) -> Bool {
        guard let area = area(byID: id), !area.isDefault else { return false }
        modelContext.delete(area)
        saveContext()
        return true
    }

    private func saveContext() {
        try? modelContext.save()
    }
}
