import SwiftData
import SwiftUI

@main
struct GrindstoneApp: App {
    @State private var coordinator = AppCoordinator()

    var body: some Scene {
        Window("Grindstone", id: SceneID.main) {
            MainTimerView(coordinator: coordinator)
        }
        .defaultSize(width: 440, height: 780)
        .windowResizability(.contentMinSize)

        WindowGroup("Task", id: SceneID.taskEditor, for: TaskEditorRequest.self) { $request in
            if let request {
                TaskEditorWindowView(coordinator: coordinator, request: request)
            }
        }
        .defaultSize(width: 360, height: 235)
        .windowResizability(.contentSize)

        WindowGroup("Daily Report", id: SceneID.dayReport, for: Date.self) { $date in
            if let date {
                DayReportWindowView(coordinator: coordinator, date: date)
            }
        }
        .defaultSize(width: 520, height: 480)

        Window("Past Reports", id: SceneID.pastReports) {
            PastReportsCalendarView(coordinator: coordinator)
        }
        .defaultSize(width: 360, height: 380)
        .windowResizability(.contentMinSize)

        Settings {
            PreferencesView(coordinator: coordinator)
        }
    }
}
