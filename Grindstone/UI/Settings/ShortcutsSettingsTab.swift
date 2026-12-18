import AppKit
import Carbon.HIToolbox
import SwiftUI

struct ShortcutsSettingsTab: View {
    @Bindable var preferences: PreferencesStore

    @State private var recordingAction: HotKeyAction?
    @State private var keyMonitor: Any?

    var body: some View {
        Form {
            Section("Global Keyboard Shortcuts") {
                ForEach(HotKeyAction.allCases) { action in
                    ShortcutRow(
                        action: action,
                        shortcut: preferences.shortcut(for: action),
                        isRecording: recordingAction == action,
                        onStartRecording: { beginRecording(for: action) },
                        onStopRecording: { stopRecording() },
                        onClear: {
                            stopRecording()
                            preferences.setShortcut(nil, for: action)
                        }
                    )
                }
            }

            Section {
                HStack {
                    Text("Click a shortcut and press a modifier + key combination (Esc to cancel).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset Defaults") {
                        stopRecording()
                        preferences.resetShortcutsToDefaults()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onDisappear {
            stopRecording()
        }
    }

    private func beginRecording(for action: HotKeyAction) {
        stopRecording()
        recordingAction = action

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) {
                stopRecording()
                return nil
            }
            if event.keyCode == UInt16(kVK_Delete) && event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                preferences.setShortcut(nil, for: action)
                stopRecording()
                return nil
            }
            if let captured = HotKeyShortcut.from(modifierFlags: event.modifierFlags, keyCode: event.keyCode) {
                preferences.setShortcut(captured, for: action)
                stopRecording()
                return nil
            }
            return nil
        }
    }

    private func stopRecording() {
        recordingAction = nil
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}

private struct ShortcutRow: View {
    let action: HotKeyAction
    let shortcut: HotKeyShortcut?
    let isRecording: Bool
    let onStartRecording: () -> Void
    let onStopRecording: () -> Void
    let onClear: () -> Void

    var body: some View {
        HStack {
            Text(action.displayName)
            Spacer()

            Button {
                if isRecording {
                    onStopRecording()
                } else {
                    onStartRecording()
                }
            } label: {
                Text(buttonLabel)
                    .font(.system(.callout, design: .monospaced))
                    .frame(minWidth: 96)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
            }
            .buttonStyle(.bordered)
            .tint(isRecording ? Color.accentColor : nil)

            Button(action: onClear) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .disabled(shortcut == nil)
            .opacity(shortcut == nil ? 0.3 : 1)
            .help("Clear shortcut")
        }
    }

    private var buttonLabel: String {
        if isRecording {
            return "Press keys…"
        }
        return shortcut?.displayString ?? "Record"
    }
}
