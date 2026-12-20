import SwiftUI

/// Compact, expandable task creation form pinned at the top of the Tasks pane.
/// Supports quick single-line creation (name + Area) and expands for description,
/// due date (hidden/disabled when recurring), and daily/weekly recurrence schedules.
struct TaskQuickCreateView: View {
    let coordinator: AppCoordinator
    let viewedDay: Date

    @State private var name: String = ""
    @State private var details: String = ""
    @State private var selectedAreaID: UUID?
    @State private var dueDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var hasCustomDueDate = false
    @State private var isRecurring: Bool = false
    @State private var recurrenceFrequency: TaskRecurrencePickerView.RecurrenceFrequency = .daily
    @State private var selectedWeekdays: Set<Weekday> = [Weekday.from(date: Date())]
    @State private var durationMinutes: Int = TaskItemRecord.defaultDurationMinutes
    @State private var isExpanded: Bool = false

    private var selectedArea: AreaDescriptor {
        if let selectedAreaID, let area = coordinator.areaDescriptor(byID: selectedAreaID) {
            return area
        }
        return coordinator.defaultArea
    }

    private var canCreate: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var shortDateLabel: String {
        let cal = Calendar.current
        if cal.isDateInToday(dueDate) { return "Today" }
        if cal.isDateInTomorrow(dueDate) { return "Tomorrow" }
        if cal.isDateInYesterday(dueDate) { return "Yesterday" }
        return TimeFormatters.shortMonthDay.string(from: dueDate)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Compact primary row: Task Name + Expand Details + Add button
            HStack(spacing: 6) {
                TextField("New task…", text: $name)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(.separator.opacity(0.6), lineWidth: 0.75)
                    )
                    .onSubmit {
                        submit()
                    }

                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        isExpanded.toggle()
                    }
                } label: {
                    Image(systemName: isExpanded ? "chevron.up" : "slider.horizontal.3")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(isExpanded ? selectedArea.color : .secondary)
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isExpanded ? selectedArea.color.opacity(0.14) : Color.primary.opacity(0.05))
                        )
                }
                .buttonStyle(.plain)
                .help(isExpanded ? "Collapse task options" : "Add description, due date, or recurrence")

                Button {
                    submit()
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(canCreate ? selectedArea.color : Color.secondary.opacity(0.35))
                        )
                }
                .buttonStyle(.plain)
                .disabled(!canCreate)
                .help("Add task")
            }

            // Compact secondary bar: Area selector + Schedule/Due summary pill
            HStack(spacing: 6) {
                CoordinatorAreaPicker(
                    coordinator: coordinator,
                    selectedAreaID: $selectedAreaID,
                    compact: true
                )

                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isRecurring ? "repeat" : "calendar")
                            .font(.caption2)
                        Text(isRecurring ? currentRecurrence.summaryText : shortDateLabel)
                            .font(.caption2.weight(.medium))
                            .lineLimit(1)
                        Text("· \(DurationFormatter.humanReadable(seconds: durationMinutes * 60))")
                            .font(.caption2)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(.quaternary.opacity(0.55))
                    )
                }
                .buttonStyle(.plain)
                .help("Configure duration, due date, or recurrence")

                Spacer(minLength: 0)
            }

            if isExpanded {
                expandedFields
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.45))
        .onAppear {
            dueDate = Calendar.current.startOfDay(for: viewedDay)
            selectedWeekdays = [Weekday.from(date: viewedDay)]
            if selectedAreaID == nil {
                selectedAreaID = coordinator.defaultArea.id
            }
        }
        .onChange(of: viewedDay) { _, newDay in
            if !hasCustomDueDate {
                dueDate = Calendar.current.startOfDay(for: newDay)
            }
        }
    }

    private var currentRecurrence: TaskRecurrence {
        TaskRecurrencePickerView.buildRecurrence(
            frequency: recurrenceFrequency,
            weekdays: selectedWeekdays,
            fallbackDay: viewedDay
        )
    }

    private var expandedFields: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Description (optional)", text: $details, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.caption)
                .lineLimit(2...4)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(.separator.opacity(0.55), lineWidth: 0.75)
                )

            TaskDurationStepperView(durationMinutes: $durationMinutes)

            HStack {
                Toggle("Recurring", isOn: $isRecurring)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .font(.caption)

                Spacer()

                if !isRecurring {
                    DatePicker(
                        "Due Date",
                        selection: Binding(
                            get: { dueDate },
                            set: {
                                dueDate = Calendar.current.startOfDay(for: $0)
                                hasCustomDueDate = true
                            }
                        ),
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .controlSize(.small)
                }
            }

            if isRecurring {
                TaskRecurrencePickerView(
                    frequency: $recurrenceFrequency,
                    selectedWeekdays: $selectedWeekdays,
                    accentColor: selectedArea.color
                )
            }
        }
        .padding(.top, 2)
    }

    private func submit() {
        guard canCreate else { return }
        let recurrence: TaskRecurrence? = isRecurring ? currentRecurrence : nil
        coordinator.taskStore.createTask(
            name: name,
            details: details,
            areaID: selectedArea.id,
            dueDate: isRecurring ? nil : dueDate,
            isRecurring: isRecurring,
            recurrence: recurrence,
            durationMinutes: durationMinutes
        )
        name = ""
        details = ""
        durationMinutes = TaskItemRecord.defaultDurationMinutes
        hasCustomDueDate = false
        dueDate = Calendar.current.startOfDay(for: viewedDay)
        if isExpanded {
            withAnimation(.easeInOut(duration: 0.16)) {
                isExpanded = false
            }
        }
    }
}
