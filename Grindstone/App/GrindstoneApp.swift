import SwiftUI

@main
struct GrindstoneApp: App {
    @State private var coordinator = AppCoordinator()

    var body: some Scene {
        Window("Grindstone", id: SceneID.main) {
            MainTimerView(coordinator: coordinator)
        }
        .defaultSize(
            width: coordinator.preferences.isTasksPaneVisible ? 780 : 440,
            height: 780
        )
        .windowResizability(.contentMinSize)
        .commands {
            GrindstoneCommands(coordinator: coordinator)
        }

        WindowGroup("Activity", id: SceneID.activityEditor, for: ActivityEditorRequest.self) { $request in
            if let request {
                ActivityEditorWindowView(coordinator: coordinator, request: request)
                    .positionAdjacentToMainWindow(using: coordinator.windowController)
            }
        }
        .defaultSize(width: 360, height: 200)
        .windowResizability(.contentSize)

        WindowGroup("Area", id: SceneID.areaEditor, for: AreaEditorRequest.self) { $request in
            if let request {
                AreaEditorWindowView(coordinator: coordinator, request: request)
                    .positionAdjacentToMainWindow(using: coordinator.windowController)
            }
        }
        .defaultSize(width: 360, height: 245)
        .windowResizability(.contentSize)

        Window("New Task", id: SceneID.newTask) {
            NewTaskWindowView(coordinator: coordinator)
                .positionFloatingOverMainWindow(using: coordinator.windowController)
        }
        .defaultSize(width: 375, height: 340)
        .windowResizability(.contentSize)

        Window("Daily Report", id: SceneID.dayReport) {
            DayReportWindowView(coordinator: coordinator)
                .positionAdjacentToMainWindow(using: coordinator.windowController)
        }
        .defaultSize(width: 540, height: 500)

        Window("Past Reports", id: SceneID.pastReports) {
            PastReportsCalendarView(coordinator: coordinator)
                .positionAdjacentToMainWindow(using: coordinator.windowController)
        }
        .defaultSize(width: 360, height: 380)
        .windowResizability(.contentMinSize)

        Settings {
            PreferencesView(coordinator: coordinator)
                .positionAdjacentToMainWindow(using: coordinator.windowController)
        }
    }
}

private struct GrindstoneCommands: Commands {
    let coordinator: AppCoordinator

    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Task…") {
                openWindow(id: SceneID.newTask)
            }
            .keyboardShortcut("n", modifiers: [.command])
        }

        CommandGroup(after: .sidebar) {
            Button(coordinator.preferences.isTasksPaneVisible ? "Hide Tasks Pane" : "Show Tasks Pane") {
                coordinator.toggleTasksPane()
            }
            .keyboardShortcut("\\", modifiers: [.command])
        }

        CommandMenu("Reports") {
            Button("View Report") {
                coordinator.selectedReportDate = coordinator.plannerDisplayedDay
                openWindow(id: SceneID.dayReport)
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])

            Button("Past Reports…") {
                openWindow(id: SceneID.pastReports)
            }
            .keyboardShortcut("r", modifiers: [.command, .option])
        }
    }
}
