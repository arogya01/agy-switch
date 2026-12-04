import AppKit
import SwiftUI

struct ComplianceGate: View {
    @Environment(AppStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Circle()
                    .fill(theme.hover)
                    .frame(width: 36, height: 36)
                    .overlay(
                        Image(systemName: "exclamationmark.shield")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(theme.muted)
                    )
                    .accessibilityHidden(true)

                Text("Before you start")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.text)
            }

            VStack(alignment: .leading, spacing: 10) {
                row(icon: "person.2", text: "Only for Antigravity (Google) and ChatGPT accounts you personally own")
                row(icon: "hand.tap", text: "Switching is always manual. Nothing switches automatically.")
                row(
                    icon: "lock.shield",
                    text: "The app never contacts Google or OpenAI and never sends your tokens anywhere. A small residual risk remains; signing out and back in inside the app is the zero-risk option."
                )
            }

            Button {
                store.acknowledgeCompliance()
            } label: {
                Text("I understand")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(theme.text)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .background(RoundedRectangle(cornerRadius: 6).fill(theme.hover))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(theme.line, lineWidth: 1))
                    .contentShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)

            QuietButton(title: "Quit") {
                NSApplication.shared.terminate(nil)
            }
        }
        .padding(16)
    }

    private func row(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundStyle(theme.muted)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
