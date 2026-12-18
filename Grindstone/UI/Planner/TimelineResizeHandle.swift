import AppKit
import SwiftUI

/// Reusable 6 pt top/bottom edge resize handle for Planner timeline blocks.
/// Safely manages `NSCursor.resizeUpDown` push/pop including cleanup on disappear.
struct TimelineResizeHandle: View {
    let edge: ManualBlockResizeEdge
    let isEnabled: Bool
    let onChanged: (_ edge: ManualBlockResizeEdge, _ targetY: CGFloat) -> Void
    let onEnded: (_ edge: ManualBlockResizeEdge, _ targetY: CGFloat) -> Void

    @State private var isHovered = false

    var body: some View {
        Color.clear
            .frame(height: 6)
            .contentShape(Rectangle())
            .onHover { hovering in
                if hovering && !isHovered {
                    isHovered = true
                    NSCursor.resizeUpDown.push()
                } else if !hovering && isHovered {
                    isHovered = false
                    NSCursor.pop()
                }
            }
            .highPriorityGesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .named("planner-grid"))
                    .onChanged { value in
                        guard isEnabled else { return }
                        onChanged(edge, value.location.y)
                    }
                    .onEnded { value in
                        guard isEnabled else { return }
                        onEnded(edge, value.location.y)
                    }
            )
            .onDisappear {
                if isHovered {
                    NSCursor.pop()
                    isHovered = false
                }
            }
    }
}
