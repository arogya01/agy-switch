import AppKit
import SwiftUI

private struct PendingSwitch: Identifiable {
    let provider: ProviderID
    let email: String
    var id: String { provider.rawValue + "/" + email }
}

struct MenuView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @State private var pendingSwitch: PendingSwitch?
    @State private var pendingRemove: PendingSwitch?

    private var theme: Theme { Theme(colorScheme) }

    var body: some View {
        Group {
            if store.complianceAcknowledged {
                mainContent
            } else {
                ComplianceGate()
            }
        }
        // The system window already draws the rounded chrome, and it does not shrink while open
        // and the content gets shorter, so the panel fills the window and the content sticks to the top.
        .frame(width: 360)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(theme.panel.ignoresSafeArea())
        .environment(\.theme, theme)
        .task {
            store.start()
            await store.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            guard !store.isBusy else { return }
            Task { await store.refresh() }
        }
    }

    private var mainContent: some View {
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                ForEach(store.providerIDs, id: \.self) { id in
                    ProviderSection(
                        id: id,
                        onSwitch: { requestSwitch(id, email: $0) },
                        onRemove: { pendingRemove = PendingSwitch(provider: id, email: $0) }
                    )
                }
            }
            .padding(Layout.panelInset)

            SettingsFooter()
        }
        .confirmationDialog(
            "Switch account?",
            isPresented: Binding(
                get: { pendingSwitch != nil },
                set: { if !$0 { pendingSwitch = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingSwitch
        ) { item in
            Button("Switch account", role: .destructive) {
                pendingSwitch = nil
                Task { await store.switchTo(item.provider, email: item.email) }
            }
            Button("Switch and don't ask again") {
                store.dontAskAgain = true
                pendingSwitch = nil
                Task { await store.switchTo(item.provider, email: item.email) }
            }
            Button("Cancel", role: .cancel) {
                pendingSwitch = nil
            }
        } message: { item in
            Text(store.descriptor(item.provider).confirmMessage)
        }
        .confirmationDialog(
            "Remove saved account?",
            isPresented: Binding(
                get: { pendingRemove != nil },
                set: { if !$0 { pendingRemove = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingRemove
        ) { item in
            Button("Remove", role: .destructive) {
                pendingRemove = nil
                Task { await store.remove(item.provider, email: item.email) }
            }
            Button("Cancel", role: .cancel) {
                pendingRemove = nil
            }
        } message: { item in
            Text(store.descriptor(item.provider).removeMessage(item.email))
        }
    }

    private func requestSwitch(_ id: ProviderID, email: String) {
        if store.dontAskAgain {
            Task { await store.switchTo(id, email: email) }
        } else {
            pendingSwitch = PendingSwitch(provider: id, email: email)
        }
    }
}
