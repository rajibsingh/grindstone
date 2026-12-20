import Foundation

/// Focused domain store owning the Areas & Activities catalog, seeding/migration,
/// precomputed alphabetical Area grouping (zero per-render regrouping), and CRUD.
@MainActor
@Observable
final class AreaActivityStore {
    private let areaRepository: AreaRepository
    private let activityRepository: ActivityRepository

    private(set) var areas: [AreaDescriptor] = []
    private(set) var areasByID: [UUID: AreaDescriptor] = [:]
    private(set) var defaultArea: AreaDescriptor = AreaDescriptor(name: "General", isDefault: true)
    private(set) var lastCreatedAreaID: UUID?

    private(set) var activities: [ActivityDescriptor] = []
    private(set) var activitiesByID: [UUID: ActivityDescriptor] = [:]
    /// Precomputed alphabetical Area grouping — recomputed only when Areas or Activities mutate.
    private(set) var groupedActivitiesByArea: [(area: AreaDescriptor, activities: [ActivityDescriptor])] = []

    var onAreaUpdated: (() -> Void)?
    var onAreaDeleted: ((_ deletedID: UUID, _ fallbackID: UUID) -> Void)?
    var onActivitySelectedForCreate: ((ActivityDescriptor) -> Void)?
    var onActivityUpdated: ((ActivityDescriptor) -> Void)?
    var onActivityDeleted: ((_ id: UUID, _ remaining: [ActivityDescriptor]) -> Void)?

    init(areaRepository: AreaRepository, activityRepository: ActivityRepository) {
        self.areaRepository = areaRepository
        self.activityRepository = activityRepository
    }

    func bootstrap(defaultAreaColor: RGBAColor) {
        let seededAreas = areaRepository.seedStarterAreasIfNeeded(defaultColor: defaultAreaColor)
        applyAreas(seededAreas.map(\.descriptor))

        let seededActivities = activityRepository.seedDefaultActivityIfNeeded(
            defaultAreaID: defaultArea.id,
            defaultColor: defaultArea.colorRGBA
        )
        applyActivities(seededActivities.map { $0.descriptor(areasByID: areasByID, defaultArea: defaultArea) })
    }

    // MARK: - Areas

    func areaDescriptor(byID id: UUID) -> AreaDescriptor? {
        areasByID[id]
    }

    func nextDefaultAreaColor(preferredFirst: RGBAColor) -> RGBAColor {
        areaRepository.nextDefaultColor(preferredFirst: preferredFirst)
    }

    @discardableResult
    func createArea(name: String, colorRGBA: RGBAColor) -> AreaDescriptor {
        let created = areaRepository.create(name: name, colorRGBA: colorRGBA)
        refreshAreas()
        lastCreatedAreaID = created.id
        return created.descriptor
    }

    func updateArea(id: UUID, name: String, colorRGBA: RGBAColor) {
        guard areaRepository.update(id: id, name: name, colorRGBA: colorRGBA) != nil else { return }
        refreshAreas()
        refreshActivities()
        onAreaUpdated?()
    }

    @discardableResult
    func deleteArea(id: UUID) -> Bool {
        guard let target = areasByID[id], !target.isDefault else { return false }
        let fallbackID = defaultArea.id
        activityRepository.reassignActivities(fromAreaID: id, toAreaID: fallbackID)
        onAreaDeleted?(id, fallbackID)
        guard areaRepository.delete(id: id) else { return false }
        refreshAreas()
        refreshActivities()
        onAreaUpdated?()
        return true
    }

    // MARK: - Activities

    func activityDescriptor(byID id: UUID) -> ActivityDescriptor? {
        activitiesByID[id]
    }

    func createActivity(name: String, areaID: UUID? = nil) {
        let resolvedArea = areaID.flatMap { areasByID[$0] } ?? defaultArea
        let created = activityRepository.create(
            name: name,
            areaID: resolvedArea.id,
            colorRGBA: resolvedArea.colorRGBA
        )
        refreshActivities()
        if let descriptor = activitiesByID[created.id] {
            onActivitySelectedForCreate?(descriptor)
        }
    }

    func updateActivity(id: UUID, name: String, areaID: UUID) {
        let resolvedArea = areasByID[areaID] ?? defaultArea
        guard activityRepository.update(
            id: id,
            name: name,
            areaID: resolvedArea.id,
            colorRGBA: resolvedArea.colorRGBA
        ) != nil else { return }
        refreshActivities()
        if let updated = activitiesByID[id] {
            onActivityUpdated?(updated)
        }
    }

    func deleteActivity(id: UUID) {
        activityRepository.delete(id: id)
        refreshActivities()
        onActivityDeleted?(id, activities)
    }

    // MARK: - Private Refresh Helpers

    private func refreshAreas() {
        applyAreas(areaRepository.fetchAll().map(\.descriptor))
    }

    private func applyAreas(_ descriptors: [AreaDescriptor]) {
        areas = descriptors
        areasByID = Dictionary(uniqueKeysWithValues: descriptors.map { ($0.id, $0) })
        if let foundDefault = descriptors.first(where: \.isDefault) ?? descriptors.first {
            defaultArea = foundDefault
        }
    }

    private func refreshActivities() {
        let resolved = activityRepository.fetchAll().map {
            $0.descriptor(areasByID: areasByID, defaultArea: defaultArea)
        }
        applyActivities(resolved)
    }

    private func applyActivities(_ descriptors: [ActivityDescriptor]) {
        activities = descriptors
        activitiesByID = Dictionary(uniqueKeysWithValues: descriptors.map { ($0.id, $0) })
        groupedActivitiesByArea = Self.buildGroupedActivities(descriptors, areas: areas)
    }

    /// Groups activities by Area sorted alphabetically by Area name, then alphabetically by Activity name.
    static func buildGroupedActivities(
        _ activities: [ActivityDescriptor],
        areas: [AreaDescriptor]
    ) -> [(area: AreaDescriptor, activities: [ActivityDescriptor])] {
        let grouped = Dictionary(grouping: activities, by: \.areaID)
        return areas.compactMap { area in
            guard let items = grouped[area.id], !items.isEmpty else { return nil }
            let sortedItems = items.sorted {
                $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
            return (area: area, activities: sortedItems)
        }
    }
}
