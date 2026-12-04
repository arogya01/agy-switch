import AppKit
import SwiftUI

struct SettingsFooter: View {
    @Environment(AppStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var settingsOpen = false

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    private var summary: String {
        let providers = store.providerIDs.count
        let accounts = store.totalAccounts
        return "\(providers) provider\(providers == 1 ? "" : "s") · \(accounts) account\(accounts == 1 ? "" : "s")"
    }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(theme.line)
                .frame(height: 1)

            if settingsOpen {
                settings
            }

            HStack(spacing: 8) {
                footerButton("Settings", isActive: settingsOpen) {
                    settingsOpen.toggle()
                }
                .accessibilityValue(settingsOpen ? "Expanded" : "Collapsed")

                Spacer(minLength: 0)

                Text(summary)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(theme.faint)

                Spacer(minLength: 0)

                footerButton("Quit", isActive: false) {
                    NSApplication.shared.terminate(nil)
                }
                .keyboardShortcut("q")
            }
            .padding(.horizontal, Layout.panelInset + Layout.rowInset - QuietButton.textInset)
            .frame(height: 36)
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(
                get: { store.launchAtLoginEnabled },
                set: { store.setLaunchAtLogin($0) }
            )) {
                Text("Launch at login")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.text)
            }

            Toggle(isOn: Binding(
                get: { !store.dontAskAgain },
                set: { store.dontAskAgain = !$0 }
            )) {
                Text("Confirm before switching")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.text)
            }

            if let notice = store.settingsNotice {
                Text(notice)
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("AGY Switch \(version)")
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(theme.faint)
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
        .padding(.horizontal, Layout.panelInset + Layout.rowInset)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func footerButton(_ title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(isActive ? theme.text : theme.muted)
                .padding(.horizontal, QuietButton.textInset)
                .frame(minHeight: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
