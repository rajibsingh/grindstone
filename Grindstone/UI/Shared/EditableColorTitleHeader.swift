import SwiftUI

/// Shared inline-editable title header with color indicator dot and animated focus underline,
/// reused by both `AreaEditorWindowView` and `ActivityEditorWindowView`.
struct EditableColorTitleHeader: View {
    let color: Color
    let placeholder: String
    let accessibilityLabel: String
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(color)
                .frame(width: 14, height: 14)

            VStack(alignment: .leading, spacing: 4) {
                TextField(
                    placeholder,
                    text: $text,
                    prompt: Text(placeholder)
                )
                .textFieldStyle(.plain)
                .font(.title2.weight(.semibold))
                .focused(isFocused)
                .accessibilityLabel(accessibilityLabel)

                Rectangle()
                    .fill(isFocused.wrappedValue ? color : Color.secondary.opacity(0.3))
                    .frame(height: isFocused.wrappedValue ? 1.5 : 1)
                    .animation(.easeInOut(duration: 0.15), value: isFocused.wrappedValue)
            }
        }
    }
}
