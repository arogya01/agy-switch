import SwiftUI

struct QuietButton: View {
    static let textInset: CGFloat = 4

    let title: String
    var isEnabled = true
    let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(hovering && isEnabled ? theme.text : theme.muted)
                .padding(.horizontal, QuietButton.textInset)
                .frame(minHeight: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .onHover { hovering = $0 }
    }
}

struct PillButton: View {
    let title: String
    var isEnabled = true
    var isProminent = false
    let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(hovering || isProminent ? theme.text : theme.muted)
                .padding(.horizontal, 8)
                .frame(minHeight: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(hovering || isProminent ? theme.controlFill : Color.clear)
                )
                .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .onHover { hovering = $0 }
    }
}

struct Avatar: View {
    let email: String
    var size: CGFloat = 22

    @Environment(\.theme) private var theme

    var body: some View {
        let pair = theme.avatar(for: email)
        Circle()
            .fill(pair.background)
            .overlay(
                Text(Theme.initial(for: email))
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(pair.letter)
            )
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
