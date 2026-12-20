import SwiftUI

/// Dedicated secondary window for creating or editing an Activity's name and Area assignment.
/// Activity highlight color is inherited dynamically from the assigned Area.
struct ActivityEditorWindowView: View {
    let coordinator: AppCoordinator
    let request: ActivityEditorRequest

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isTitleFocused: Bool

    @State private var name: String = ""
    @State private var selectedAreaID: UUID?
    @State private var hasLoaded = false

    private var isEditing: Bool {
        if case .edit = request { return true }
        return false
    }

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
        VStack(alignment: .leading, spacing: 16) {
            EditableColorTitleHeader(
                color: selectedArea.color,
                placeholder: isEditing ? "Activity Name" : "New Activity",
                accessibilityLabel: "Activity Name",
                text: $name,
                isFocused: $isTitleFocused
            )

            VStack(alignment: .leading, spacing: 10) {
                Text("Area")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)

                CoordinatorAreaPicker(
                    coordinator: coordinator,
                    selectedAreaID: $selectedAreaID
                )

                Text("This activity inherits its highlight color from the selected area.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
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

                Button(isEditing ? "Save" : "Create") {
                    save()
                }
                .buttonStyle(.borderedProminent)
                .tint(selectedArea.color)
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
        }
        .padding(18)
        .frame(minWidth: 330, idealWidth: 360, minHeight: 195, idealHeight: 205)
        .navigationTitle(isEditing ? "Edit Activity" : "New Activity")
        .onAppear(perform: loadInitialValues)
    }

    private func loadInitialValues() {
        guard !hasLoaded else { return }
        hasLoaded = true
        switch request {
        case .create:
            selectedAreaID = coordinator.defaultArea.id
        case .edit(let id):
            if let existing = coordinator.activityDescriptor(byID: id) {
                name = existing.name
                selectedAreaID = existing.areaID
            } else {
                selectedAreaID = coordinator.defaultArea.id
            }
        }
        isTitleFocused = true
    }

    private func save() {
        guard canSave else { return }
        switch request {
        case .create:
            coordinator.createActivity(name: name, areaID: selectedArea.id)
        case .edit(let id):
            coordinator.updateActivity(id: id, name: name, areaID: selectedArea.id)
        }
        dismiss()
    }
}
