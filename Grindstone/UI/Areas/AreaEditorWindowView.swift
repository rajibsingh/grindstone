import SwiftUI

/// Dedicated secondary window for creating or editing an Area's name and highlight color.
struct AreaEditorWindowView: View {
    let coordinator: AppCoordinator
    let request: AreaEditorRequest

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isTitleFocused: Bool

    @State private var name: String = ""
    @State private var selectedColorRGBA: RGBAColor = .defaultFocusBlue
    @State private var isDefaultArea: Bool = false
    @State private var hasLoaded = false

    private var isEditing: Bool {
        if case .edit = request { return true }
        return false
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            EditableColorTitleHeader(
                color: selectedColorRGBA.color,
                placeholder: isEditing ? "Area Name" : "New Area",
                accessibilityLabel: "Area Name",
                text: $name,
                isFocused: $isTitleFocused
            )

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Area Highlight Color")
                        .font(.body)
                    Spacer()
                    ColorPicker(
                        "",
                        selection: Binding(
                            get: { selectedColorRGBA.color },
                            set: { selectedColorRGBA = RGBAColor(color: $0) }
                        ),
                        supportsOpacity: false
                    )
                    .labelsHidden()
                }

                HStack(spacing: 8) {
                    ForEach(RGBAColor.activityPalette, id: \.self) { swatch in
                        Button {
                            selectedColorRGBA = swatch
                        } label: {
                            Circle()
                                .fill(swatch.color)
                                .frame(width: 22, height: 22)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.primary, lineWidth: swatch == selectedColorRGBA ? 2 : 0)
                                        .padding(-2)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text("Shared across all activities and tasks in this area. Gray and amber tones are reserved for paused intervals.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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

            if isDefaultArea {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text("Default fallback area — can be renamed or recolored, but cannot be deleted.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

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
                .tint(selectedColorRGBA.color)
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
        }
        .padding(18)
        .frame(minWidth: 340, idealWidth: 360, minHeight: isDefaultArea ? 255 : 235, idealHeight: isDefaultArea ? 265 : 245)
        .navigationTitle(isEditing ? "Edit Area" : "New Area")
        .onAppear(perform: loadInitialValues)
    }

    private func loadInitialValues() {
        guard !hasLoaded else { return }
        hasLoaded = true
        switch request {
        case .create:
            selectedColorRGBA = coordinator.nextDefaultAreaColor()
            isDefaultArea = false
        case .edit(let id):
            if let existing = coordinator.areaDescriptor(byID: id) {
                name = existing.name
                selectedColorRGBA = existing.colorRGBA
                isDefaultArea = existing.isDefault
            }
        }
        isTitleFocused = true
    }

    private func save() {
        guard canSave else { return }
        switch request {
        case .create:
            coordinator.createArea(name: name, colorRGBA: selectedColorRGBA)
        case .edit(let id):
            coordinator.updateArea(id: id, name: name, colorRGBA: selectedColorRGBA)
        }
        dismiss()
    }
}
