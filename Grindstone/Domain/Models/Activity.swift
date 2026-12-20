import Foundation
import SwiftData
import SwiftUI

/// Immutable, value-type projection of an activity (name + Area association + Area color) for domain logic and UI.
struct ActivityDescriptor: Identifiable, Codable, Equatable, Hashable, Sendable {
    let id: UUID
    let name: String
    let areaID: UUID
    let areaName: String
    let colorRGBA: RGBAColor

    init(
        id: UUID = UUID(),
        name: String,
        areaID: UUID = UUID(),
        areaName: String = "General",
        colorRGBA: RGBAColor = .defaultFocusBlue
    ) {
        self.id = id
        self.name = name
        self.areaID = areaID
        self.areaName = areaName
        self.colorRGBA = colorRGBA
    }

    var color: Color {
        colorRGBA.color
    }
}

/// Persisted Activity entity. Retains the SwiftData `@Model` class name `PomodoroTask` and
/// legacy `workMinutes` / `restMinutes` / `colorData` defaults so existing SwiftData stores
/// migrate cleanly without data loss. Active highlight colors are resolved from the Activity's Area.
typealias Activity = PomodoroTask

@Model
final class PomodoroTask {
    var id: UUID
    var name: String
    var workMinutes: Int = 25
    var restMinutes: Int = 5
    var colorData: Data? = nil
    var areaID: UUID? = nil
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        areaID: UUID? = nil,
        colorRGBA: RGBAColor = .defaultFocusBlue,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.workMinutes = 25
        self.restMinutes = 5
        self.colorData = JSONCodec.encode(colorRGBA)
        self.areaID = areaID
        self.createdAt = createdAt
    }

    var colorRGBA: RGBAColor {
        get {
            guard let data = colorData,
                  let decoded = JSONCodec.decode(RGBAColor.self, from: data) else {
                return .defaultFocusBlue
            }
            return decoded
        }
        set {
            colorData = JSONCodec.encode(newValue)
        }
    }

    func descriptor(areasByID: [UUID: AreaDescriptor], defaultArea: AreaDescriptor) -> ActivityDescriptor {
        let resolvedArea = areaID.flatMap { areasByID[$0] } ?? defaultArea
        return ActivityDescriptor(
            id: id,
            name: name,
            areaID: resolvedArea.id,
            areaName: resolvedArea.name,
            colorRGBA: resolvedArea.colorRGBA
        )
    }
}
