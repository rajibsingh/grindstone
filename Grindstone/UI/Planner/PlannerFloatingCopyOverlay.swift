import SwiftUI

/// Renders the floating copy preview over the Planner timeline, snapping only into open gaps
/// large enough to fit the copied block's duration (`click` to place, `Esc` to cancel).
struct PlannerFloatingCopyOverlay: View {
    let sourceBlock: ManualTimeBlockRecord
    let sourceAreaColor: Color?
    let isInteractiveOverlay: Bool
    let dayStart: Date
    let dayEnd: Date
    let now: Date
    let occupiedRanges: [TimeRange]
    @Binding var cursorY: CGFloat?
    let onCommit: (_ source: ManualTimeBlockRecord, _ start: Date, _ end: Date) -> Void

    var body: some View {
        let fallbackDate = (now >= dayStart && now <= dayEnd) ? now : sourceBlock.startedAt
        let effectiveCursorY = cursorY ?? PlannerTimelineMetrics.yPosition(for: fallbackDate, dayStart: dayStart)
        let cursorTime = PlannerTimelineMetrics.date(forY: effectiveCursorY, dayStart: dayStart)
        let snapped = PlannerCollisionResolver.floatingSnapRange(
            duration: sourceBlock.durationInterval,
            cursorTime: cursorTime,
            occupied: occupiedRanges,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        let ghostHeight = PlannerTimelineMetrics.height(forDuration: sourceBlock.durationInterval, minimum: 16)

        ZStack(alignment: .topLeading) {
            if isInteractiveOverlay {
                Color.clear
                    .contentShape(Rectangle())
                    .onContinuousHover(coordinateSpace: .named("planner-grid")) { phase in
                        if case .active(let location) = phase {
                            cursorY = location.y
                        }
                    }
                    .onTapGesture {
                        if let snapped {
                            onCommit(sourceBlock, snapped.start, snapped.end)
                        }
                    }
            }

            if let snapped {
                let snappedY = PlannerTimelineMetrics.yPosition(for: snapped.start, dayStart: dayStart)
                ghostCard(
                    title: sourceBlock.title,
                    subtitle: "Click to place · \(TimeFormatters.timeRange(from: snapped.start, to: snapped.end))",
                    isValid: true
                )
                .frame(height: ghostHeight)
                .padding(.horizontal, 4)
                .offset(y: snappedY)
                .allowsHitTesting(false)
            } else {
                let clampedTop = min(
                    max(0, effectiveCursorY - ghostHeight / 2),
                    PlannerTimelineMetrics.totalHeight - ghostHeight
                )
                let mins = max(5, Int((sourceBlock.durationInterval / 60).rounded()))
                ghostCard(
                    title: sourceBlock.title,
                    subtitle: "Needs a \(mins)m open gap to snap",
                    isValid: false
                )
                .frame(height: ghostHeight)
                .padding(.horizontal, 4)
                .offset(y: clampedTop)
                .allowsHitTesting(false)
            }
        }
    }

    private func ghostCard(title: String, subtitle: String, isValid: Bool) -> some View {
        let tint: Color = isValid ? (sourceAreaColor ?? .accentColor) : .red
        return RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(tint.opacity(isValid ? 0.16 : 0.10))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        tint.opacity(0.85),
                        style: StrokeStyle(lineWidth: 1.5, dash: [5, 3])
                    )
            )
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(tint)
                        .lineLimit(1)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
            }
            .shadow(color: .black.opacity(0.14), radius: 6, y: 3)
    }
}
