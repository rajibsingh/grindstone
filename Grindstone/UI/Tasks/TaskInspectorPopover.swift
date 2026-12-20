import SwiftUI

/// Editable popover for an active task (name, description, Area, due date or recurrence schedule, delete).
struct TaskEditPopover: View {
    let coordinator: AppCoordinator
    let resolvedTask: ResolvedActiveTask
    let onDismiss: () -> Void

    @State private var name: String = ""
    @State private var details: String = ""
    @State private var selectedAreaID: UUID?
    @State private var dueDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var isRecurring: Bool = false
    @State private var recurrenceFrequency: TaskRecurrencePickerView.RecurrenceFrequency = .daily
    @State private var selectedWeekdays: Set<Weekday> = [Weekday.from(date: Date())]
    @State private var durationMinutes: Int = TaskItemRecord.defaultDurationMinutes
    @State private var hasLoaded = false
    @State private var showDeleteConfirmation = false

    private var selectedArea: AreaDescriptor {
        if let selectedAreaID, let area = coordinator.areaDescriptor(byID: selectedAreaID) {
            return area
        }
        return coordinator.defaultArea
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(selectedArea.color)
                    .frame(width: 9, height: 9)
                Text("Edit Task")
                    .font(.headline)
                Spacer()
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Name")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextField("Task Name", text: $name)
                        .textFieldStyle(.roundedBorder)
                        .font(.subheadline)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Description")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextEditor(text: $details)
                        .font(.caption)
                        .frame(height: 54)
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

                VStack(alignment: .leading, spacing: 3) {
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
                    Text("Recurrence changes apply from today forward; past completed records stay intact.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider()

            HStack {
                Button(role: .destructive) {
                    showDeleteConfirmation = true
                } label: {
                    Label("Delete", systemImage: "trash")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.red)

                Spacer()

                Button("Cancel") {
                    onDismiss()
                }
                .controlSize(.small)

                Button("Save") {
                    save()
                }
                .buttonStyle(.borderedProminent)
                .tint(selectedArea.color)
                .controlSize(.small)
                .disabled(!canSave)
            }
        }
        .padding(12)
        .frame(width: 295)
        .onAppear(perform: loadInitialValues)
        .alert("Delete Task?", isPresented: $showDeleteConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                coordinator.taskStore.deleteTask(id: resolvedTask.task.id)
                onDismiss()
            }
        } message: {
            Text(
                resolvedTask.task.isRecurring
                    ? "Stop \"\(resolvedTask.task.name)\" from today forward? Past completed records will be preserved."
                    : "Delete \"\(resolvedTask.task.name)\"? This cannot be undone."
            )
        }
    }

    private func loadInitialValues() {
        guard !hasLoaded else { return }
        hasLoaded = true
        let task = resolvedTask.task
        name = task.name
        details = task.details
        selectedAreaID = resolvedTask.area.id
        dueDate = Calendar.current.startOfDay(for: task.dueDate ?? resolvedTask.scheduledDate)
        isRecurring = task.isRecurring
        durationMinutes = task.durationMinutes

        switch task.recurrence {
        case .weekly(let weekdays):
            recurrenceFrequency = .weekly
            selectedWeekdays = weekdays.isEmpty ? [Weekday.from(date: Date())] : weekdays
        case .daily, .none:
            recurrenceFrequency = .daily
            selectedWeekdays = [Weekday.from(date: Date())]
        }
    }

    private func save() {
        guard canSave else { return }
        let recurrence: TaskRecurrence? = isRecurring
            ? TaskRecurrencePickerView.buildRecurrence(
                frequency: recurrenceFrequency,
                weekdays: selectedWeekdays
            )
            : nil

        coordinator.taskStore.updateTask(
            id: resolvedTask.task.id,
            name: name,
            details: details,
            areaID: selectedArea.id,
            dueDate: isRecurring ? nil : dueDate,
            isRecurring: isRecurring,
            recurrence: recurrence,
            durationMinutes: durationMinutes
        )
        onDismiss()
    }
}

/// Popover for inspecting a completed task and editing its completion date (to any earlier date <= today)
/// or marking it incomplete to move it back to the active list.
struct CompletedTaskInspectorPopover: View {
    let coordinator: AppCoordinator
    let item: ResolvedCompletedTask
    let onDismiss: () -> Void

    @State private var completedDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var hasLoaded = false

    private var todayEnd: Date {
        Calendar.current.startOfDay(for: Date())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(item.areaColorRGBA.color)
                    .frame(width: 9, height: 9)
                Text(item.completion.taskNameSnapshot)
                    .font(.headline)
                    .lineLimit(2)
                Spacer()
            }

            HStack(spacing: 6) {
                Text(item.areaName)
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(item.areaColorRGBA.color.opacity(0.14)))
                    .foregroundStyle(item.areaColorRGBA.color)

                if item.completion.wasRecurring {
                    Label("Recurring", systemImage: "repeat")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if !item.completion.detailsSnapshot.isEmpty {
                Text(item.completion.detailsSnapshot)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text("Completion Date")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                DatePicker(
                    "Completion Date",
                    selection: $completedDate,
                    in: ...todayEnd,
                    displayedComponents: .date
                )
                .labelsHidden()
                .datePickerStyle(.compact)
                .controlSize(.small)

                Text("You can backdate completion to an earlier day; it will move to that day's completed list.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            HStack {
                Button {
                    coordinator.taskStore.uncompleteTask(completionID: item.completion.id)
                    onDismiss()
                } label: {
                    Label("Mark Incomplete", systemImage: "arrow.uturn.backward")
                        .font(.caption)
                }
                .buttonStyle(.borderless)

                Spacer()

                Button("Cancel") {
                    onDismiss()
                }
                .controlSize(.small)

                Button("Save") {
                    coordinator.taskStore.updateCompletionDate(
                        completionID: item.completion.id,
                        newDate: completedDate
                    )
                    onDismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(item.areaColorRGBA.color)
                .controlSize(.small)
            }
        }
        .padding(12)
        .frame(width: 280)
        .onAppear {
            guard !hasLoaded else { return }
            hasLoaded = true
            completedDate = Calendar.current.startOfDay(for: item.completion.completedDate)
        }
    }
}
