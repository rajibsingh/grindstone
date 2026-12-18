import SwiftUI

struct TimerControlsView: View {
    let isRunning: Bool
    let hasActiveSession: Bool
    let primaryButtonTitle: String
    let isEnabled: Bool
    let activeColor: Color
    let onDiscard: () -> Void
    let onTogglePlayPause: () -> Void
    let onStopAndLog: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onDiscard) {
                Label("Discard", systemImage: "arrow.counterclockwise")
                    .labelStyle(.titleAndIcon)
                    .font(.caption.weight(.medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .disabled(!isEnabled || !hasActiveSession)
            .help("Reset timer to 00:00 without logging")

            Button(action: onTogglePlayPause) {
                Label(
                    primaryButtonTitle,
                    systemImage: isRunning ? "pause.fill" : "play.fill"
                )
                .labelStyle(.titleAndIcon)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(activeColor)
            .controlSize(.regular)
            .disabled(!isEnabled)
            .help("\(primaryButtonTitle) timer")

            Button(action: onStopAndLog) {
                Label("Stop", systemImage: "stop.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.caption.weight(.medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .disabled(!isEnabled || !hasActiveSession)
            .help("Stop and log tracked session (sessions under 1 minute are ignored)")
        }
    }
}
