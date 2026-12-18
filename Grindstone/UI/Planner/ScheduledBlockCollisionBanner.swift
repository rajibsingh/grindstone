import SwiftUI

/// Non-blocking prompt banner surfaced 1 minute before a running timer reaches a scheduled manual block.
/// The timer continues running while waiting for the user's choice.
struct ScheduledBlockCollisionBanner: View {
    let prompt: ScheduledBlockCollisionPrompt
    let pauseColor: Color
    let onStopAndLog: () -> Void
    let onPushForward: () -> Void
    let onDeleteBlock: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "clock.badge.exclamationmark.fill")
                    .font(.caption)
                    .foregroundStyle(pauseColor)

                Text("Upcoming: \"\(prompt.manualBlock.title)\" at \(TimeFormatters.shortTime.string(from: prompt.manualBlock.startedAt))")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .lineLimit(2)

                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                Button("Stop & Log", action: onStopAndLog)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)

                Button("Push Forward", action: onPushForward)
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                Button("Delete Block", role: .destructive, action: onDeleteBlock)
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(pauseColor.opacity(0.14))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(pauseColor.opacity(0.45), lineWidth: 1)
        )
    }
}
