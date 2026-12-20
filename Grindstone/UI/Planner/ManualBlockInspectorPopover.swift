import SwiftUI

/// Editable inspector popover for manual/unplanned time blocks on the Planner timeline.
/// Supports editing title, optional Area association (which drives the block's highlight color),
/// exact Start/End times with non-overlap validation, notes, and deleting.
struct ManualBlockInspectorPopover: View {
    let coordinator: AppCoordinator
    let block: ManualTimeBlockRecord
    let ownedTasks: [ManualBlockOwnedTask]
    let isNewlyCreated: Bool
    let dayStart: Date
    let dayEnd: Date
    let occupiedRanges: [TimeRange]
    let onSave: (_ title: String, _ areaID: UUID?, _ notes: String, _ startedAt: Date, _ endedAt: Date) -> Void
    let onUnlinkTask: (ManualBlockOwnedTask) -> Void
    let onDelete: () -> Void
    let onDismiss: () -> Void

    @FocusState private var isTitleFocused: Bool

    @State private var draftTitle: String = ""
    @State private var selectedAreaID: UUID?
    @State private var draftNotes: String = ""
    @State private var draftStart: Date = Date()
    @State private var draftEnd: Date = Date()
    @State private var hasLoaded = false

    private var selectedArea: AreaDescriptor? {
        guard let selectedAreaID else { return nil }
        return coordinator.areaDescriptor(byID: selectedAreaID)
    }

    private var accentColor: Color {
        selectedArea?.color ?? .accentColor
    }

    private var pickerMaxDate: Date {
        max(dayStart, dayEnd.addingTimeInterval(-60))
    }

    private var effectiveRange: (start: Date, end: Date) {
        TrackedSessionFormValidator.effectiveRange(
            draftStart: draftStart,
            draftEnd: draftEnd,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
    }

    private var rangeValidation: Result<TimeRange, EditedRangeValidationError> {
        let range = effectiveRange
        return PlannerCollisionResolver.validateEditedRange(
            start: range.start,
            end: range.end,
            occupied: occupiedRanges,
            dayStart: dayStart,
            dayEnd: dayEnd,
            minimumDuration: PlannerCollisionResolver.minimumBlockDuration
        )
    }

    private var validationErrorMessage: String? {
        if case .failure(let error) = rangeValidation {
            return error.message
        }
        return nil
    }

    private var canSave: Bool {
        if case .success = rangeValidation { return true }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Divider()
            formFields
            Divider()
            footerButtons
        }
        .padding(12)
        .frame(width: 305)
        .onAppear(perform: loadInitialValues)
    }

    private var header: some View {
        HStack(spacing: 8) {
            if let area = selectedArea {
                Circle()
                    .fill(area.color)
                    .frame(width: 9, height: 9)
            } else {
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.25, dash: [2.5, 2]))
                    .foregroundStyle(.secondary)
                    .frame(width: 9, height: 9)
            }

            Text(isNewlyCreated ? "New Block" : "Edit Block")
                .font(.headline)

            Spacer(minLength: 4)

            if case .success(let validRange) = rangeValidation {
                Text(DurationFormatter.humanReadable(seconds: Int(validRange.duration.rounded())))
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private var formFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Title")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                TextField("What are you working on?", text: $draftTitle)
                    .textFieldStyle(.roundedBorder)
                    .font(.subheadline)
                    .focused($isTitleFocused)
                    .onSubmit {
                        save()
                    }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Area")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                CoordinatorAreaPicker(
                    coordinator: coordinator,
                    selectedAreaID: $selectedAreaID,
                    allowNone: true
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Start")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        DatePicker(
                            "Start",
                            selection: $draftStart,
                            in: dayStart...pickerMaxDate,
                            displayedComponents: .hourAndMinute
                        )
                        .labelsHidden()
                        .datePickerStyle(.stepperField)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("End")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        DatePicker(
                            "End",
                            selection: $draftEnd,
                            in: dayStart...pickerMaxDate,
                            displayedComponents: .hourAndMinute
                        )
                        .labelsHidden()
                        .datePickerStyle(.stepperField)
                    }
                }

                if let errorMessage = validationErrorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Notes")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                TextEditor(text: $draftNotes)
                    .font(.callout)
                    .frame(height: 68)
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

            if !ownedTasks.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Tasks (\(ownedTasks.count))")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)

                    VStack(spacing: 4) {
                        ForEach(ownedTasks) { owned in
                            HStack(spacing: 6) {
                                Image(systemName: owned.isCompleted ? "checkmark.circle.fill" : "circle")
                                    .font(.caption)
                                    .foregroundStyle(owned.areaColorRGBA.color)

                                Text(owned.name)
                                    .font(.caption)
                                    .foregroundStyle(owned.isCompleted ? .secondary : .primary)
                                    .strikethrough(owned.isCompleted)
                                    .lineLimit(1)
                                    .truncationMode(.tail)

                                Spacer(minLength: 4)

                                Text(owned.isCompleted ? "Done" : "Open")
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(.secondary)

                                Button {
                                    onUnlinkTask(owned)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                                .buttonStyle(.plain)
                                .help(owned.isCompleted ? "Detach from block (stays completed)" : "Unlink from block")
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(.quaternary.opacity(0.45))
                            )
                        }
                    }
                }
            }
        }
    }

    private var footerButtons: some View {
        HStack {
            Button(role: .destructive) {
                onDismiss()
                onDelete()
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
            .tint(accentColor)
            .controlSize(.small)
            .disabled(!canSave)
        }
    }

    private func loadInitialValues() {
        guard !hasLoaded else { return }
        hasLoaded = true
        draftTitle = (isNewlyCreated && block.title == "Untitled") ? "" : block.title
        selectedAreaID = block.areaID
        draftNotes = block.notes
        draftStart = block.startedAt
        draftEnd = block.endedAt
        DispatchQueue.main.async {
            isTitleFocused = true
        }
    }

    private func save() {
        guard case .success(let validRange) = rangeValidation else { return }
        onSave(draftTitle, selectedAreaID, draftNotes, validRange.start, validRange.end)
        onDismiss()
    }
}
