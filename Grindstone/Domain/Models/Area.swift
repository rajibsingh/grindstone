import Foundation
import SwiftData
import SwiftUI

/// Immutable value-type projection of an Area (name + highlight color + default flag)
/// shared across Activities, Tasks, Planner, and Reports.
struct AreaDescriptor: Identifiable, Codable, Equatable, Hashable, Sendable {
    let id: UUID
    let name: String
    let colorRGBA: RGBAColor
    let isDefault: Bool
    let createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        colorRGBA: RGBAColor = .defaultFocusBlue,
        isDefault: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.colorRGBA = colorRGBA
        self.isDefault = isDefault
        self.createdAt = createdAt
    }

    var color: Color {
        colorRGBA.color
    }
}

/// Persisted Area entity that provides the shared category and highlight color
/// for both Activities and Tasks.
@Model
final class Area {
    var id: UUID
    var name: String
    var colorData: Data? = nil
    var isDefault: Bool = false
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        colorRGBA: RGBAColor = .defaultFocusBlue,
        isDefault: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.colorData = JSONCodec.encode(colorRGBA)
        self.isDefault = isDefault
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

    var descriptor: AreaDescriptor {
        AreaDescriptor(
            id: id,
            name: name,
            colorRGBA: colorRGBA,
            isDefault: isDefault,
            createdAt: createdAt
        )
    }

    /// Starter Areas seeded on first launch (including the undeletable `General` default).
    static func starterDefinitions(defaultColor: RGBAColor = .defaultFocusBlue) -> [(name: String, colorRGBA: RGBAColor, isDefault: Bool)] {
        let nonDefaultNames = ["Academic", "Artistic", "Family", "Health", "Professional"]
        var usedColors: [RGBAColor] = [defaultColor]
        var definitions: [(name: String, colorRGBA: RGBAColor, isDefault: Bool)] = [
            (name: "General", colorRGBA: defaultColor, isDefault: true)
        ]

        for name in nonDefaultNames {
            let color = RGBAColor.nextDistinctAreaColor(existing: usedColors, preferredFirst: defaultColor)
            usedColors.append(color)
            definitions.append((name: name, colorRGBA: color, isDefault: false))
        }
        return definitions
    }
}
