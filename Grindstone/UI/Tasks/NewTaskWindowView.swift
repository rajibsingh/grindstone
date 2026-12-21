import SwiftUI

/// Floating popup window presented on top of the main window for creating a new Task (`⌘N` or Tasks `+` icon).
struct NewTaskWindowView: View {
    let coordinator: AppCoordinator

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isTitleFocused: Bool

    @State private var name: String = ""
    @State private var details: String = ""
    @State private var selectedAreaID: UUID?
    @State private var dueDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var isRecurring: Bool = false
    @State private var recurrenceFrequency: TaskRecurrencePickerView.RecurrenceFrequency = .daily
    @State private var selectedWeekdays: Set<Weekday> = [Weekday.from(date: Date())]
    @State private var durationMinutes: Int = TaskItemRecord.defaultDurationMinutes

    private var selectedArea: AreaDescriptor {
        if let selectedAreaID, let area = coordinator.areaDescriptor(byID: selectedAreaID) {
            return area
        }
        return coordinator.defaultArea
    }

    private var canCreate: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            EditableColorTitleHeader(
                color: selectedArea.color,
                placeholder: "New Task",
                accessibilityLabel: "Task Name",
                text: $name,
                isFocused: $isTitleFocused
            )

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Description")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)

                    TextEditor(text: $details)
                        .font(.callout)
                        .frame(height: 64)
                        .padding(4)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color(nsColor: .textBackgroundColor))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(.separator, lineWidth: 0.75)
                        )
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Area")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)

                    CoordinatorAreaPicker(
                        coordinator: coordinator,
                        selectedAreaID: $selectedAreaID
                    )
                }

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
                            selection: $dueDate,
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
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.quaternary.opacity(0.45))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(.separator.opacity(0.45), lineWidth: 0.75)
            )

            Spacer(minLength: 0)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Create Task") {
                    submit()
                }
                .buttonStyle(.borderedProminent)
                .tint(selectedArea.color)
                .keyboardShortcut(.defaultAction)
                .disabled(!canCreate)
            }
        }
        .padding(18)
        .frame(minWidth: 350, idealWidth: 375, minHeight: isRecurring ? 375 : 325, idealHeight: isRecurring ? 390 : 340)
        .navigationTitle("New Task")
        .onAppear(perform: resetForm)
    }

    private func resetForm() {
        let viewedDay = Calendar.current.startOfDay(for: coordinator.plannerDisplayedDay)
        name = ""
        details = ""
        selectedAreaID = coordinator.defaultArea.id
        dueDate = viewedDay
        isRecurring = false
        recurrenceFrequency = .daily
        selectedWeekdays = [Weekday.from(date: viewedDay)]
        durationMinutes = TaskItemRecord.defaultDurationMinutes
        DispatchQueue.main.async {
            isTitleFocused = true
        }
    }

    private func submit() {
        guard canCreate else { return }
        let recurrence: TaskRecurrence? = isRecurring
            ? TaskRecurrencePickerView.buildRecurrence(
                frequency: recurrenceFrequency,
                weekdays: selectedWeekdays,
                fallbackDay: coordinator.plannerDisplayedDay
            )
            : nil

        coordinator.taskStore.createTask(
            name: name,
            details: details,
            areaID: selectedArea.id,
            dueDate: isRecurring ? nil : dueDate,
            isRecurring: isRecurring,
            recurrence: recurrence,
            durationMinutes: durationMinutes
        )
        dismiss()
    }
}
