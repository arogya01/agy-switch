import SwiftUI

struct ProviderSection: View {
    let id: ProviderID
    let onSwitch: (String) -> Void
    let onRemove: (String) -> Void

    @Environment(AppStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var addLabel = ""
    @State private var hoveringHeader = false

    private var descriptor: ProviderDescriptor { store.descriptor(id) }
    private var state: ProviderState { store.state(id) }
    private var accent: ProviderAccent { theme.accent(descriptor.accent) }
    private var isOpen: Bool { store.isOpen(id) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if isOpen {
                content
                    .transition(.opacity)
            }
        }
    }

    private var header: some View {
        Button {
            store.setOpen(!isOpen, for: id)
        } label: {
            HStack(spacing: Layout.columnGap) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(theme.faint)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .frame(width: Layout.indent - Layout.columnGap)
                    .accessibilityHidden(true)

                RoundedRectangle(cornerRadius: 6)
                    .fill(accent.tint)
                    .frame(width: Layout.leadColumn, height: Layout.leadColumn)
                    .overlay(
                        Image(systemName: descriptor.glyph)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(accent.accent)
                    )
                    .accessibilityHidden(true)

                Text(descriptor.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.text)

                Text(state.live?.email ?? "Not signed in")
                    .font(.system(size: 12))
                    .foregroundStyle(state.live == nil ? theme.faint : theme.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Circle()
                    .fill(state.live == nil ? theme.line : accent.accent)
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Layout.rowInset)
            .frame(height: 40)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(hoveringHeader ? theme.hover : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hoveringHeader = $0 }
        .accessibilityLabel(descriptor.name)
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
        .accessibilityHint("Shows or hides \(descriptor.name) accounts")
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 2) {
            if state.profiles.isEmpty {
                Text(descriptor.signedOutHint)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.faint)
                    .padding(.horizontal, Layout.rowInset)
                    .padding(.vertical, 6)
            }

            ForEach(state.profiles) { profile in
                AccountRow(
                    profile: profile,
                    accent: accent,
                    busy: store.isBusy,
                    onSwitch: { onSwitch(profile.email) },
                    onSave: { Task { await store.saveCurrent(id) } },
                    onRemove: { onRemove(profile.email) }
                )
                .transition(.opacity)
            }

            if store.phase.provider == id {
                SwitchProgress(
                    phase: store.phase,
                    descriptor: descriptor,
                    accent: accent,
                    onDismiss: { store.dismissResult() }
                )
            }

            if state.addState != .idle {
                AddAccountPanel(
                    state: state.addState,
                    descriptor: descriptor,
                    accent: accent,
                    label: $addLabel,
                    onSave: { label in
                        addLabel = ""
                        Task { await store.savePendingAdd(id, label: label) }
                    },
                    onCancel: {
                        addLabel = ""
                        store.cancelAddAccount(id)
                    }
                )
            }

            if let warning = state.rateWarning {
                note(warning, color: theme.danger)
            }
            if let notice = state.notice {
                note(notice, color: theme.muted)
            }

            actions
                .padding(.top, 2)
        }
        .padding(.leading, Layout.indent)
        .padding(.bottom, 12)
    }

    private func note(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Layout.rowInset)
            .padding(.vertical, 4)
    }

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                addButton
                openButtons
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 0) {
                addButton
                HStack(spacing: 8) { openButtons }
            }
        }
        .padding(.leading, Layout.rowInset - QuietButton.textInset)
    }

    private var addButton: some View {
        QuietButton(
            title: "+ Add account",
            isEnabled: !store.isBusy && state.addState == .idle
        ) {
            Task { await store.beginAddAccount(id) }
        }
    }

    @ViewBuilder
    private var openButtons: some View {
        ForEach(descriptor.openActions) { action in
            QuietButton(title: action.shortTitle + " ↗") {
                store.openApp(id, action: action)
            }
            .accessibilityLabel(action.title)
            .help(action.title)
        }
    }
}
