import SwiftUI

struct AppearanceSettingsTab: View {
    @Bindable var preferences: PreferencesStore

    var body: some View {
        Form {
            Section("Timeline & Area Colors") {
                ColorPicker(
                    "Pause period color",
                    selection: Binding(
                        get: { preferences.pauseColor },
                        set: { preferences.pauseColor = $0 }
                    ),
                    supportsOpacity: false
                )

                ColorPicker(
                    "Default new area color",
                    selection: Binding(
                        get: { preferences.defaultAreaColor },
                        set: { preferences.defaultAreaColor = $0 }
                    ),
                    supportsOpacity: false
                )

                Text("Each area has its own color, shared by all activities and tasks assigned to it. Gray and amber tones are reserved for paused intervals.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Spacer()
                    Button("Reset to Default Colors") {
                        preferences.resetColorsToDefaults()
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
