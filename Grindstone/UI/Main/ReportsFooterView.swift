import SwiftUI

struct ReportsFooterView: View {
    let onViewReport: () -> Void

    var body: some View {
        Button(action: onViewReport) {
            Label("View Report", systemImage: "list.bullet.rectangle")
                .font(.caption)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }
}
