import Foundation

/// Serializable drag-and-drop payload shared between the Tasks pane (reordering + dragging out)
/// and the Planner timeline (dropping onto Manual Time Blocks or empty time slots).
enum TaskDragPayload: Codable, Equatable, Hashable, Sendable {
    static let prefix = "grindstone.task.drag:"

    case active(
        taskID: UUID,
        scheduledDate: Date,
        name: String,
        areaID: UUID,
        areaName: String,
        durationMinutes: Int
    )
    case completed(
        completionID: UUID,
        taskID: UUID,
        name: String,
        areaID: UUID,
        areaName: String,
        durationMinutes: Int
    )

    var taskID: UUID {
        switch self {
        case .active(let taskID, _, _, _, _, _): return taskID
        case .completed(_, let taskID, _, _, _, _): return taskID
        }
    }

    var name: String {
        switch self {
        case .active(_, _, let name, _, _, _): return name
        case .completed(_, _, let name, _, _, _): return name
        }
    }

    var areaID: UUID {
        switch self {
        case .active(_, _, _, let areaID, _, _): return areaID
        case .completed(_, _, _, let areaID, _, _): return areaID
        }
    }

    var areaName: String {
        switch self {
        case .active(_, _, _, _, let areaName, _): return areaName
        case .completed(_, _, _, _, let areaName, _): return areaName
        }
    }

    var durationMinutes: Int {
        switch self {
        case .active(_, _, _, _, _, let mins): return TaskItemRecord.normalizedDurationMinutes(mins)
        case .completed(_, _, _, _, _, let mins): return TaskItemRecord.normalizedDurationMinutes(mins)
        }
    }

    func encodedString() -> String {
        guard let data = JSONCodec.encode(self),
              let json = String(data: data, encoding: .utf8) else {
            return ""
        }
        return Self.prefix + json
    }

    static func decode(from string: String) -> TaskDragPayload? {
        guard string.hasPrefix(prefix) else { return nil }
        let jsonPart = String(string.dropFirst(prefix.count))
        guard let data = jsonPart.data(using: .utf8) else { return nil }
        return JSONCodec.decode(TaskDragPayload.self, from: data)
    }
}

/// Error returned when a dragged task cannot fit into the open gap at the drop location.
struct TaskDropFitError: Error, Equatable, Identifiable, Sendable {
    let id = UUID()
    let taskName: String
    let requiredMinutes: Int

    var message: String {
        let formatted = DurationFormatter.humanReadable(seconds: requiredMinutes * 60)
        return "\"\(taskName)\" requires \(formatted), which does not fit in this time slot. Choose a wider open gap or adjust the task's duration."
    }
}
