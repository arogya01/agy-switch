import SwiftUI

struct AddAccountPanel: View {
    let state: AddAccountState
    let descriptor: ProviderDescriptor
    let accent: ProviderAccent
    @Binding var label: String
    let onSave: (String) -> Void
    let onCancel: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch state {
            case .idle:
                EmptyView()
            case .preparing:
                progressLine("Preparing \(descriptor.shortName)…")
            case .watching:
                watching
            case .detected(let email):
                detected(email)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, Layout.rowInset)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var watching: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(descriptor.addInstructions.enumerated()), id: \.offset) { index, text in
                HStack(alignment: .top, spacing: Layout.columnGap) {
                    Text("\(index + 1)")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(theme.muted)
                        .frame(width: 16, height: 16)
                        .background(Circle().fill(theme.hover))
                        .frame(width: Layout.leadColumn)
                    Text(text)
                        .font(.system(size: 12))
                        .foregroundStyle(theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 8) {
                progressLine("Watching for a new sign-in…")
                Spacer(minLength: 4)
                QuietButton(title: "Cancel", action: onCancel)
            }
        }
    }

    private func detected(_ email: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: Layout.columnGap) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(accent.accent)
                    .frame(width: Layout.leadColumn)
                    .accessibilityHidden(true)
                Text("New account detected")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.text)
            }
            Text(email)
                .font(.system(size: 11))
                .foregroundStyle(theme.muted)
                .lineLimit(1)
                .truncationMode(.middle)

            TextField("Label (optional)", text: $label)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(theme.text)
                .padding(.horizontal, 8)
                .frame(height: 28)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(theme.line, lineWidth: 1))

            HStack(spacing: 8) {
                PillButton(title: "Save account", isProminent: true) {
                    onSave(label)
                }
                QuietButton(title: "Cancel", action: onCancel)
                Spacer(minLength: 0)
            }
        }
    }

    private func progressLine(_ text: String) -> some View {
        HStack(spacing: Layout.columnGap) {
            ProgressView()
                .controlSize(.small)
                .frame(width: Layout.leadColumn)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(theme.muted)
        }
    }
}
