import SwiftUI

/// Left-side 24-hour AM/PM time gutter with real layout-frame anchors (`hour-0`...`hour-24`)
/// so `ScrollViewReader` scrolls accurately to any hour.
struct PlannerHourGutterView: View {
    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                Text(PlannerTimelineMetrics.hourLabel(for: hour))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .padding(.trailing, 8)
                    .offset(y: -6)
                    .frame(
                        width: PlannerTimelineMetrics.gutterWidth,
                        height: PlannerTimelineMetrics.hourHeight,
                        alignment: .topTrailing
                    )
                    .id("hour-\(hour)")
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Text(PlannerTimelineMetrics.hourLabel(for: 24))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .padding(.trailing, 8)
                .offset(y: 6)
                .id("hour-24")
        }
        .frame(
            width: PlannerTimelineMetrics.gutterWidth,
            height: PlannerTimelineMetrics.totalHeight,
            alignment: .topTrailing
        )
    }
}

/// Static 24-hour and half-hour horizontal rule lines across the timeline column.
struct PlannerGridLinesView: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0...24, id: \.self) { hour in
                Rectangle()
                    .fill(Color.secondary.opacity(0.18))
                    .frame(height: 0.75)
                    .offset(y: CGFloat(hour) * PlannerTimelineMetrics.hourHeight)

                if hour < 24 {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.08))
                        .frame(height: 0.5)
                        .offset(y: (CGFloat(hour) + 0.5) * PlannerTimelineMetrics.hourHeight)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: PlannerTimelineMetrics.totalHeight, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}

/// Live horizontal red line marking the current wall-clock time on today's timeline.
struct PlannerCurrentTimeLineView: View {
    let now: Date
    let dayStart: Date
    let dayEnd: Date

    var body: some View {
        if now >= dayStart && now <= dayEnd {
            let y = PlannerTimelineMetrics.yPosition(for: now, dayStart: dayStart)
            HStack(spacing: 0) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 8, height: 8)
                    .offset(x: -4)

                Rectangle()
                    .fill(Color.red)
                    .frame(height: 1.5)
            }
            .offset(y: y - 4)
            .allowsHitTesting(false)
        }
    }
}
