import Foundation
import Testing
@testable import Grindstone

@Suite("SecondaryWindowPlacement & PlannerDayHeader")
struct WindowPlacementAndDayHeaderTests {
    @Test("Places secondary window to the left of main window when room is available, top-aligned")
    func placesLeftOfMainWindow() {
        let visibleFrame = NSRect(x: 0, y: 0, width: 1920, height: 1080)
        let mainFrame = NSRect(x: 1460, y: 280, width: 440, height: 780)
        let size = NSSize(width: 360, height: 235)

        let origin = SecondaryWindowPlacement.adjacentOrigin(
            for: size,
            relativeTo: mainFrame,
            in: visibleFrame,
            gap: 12
        )

        #expect(origin.x == mainFrame.minX - 12 - size.width)
        #expect(origin.y == mainFrame.maxY - size.height)
    }

    @Test("Flips secondary window to the right of main window when there is not enough room on the left")
    func flipsRightWhenLeftHasNoRoom() {
        let visibleFrame = NSRect(x: 0, y: 0, width: 1920, height: 1080)
        let mainFrame = NSRect(x: 40, y: 200, width: 440, height: 780)
        let size = NSSize(width: 360, height: 235)

        let origin = SecondaryWindowPlacement.adjacentOrigin(
            for: size,
            relativeTo: mainFrame,
            in: visibleFrame,
            gap: 12
        )

        #expect(origin.x == mainFrame.maxX + 12)
        #expect(origin.y == mainFrame.maxY - size.height)
    }

    @Test("Cascades secondary window slightly when another secondary window already occupies the exact origin")
    func cascadesOverlappingSecondaryWindow() {
        let visibleFrame = NSRect(x: 0, y: 0, width: 1920, height: 1080)
        let mainFrame = NSRect(x: 1460, y: 280, width: 440, height: 780)
        let size = NSSize(width: 520, height: 480)

        let first = SecondaryWindowPlacement.adjacentOrigin(
            for: size,
            relativeTo: mainFrame,
            in: visibleFrame,
            gap: 12,
            cascadeStep: 24
        )
        let second = SecondaryWindowPlacement.adjacentOrigin(
            for: size,
            relativeTo: mainFrame,
            in: visibleFrame,
            existingOrigins: [first],
            gap: 12,
            cascadeStep: 24
        )

        #expect(second.x == first.x - 24)
        #expect(second.y == first.y - 24)
    }

    @Test("Formats Planner day pager eyebrow and title labels across today, yesterday, tomorrow, other days, and other years")
    func formatsPlannerDayHeaders() {
        var calendar = Calendar(identifier: .gregorian)
        let utc = TimeZone(secondsFromGMT: 0)!
        calendar.timeZone = utc
        let locale = Locale(identifier: "en_US_POSIX")

        let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 10))!
        let yesterday = PlannerDayHeader.shiftedDay(from: today, byDays: -1, calendar: calendar)
        let tomorrow = PlannerDayHeader.shiftedDay(from: today, byDays: 1, calendar: calendar)
        let earlierSameYear = PlannerDayHeader.shiftedDay(from: today, byDays: -5, calendar: calendar) // Mon Dec 14, 2026
        let nextYear = calendar.date(from: DateComponents(year: 2027, month: 1, day: 2))! // Sat Jan 2, 2027

        #expect(PlannerDayHeader.eyebrow(for: today, relativeTo: today, calendar: calendar, locale: locale) == "TODAY")
        #expect(PlannerDayHeader.title(for: today, relativeTo: today, calendar: calendar, locale: locale) == "Saturday, Dec 19")

        #expect(PlannerDayHeader.eyebrow(for: yesterday, relativeTo: today, calendar: calendar, locale: locale) == "YESTERDAY")
        #expect(PlannerDayHeader.title(for: yesterday, relativeTo: today, calendar: calendar, locale: locale) == "Friday, Dec 18")

        #expect(PlannerDayHeader.eyebrow(for: tomorrow, relativeTo: today, calendar: calendar, locale: locale) == "TOMORROW")
        #expect(PlannerDayHeader.title(for: tomorrow, relativeTo: today, calendar: calendar, locale: locale) == "Sunday, Dec 20")

        #expect(PlannerDayHeader.eyebrow(for: earlierSameYear, relativeTo: today, calendar: calendar, locale: locale) == "MONDAY")
        #expect(PlannerDayHeader.title(for: earlierSameYear, relativeTo: today, calendar: calendar, locale: locale) == "Dec 14")

        #expect(PlannerDayHeader.eyebrow(for: nextYear, relativeTo: today, calendar: calendar, locale: locale) == "SATURDAY")
        #expect(PlannerDayHeader.title(for: nextYear, relativeTo: today, calendar: calendar, locale: locale) == "Jan 2, 2027")
    }

    @Test("Decodes legacy TimerSnapshot JSON containing taskID into activityID")
    func decodesLegacyTimerSnapshotTaskID() throws {
        let id = UUID()
        let savedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let json = """
        {
            "taskID": "\(id.uuidString)",
            "elapsedSeconds": 180,
            "sessionNotes": "Legacy note",
            "savedAt": \(savedAt.timeIntervalSinceReferenceDate)
        }
        """
        let data = try #require(json.data(using: .utf8))
        let decoded = try JSONDecoder().decode(TimerSnapshot.self, from: data)
        #expect(decoded.activityID == id)
        #expect(decoded.elapsedSeconds == 180)
        #expect(decoded.sessionNotes == "Legacy note")
    }

    @MainActor
    @Test("PreferencesStore falls back to legacy defaultTaskColor key when defaultActivityColor is absent")
    func preferencesStoreFallsBackToLegacyColorKey() {
        let suiteName = "com.grindstone.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let legacyColor = RGBAColor.activityPalette[4]
        defaults.set(JSONCodec.encode(legacyColor), forKey: "grindstone.pref.defaultTaskColor")

        let store = PreferencesStore(defaults: defaults)
        #expect(store.defaultAreaColorRGBA == legacyColor)
    }

    @Test("Resizing for collapsible Tasks pane keeps right edge anchored on screen")
    func resizingForTasksPaneKeepsRightEdgeAnchored() {
        let visibleFrame = NSRect(x: 0, y: 0, width: 1920, height: 1080)
        let collapsed = NSRect(x: 1462, y: 280, width: 440, height: 780)

        let expanded = SecondaryWindowPlacement.resizedFrameForSidePane(
            currentFrame: collapsed,
            visibleFrame: visibleFrame,
            isExpanding: true,
            paneWidth: 340
        )
        #expect(expanded.width == 780)
        #expect(expanded.maxX == collapsed.maxX)

        let reCollapsed = SecondaryWindowPlacement.resizedFrameForSidePane(
            currentFrame: expanded,
            visibleFrame: visibleFrame,
            isExpanding: false,
            paneWidth: 340
        )
        #expect(reCollapsed.width == 440)
        #expect(reCollapsed.maxX == collapsed.maxX)
    }

    @Test("Centers floating New Task popup over main window and clamps within visible screen bounds")
    func centersPopupOverMainWindow() {
        let visibleFrame = NSRect(x: 0, y: 0, width: 1920, height: 1080)
        let mainFrame = NSRect(x: 1120, y: 200, width: 780, height: 780)
        let popupSize = NSSize(width: 375, height: 340)

        let origin = SecondaryWindowPlacement.centeredOrigin(
            for: popupSize,
            over: mainFrame,
            in: visibleFrame
        )

        #expect(origin.x == mainFrame.midX - popupSize.width / 2)
        #expect(origin.y == mainFrame.midY - popupSize.height / 2)
    }
}
