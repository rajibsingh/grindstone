import SwiftUI

struct PreferencesView: View {
    let coordinator: AppCoordinator

    var body: some View {
        TabView {
            GeneralSettingsTab(
                preferences: coordinator.preferences,
                launchAtLoginService: coordinator.launchAtLoginService
            )
            .tabItem {
                Label("General", systemImage: "gearshape")
            }

            AppearanceSettingsTab(preferences: coordinator.preferences)
                .tabItem {
                    Label("Appearance", systemImage: "paintpalette")
                }

            ShortcutsSettingsTab(preferences: coordinator.preferences)
                .tabItem {
                    Label("Shortcuts", systemImage: "command")
                }
        }
        .frame(width: 470, height: 310)
    }
}
