import Foundation
import Testing
@testable import Grindstone

@Suite("TaskDayResolver")
struct TaskDayResolverTests {
    private let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 0, minute: 0))!
    }

    private func makeAreas() -> (defaultArea: AreaDescriptor, health: AreaDescriptor, professional: AreaDescriptor, map: [UUID: AreaDescriptor]) {
        let general = AreaDescriptor(name: "General", colorRGBA: RGBAColor.activityPalette[0], isDefault: true)
        let health = AreaDescriptor(name: "Health", colorRGBA: RGBAColor.activityPalette[2], isDefault: false)
        let professional = AreaDescriptor(name: "Professional", colorRGBA: RGBAColor.activityPalette[1], isDefault: false)
        let map = Dictionary(uniqueKeysWithValues: [general, health, professional].map { ($0.id, $0) })
        return (general, health, professional, map)
    }

    @Test("One-off overdue task rolls over to Today, shows Incomplete on original due day, and moves to completion day once checked off")
    func oneOffOverdueRolloverAndCompletionDate() {
        let areas = makeAreas()
        // Dec 14, 2026 = Monday; Dec 15 = Tuesday; Dec 16 = Wednesday
        let mon = day(2026, 12, 14)
        let tue = day(2026, 12, 15)
        let wed = day(2026, 12, 16)

        let task = TaskItemRecord(
            name: "Submit expense report",
            details: "Q4 receipts",
            areaID: areas.professional.id,
            dueDate: mon,
            isRecurring: false,
            recurrenceStartDate: mon,
            createdAt: mon
        )

        // On Today (Wednesday): rolls over as Overdue (originalDate = Monday)
        let wedResolved = TaskDayResolver.resolve(
            forDay: wed,
            today: wed,
            tasks: [task],
            completions: [],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )
        #expect(wedResolved.activeTasks.count == 1)
        #expect(wedResolved.activeTasks[0].status == .overdue(originalDate: mon))
        #expect(wedResolved.activeTasks[0].isEditable)

        // On Monday (past due date): displayed as Incomplete (retroactively checkable)
        let monResolved = TaskDayResolver.resolve(
            forDay: mon,
            today: wed,
            tasks: [task],
            completions: [],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )
        #expect(monResolved.activeTasks.count == 1)
        #expect(monResolved.activeTasks[0].status == .incomplete)
        #expect(monResolved.activeTasks[0].isCompletable)

        // On Tuesday (intermediate past day): not duplicated
        let tueResolved = TaskDayResolver.resolve(
            forDay: tue,
            today: wed,
            tasks: [task],
            completions: [],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )
        #expect(tueResolved.activeTasks.isEmpty)

        // Completed on Wednesday (and later backdated to Tuesday): lives solely in Completed section of completion day
        let completion = TaskCompletionRecord(
            taskID: task.id,
            scheduledDate: mon,
            completedDate: tue,
            completedAt: wed,
            taskNameSnapshot: task.name,
            detailsSnapshot: task.details,
            areaID: areas.professional.id,
            areaNameSnapshot: areas.professional.name,
            areaColorSnapshotRGBA: areas.professional.colorRGBA,
            wasRecurring: false
        )

        let monAfter = TaskDayResolver.resolve(
            forDay: mon,
            today: wed,
            tasks: [task],
            completions: [completion],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )
        let tueAfter = TaskDayResolver.resolve(
            forDay: tue,
            today: wed,
            tasks: [task],
            completions: [completion],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )
        let wedAfter = TaskDayResolver.resolve(
            forDay: wed,
            today: wed,
            tasks: [task],
            completions: [completion],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )

        #expect(monAfter.activeTasks.isEmpty)
        #expect(monAfter.completedTasks.isEmpty)
        #expect(tueAfter.completedTasks.count == 1)
        #expect(tueAfter.completedTasks[0].completion.taskNameSnapshot == "Submit expense report")
        #expect(wedAfter.activeTasks.isEmpty)
        #expect(wedAfter.completedTasks.isEmpty)
    }

    @Test("Weekly recurring task rolls over until next recurrence day, then leaves missed day Incomplete")
    func weeklyRecurringRolloverStopsOnNextRecurrence() {
        let areas = makeAreas()
        // Dec 14, 2026 = Mon, Dec 15 = Tue, Dec 16 = Wed, Dec 17 = Thu, Dec 21 = next Mon
        let mon = day(2026, 12, 14)
        let tue = day(2026, 12, 15)
        let thu = day(2026, 12, 17)
        let nextMon = day(2026, 12, 21)

        let workout = TaskItemRecord(
            name: "Strength Training",
            areaID: areas.health.id,
            isRecurring: true,
            recurrence: .weekly([.monday, .thursday]),
            recurrenceStartDate: mon,
            createdAt: mon
        )

        // On Tuesday (no recurrence on Tue): Monday rolls over as Overdue
        let onTue = TaskDayResolver.resolve(
            forDay: tue,
            today: tue,
            tasks: [workout],
            completions: [],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )
        #expect(onTue.activeTasks.count == 1)
        #expect(onTue.activeTasks[0].status == .overdue(originalDate: mon))
        #expect(onTue.activeTasks[0].scheduledDate == mon)

        // On Thursday (recurrence IS on Thu): Thursday shows fresh Due occurrence (Monday does not roll over onto Thu)
        let onThu = TaskDayResolver.resolve(
            forDay: thu,
            today: thu,
            tasks: [workout],
            completions: [],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )
        #expect(onThu.activeTasks.count == 1)
        #expect(onThu.activeTasks[0].status == .due)
        #expect(onThu.activeTasks[0].scheduledDate == thu)

        // Paging back to Monday when today is Thursday: Monday is marked Incomplete
        let monFromThu = TaskDayResolver.resolve(
            forDay: mon,
            today: thu,
            tasks: [workout],
            completions: [],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )
        #expect(monFromThu.activeTasks.count == 1)
        #expect(monFromThu.activeTasks[0].status == .incomplete)

        // Paging forward to next Monday (future): read-only upcoming preview
        let futureMon = TaskDayResolver.resolve(
            forDay: nextMon,
            today: thu,
            tasks: [workout],
            completions: [],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )
        #expect(futureMon.activeTasks.count == 1)
        #expect(futureMon.activeTasks[0].status == .upcomingReadOnly)
        #expect(!futureMon.activeTasks[0].isEditable)
        #expect(!futureMon.activeTasks[0].isCompletable)
    }

    @Test("Daily recurring task marks missed yesterday Incomplete and shows fresh Today occurrence without rollover")
    func dailyRecurringResetsEachDay() {
        let areas = makeAreas()
        let mon = day(2026, 12, 14)
        let tue = day(2026, 12, 15)

        let journal = TaskItemRecord(
            name: "Daily Journal",
            areaID: areas.defaultArea.id,
            isRecurring: true,
            recurrence: .daily,
            recurrenceStartDate: mon,
            createdAt: mon
        )

        let onTue = TaskDayResolver.resolve(
            forDay: tue,
            today: tue,
            tasks: [journal],
            completions: [],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )
        #expect(onTue.activeTasks.count == 1)
        #expect(onTue.activeTasks[0].status == .due)
        #expect(onTue.activeTasks[0].scheduledDate == tue)

        let onMon = TaskDayResolver.resolve(
            forDay: mon,
            today: tue,
            tasks: [journal],
            completions: [],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )
        #expect(onMon.activeTasks.count == 1)
        #expect(onMon.activeTasks[0].status == .incomplete)
    }

    @Test("Archived recurring task disappears from archived day forward while preserving past completions")
    func archivedRecurringPreservesHistory() {
        let areas = makeAreas()
        let mon = day(2026, 12, 14)
        let tue = day(2026, 12, 15)
        let wed = day(2026, 12, 16)

        let archived = TaskItemRecord(
            name: "Stretch",
            areaID: areas.health.id,
            isRecurring: true,
            recurrence: .daily,
            recurrenceStartDate: mon,
            archivedOnDay: tue,
            createdAt: mon
        )
        let monCompletion = TaskCompletionRecord(
            taskID: archived.id,
            scheduledDate: mon,
            completedDate: mon,
            completedAt: mon.addingTimeInterval(3600),
            taskNameSnapshot: "Stretch",
            areaID: areas.health.id,
            areaNameSnapshot: "Health",
            areaColorSnapshotRGBA: areas.health.colorRGBA,
            wasRecurring: true
        )

        let onMon = TaskDayResolver.resolve(
            forDay: mon,
            today: wed,
            tasks: [archived],
            completions: [monCompletion],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )
        let onTue = TaskDayResolver.resolve(
            forDay: tue,
            today: wed,
            tasks: [archived],
            completions: [monCompletion],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )

        #expect(onMon.completedTasks.count == 1)
        #expect(onTue.activeTasks.isEmpty)
    }

    @Test("Active tasks sort alphabetically by Area initially and honor manual reordering while grouping new tasks with their Area")
    func areaGroupedInitialSortAndManualReordering() {
        let areas = makeAreas()
        let today = day(2026, 12, 16)

        let taskPro = TaskItemRecord(
            name: "Ship PR",
            areaID: areas.professional.id,
            dueDate: today,
            createdAt: today.addingTimeInterval(10)
        )
        let taskGeneral = TaskItemRecord(
            name: "Pay bills",
            areaID: areas.defaultArea.id,
            dueDate: today,
            createdAt: today.addingTimeInterval(20)
        )
        let taskHealth = TaskItemRecord(
            name: "Run 5k",
            areaID: areas.health.id,
            dueDate: today,
            createdAt: today.addingTimeInterval(30)
        )

        // Initial: alphabetical by Area (General, Health, Professional)
        let initial = TaskDayResolver.resolve(
            forDay: today,
            today: today,
            tasks: [taskPro, taskGeneral, taskHealth],
            completions: [],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )
        #expect(initial.activeTasks.map(\.task.name) == ["Pay bills", "Run 5k", "Ship PR"])

        // After manual reorder: [Ship PR (0), Pay bills (1), Run 5k (2)] + newly added Professional task (nil)
        let reorderedPro = TaskItemRecord(
            id: taskPro.id,
            name: taskPro.name,
            areaID: taskPro.areaID,
            dueDate: today,
            manualSortOrder: 0,
            createdAt: taskPro.createdAt
        )
        let reorderedGeneral = TaskItemRecord(
            id: taskGeneral.id,
            name: taskGeneral.name,
            areaID: taskGeneral.areaID,
            dueDate: today,
            manualSortOrder: 1,
            createdAt: taskGeneral.createdAt
        )
        let reorderedHealth = TaskItemRecord(
            id: taskHealth.id,
            name: taskHealth.name,
            areaID: taskHealth.areaID,
            dueDate: today,
            manualSortOrder: 2,
            createdAt: taskHealth.createdAt
        )
        let newlyAddedPro = TaskItemRecord(
            name: "Write design doc",
            areaID: areas.professional.id,
            dueDate: today,
            manualSortOrder: nil,
            createdAt: today.addingTimeInterval(40)
        )

        let afterReorder = TaskDayResolver.resolve(
            forDay: today,
            today: today,
            tasks: [reorderedHealth, newlyAddedPro, reorderedGeneral, reorderedPro],
            completions: [],
            areasByID: areas.map,
            defaultArea: areas.defaultArea,
            calendar: calendar
        )
        #expect(afterReorder.activeTasks.map(\.task.name) == ["Ship PR", "Write design doc", "Pay bills", "Run 5k"])
    }
}
