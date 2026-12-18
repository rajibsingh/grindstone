import Foundation
import SwiftData
import SwiftUI

/// Immutable, value-type projection of a task (name + per-task color) for domain logic and UI.
struct TaskDescriptor: Identifiable, Codable, Equatable, Hashable, Sendable {
    let id: UUID
    let name: String
    let colorRGBA: RGBAColor

    init(id: UUID = UUID(), name: String, colorRGBA: RGBAColor = .defaultFocusBlue) {
        self.id = id
        self.name = name
        self.colorRGBA = colorRGBA
    }

    var color: Color {
        colorRGBA.color
    }
}

/// Persisted Task entity. Legacy `workMinutes` / `restMinutes` properties retain defaults
/// so existing SwiftData stores migrate cleanly without data loss.
@Model
final class PomodoroTask {
    var id: UUID
    var name: String
    var workMinutes: Int = 25
    var restMinutes: Int = 5
    var colorData: Data? = nil
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        colorRGBA: RGBAColor = .defaultFocusBlue,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.workMinutes = 25
        self.restMinutes = 5
        self.colorData = JSONCodec.encode(colorRGBA)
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

    var descriptor: TaskDescriptor {
        TaskDescriptor(
            id: id,
            name: name,
            colorRGBA: colorRGBA
        )
    }
}
