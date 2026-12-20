import SwiftUI

struct PastReportsCalendarView: View {
    let coordinator: AppCoordinator

    @Environment(\.openWindow) private var openWindow
    @State private var displayedMonth: Date = Calendar.current.startOfDay(for: Date())

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    private var activeDayNumbers: Set<Int> {
        _ = coordinator.sessionsRevision
        _ = coordinator.manualBlocksRevision
        return coordinator.activeDayNumbers(inMonthContaining: displayedMonth)
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        let offset = max(0, calendar.firstWeekday - 1)
        return Array(symbols[offset...]) + Array(symbols[..<offset])
    }

    private var calendarCells: [CalendarDayCell] {
        let comps = calendar.dateComponents([.year, .month], from: displayedMonth)
        guard
            let firstOfMonth = calendar.date(from: comps),
            let dayRange = calendar.range(of: .day, in: .month, for: firstOfMonth)
        else { return [] }

        let firstWeekday = calendar.component(.weekday, from: firstOfMonth)
        let leadingBlanks = (firstWeekday - calendar.firstWeekday + 7) % 7

        var cells: [CalendarDayCell] = (0..<leadingBlanks).map { CalendarDayCell.blank(id: -$0 - 1) }
        for day in dayRange {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: firstOfMonth) {
                cells.append(CalendarDayCell(id: day, dayNumber: day, date: date))
            }
        }
        return cells
    }

    var body: some View {
        VStack(spacing: 14) {
            monthHeader
            weekdayHeader
            dayGrid
            Spacer(minLength: 0)
            legendFooter
        }
        .padding(18)
        .frame(minWidth: 340, idealWidth: 360, minHeight: 360, idealHeight: 380)
        .navigationTitle("Past Reports")
    }

    private var monthHeader: some View {
        HStack {
            Text(TimeFormatters.monthYear.string(from: displayedMonth))
                .font(.title3)
                .fontWeight(.semibold)

            Spacer()

            Button("Today") {
                displayedMonth = calendar.startOfDay(for: Date())
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            HStack(spacing: 4) {
                Button {
                    shiftMonth(by: -1)
                } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Previous month")

                Button {
                    shiftMonth(by: 1)
                } label: {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Next month")
            }
        }
    }

    private var weekdayHeader: some View {
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var dayGrid: some View {
        let activeDays = activeDayNumbers
        let accentColor = coordinator.preferences.defaultAreaColor

        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(calendarCells) { cell in
                if let dayNumber = cell.dayNumber, let date = cell.date {
                    let hasSessions = activeDays.contains(dayNumber)
                    let isToday = calendar.isDateInToday(date)

                    Button {
                        coordinator.selectedReportDate = calendar.startOfDay(for: date)
                        openWindow(id: SceneID.dayReport)
                    } label: {
                        VStack(spacing: 3) {
                            Text("\(dayNumber)")
                                .font(.callout)
                                .fontWeight(hasSessions || isToday ? .semibold : .regular)
                                .foregroundStyle(hasSessions ? .primary : .secondary)
                                .monospacedDigit()

                            Circle()
                                .fill(hasSessions ? accentColor : Color.clear)
                                .frame(width: 5, height: 5)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(hasSessions ? accentColor.opacity(0.16) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(
                                    isToday ? accentColor.opacity(0.75) : Color.clear,
                                    lineWidth: 1.25
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!hasSessions)
                    .help(hasSessions ? "View daily report" : "No activity recorded")
                } else {
                    Color.clear
                        .frame(height: 36)
                }
            }
        }
    }

    private var legendFooter: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(coordinator.preferences.defaultAreaColor)
                .frame(width: 7, height: 7)
            Text("Click a highlighted day to open its daily report.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
    }

    private func shiftMonth(by delta: Int) {
        if let shifted = calendar.date(byAdding: .month, value: delta, to: displayedMonth) {
            displayedMonth = shifted
        }
    }
}

private struct CalendarDayCell: Identifiable {
    let id: Int
    let dayNumber: Int?
    let date: Date?

    static func blank(id: Int) -> CalendarDayCell {
        CalendarDayCell(id: id, dayNumber: nil, date: nil)
    }
}
