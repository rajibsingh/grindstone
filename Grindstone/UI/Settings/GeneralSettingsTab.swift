import SwiftUI

struct GeneralSettingsTab: View {
    @Bindable var preferences: PreferencesStore
    let launchAtLoginService: LaunchAtLoginService

    @State private var launchAtLogin: Bool = false

    var body: some View {
        Form {
            Section("Window") {
                Toggle("Keep Grindstone always on top", isOn: $preferences.alwaysOnTop)
                Text("Keeps the timer pane floating above other apps and across Spaces. Synced with the pin button on the main window.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Startup") {
                Toggle("Launch Grindstone at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        if !launchAtLoginService.setEnabled(newValue) {
                            launchAtLogin = launchAtLoginService.isEnabled
                        }
                    }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            launchAtLogin = launchAtLoginService.isEnabled
        }
    }
}
