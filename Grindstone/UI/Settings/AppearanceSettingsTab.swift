import SwiftUI

struct AppearanceSettingsTab: View {
    @Bindable var preferences: PreferencesStore

    var body: some View {
        Form {
            Section("Timeline & Task Colors") {
                ColorPicker(
                    "Pause period color",
                    selection: Binding(
                        get: { preferences.pauseColor },
                        set: { preferences.pauseColor = $0 }
                    ),
                    supportsOpacity: false
                )

                ColorPicker(
                    "Default new task color",
                    selection: Binding(
                        get: { preferences.defaultTaskColor },
                        set: { preferences.defaultTaskColor = $0 }
                    ),
                    supportsOpacity: false
                )

                Text("Each task has its own color in the Task Editor. Gray and amber tones are reserved for paused intervals.")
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
