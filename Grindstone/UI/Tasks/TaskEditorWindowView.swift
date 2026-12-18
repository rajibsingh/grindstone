import SwiftUI

struct TaskEditorWindowView: View {
    let coordinator: AppCoordinator
    let request: TaskEditorRequest

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isTitleFocused: Bool

    @State private var name: String = ""
    @State private var selectedColorRGBA: RGBAColor = .defaultFocusBlue
    @State private var hasLoaded = false

    private var isEditing: Bool {
        if case .edit = request { return true }
        return false
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            editableTitleHeader

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Task Color")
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
                    ForEach(RGBAColor.taskPalette, id: \.self) { swatch in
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

                Text("Gray and amber tones are reserved for paused intervals.")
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
                .tint(selectedColorRGBA.color)
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
        }
        .padding(18)
        .frame(minWidth: 330, idealWidth: 360, minHeight: 220, idealHeight: 235)
        .navigationTitle(isEditing ? "Edit Task" : "New Task")
        .onAppear(perform: loadInitialValues)
    }

    private var editableTitleHeader: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(selectedColorRGBA.color)
                .frame(width: 14, height: 14)

            VStack(alignment: .leading, spacing: 4) {
                TextField(
                    isEditing ? "Task Name" : "New Task",
                    text: $name,
                    prompt: Text(isEditing ? "Task Name" : "New Task")
                )
                .textFieldStyle(.plain)
                .font(.title2.weight(.semibold))
                .focused($isTitleFocused)
                .accessibilityLabel("Task Name")

                Rectangle()
                    .fill(isTitleFocused ? selectedColorRGBA.color : Color.secondary.opacity(0.3))
                    .frame(height: isTitleFocused ? 1.5 : 1)
                    .animation(.easeInOut(duration: 0.15), value: isTitleFocused)
            }
        }
    }

    private func loadInitialValues() {
        guard !hasLoaded else { return }
        hasLoaded = true
        switch request {
        case .create:
            selectedColorRGBA = coordinator.nextDefaultTaskColor()
        case .edit(let id):
            if let existing = coordinator.taskDescriptor(byID: id) {
                name = existing.name
                selectedColorRGBA = existing.colorRGBA
            }
        }
        isTitleFocused = true
    }

    private func save() {
        guard canSave else { return }
        switch request {
        case .create:
            coordinator.createTask(name: name, colorRGBA: selectedColorRGBA)
        case .edit(let id):
            coordinator.updateTask(id: id, name: name, colorRGBA: selectedColorRGBA)
        }
        dismiss()
    }
}
