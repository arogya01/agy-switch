import SwiftUI

struct QuietButton: View {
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
                .padding(.horizontal, 4)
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
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(theme.text)
                .padding(.horizontal, 10)
                .frame(minHeight: 28)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(hovering || isProminent ? theme.hover : Color.clear)
                )
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(theme.line, lineWidth: 1))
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
