import AppKit
import SwiftUI

struct MenuView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pendingEmail: String?
    @State private var pendingRemove: String?
    @State private var showSwitchDialog = false
    @State private var addLabel = ""

    var body: some View {
        Group {
            if store.complianceAcknowledged {
                mainContent
            } else {
                complianceContent
            }
        }
        .padding(16)
        .frame(width: 360)
        .task {
            store.start()
            await store.refresh()
        }
        .confirmationDialog(
            "Switch account?",
            isPresented: $showSwitchDialog,
            titleVisibility: .visible
        ) {
            Button("Switch account", role: .destructive) {
                performPendingSwitch()
            }
            Button("Switch and don't ask again") {
                store.dontAskAgain = true
                performPendingSwitch()
            }
            Button("Cancel", role: .cancel) {
                pendingEmail = nil
            }
        } message: {
            Text("This interrupts running agents in Hub, IDE, and agy. Antigravity restarts on the new account.")
        }
    }

    private var mainContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            liveCard

            if statusCardVisible {
                statusCard
                    .transition(.opacity)
            }

            accountsSection
            actionsSection
            settingsSection
            footer
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: statusCardVisible)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: store.statusText)
        .confirmationDialog(
            "Remove saved account?",
            isPresented: Binding(
                get: { pendingRemove != nil },
                set: { if !$0 { pendingRemove = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingRemove
        ) { email in
            Button("Remove", role: .destructive) {
                pendingRemove = nil
                Task { await store.remove(email: email) }
            }
            Button("Cancel", role: .cancel) {
                pendingRemove = nil
            }
        } message: { email in
            Text("The saved copy of \(email) is deleted. Your current Antigravity sign-in is not affected.")
        }
    }

    // MARK: - Live account

    private var liveCard: some View {
        HStack(spacing: 10) {
            if let email = store.liveProfile?.email {
                Avatar(email: email, size: 36)

                VStack(alignment: .leading, spacing: 2) {
                    Text(email)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(email)

                    HStack(spacing: 5) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 7, height: 7)
                        Text("Active now")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }

                    if let expiry = store.liveProfile?.expiry {
                        Text(expiryDescription(expiry))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            } else {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 20))
                    .foregroundStyle(.secondary)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.primary.opacity(0.04)))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Not signed in")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Open Antigravity to sign in")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            Button {
                Task { await store.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(store.isBusy)
            .accessibilityLabel("Refresh accounts")
            .help("Refresh accounts")
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    // MARK: - Status

    private var statusCardVisible: Bool {
        store.isBusy || store.phase.isTerminal || store.notice != nil
    }

    @ViewBuilder
    private var statusCard: some View {
        if store.isBusy {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(store.statusText)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                }

                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { index in
                        Circle()
                            .fill(index <= stepIndex ? Color.accentColor : Color.primary.opacity(0.15))
                            .frame(width: 6, height: 6)
                    }
                }
                .animation(
                    reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 1),
                    value: stepIndex
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step \(stepIndex + 1) of 5")
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
        } else if case .succeeded = store.phase {
            terminalCard(icon: "checkmark.circle.fill", tint: .green)
        } else if case .failed = store.phase {
            terminalCard(icon: "exclamationmark.triangle.fill", tint: .red)
        } else if store.notice != nil {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(store.statusText)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
        }
    }

    private func terminalCard(icon: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            Text(store.statusText)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
    }

    private var stepIndex: Int {
        switch store.phase {
        case .savingOutgoing: 0
        case .installing: 1
        case .stoppingBackends: 2
        case .awaitingRestart: 3
        case .verifying: 4
        default: -1
        }
    }

    // MARK: - Accounts

    private var accountsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Accounts")

            if store.profiles.isEmpty {
                emptyAccounts
            } else {
                VStack(spacing: 8) {
                    ForEach(store.profiles) { profile in
                        AccountRow(
                            profile: profile,
                            busy: store.isBusy,
                            onSwitch: { requestSwitch(profile) },
                            onRemove: { pendingRemove = profile.email }
                        )
                    }
                }
            }

            if store.addState != .idle {
                addAccountCard
            }
        }
    }

    private var emptyAccounts: some View {
        VStack(spacing: 8) {
            Image(systemName: "person.crop.circle.badge.plus")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Text("No saved accounts")
                .font(.callout.weight(.semibold))

            Text("Save the account you're signed in with, then add more by signing in again inside Antigravity.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if store.addState == .idle && store.liveProfile != nil {
                emptySaveButton
                    .buttonStyle(.borderedProminent)
            } else {
                emptySaveButton
                    .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var emptySaveButton: some View {
        Button("Save current account") {
            Task { await store.saveCurrent() }
        }
        .controlSize(.small)
        .disabled(store.isBusy || store.liveProfile == nil)
    }

    @ViewBuilder
    private var addAccountCard: some View {
        switch store.addState {
        case .idle:
            EmptyView()

        case .watching:
            VStack(alignment: .leading, spacing: 8) {
                StepRow(number: 1, text: "Open Antigravity")
                StepRow(number: 2, text: "Sign out, then sign in with the new account")
                StepRow(number: 3, text: "Return here")

                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Watching for a new sign-in…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Button("Cancel") { store.cancelAddAccount() }
                        .controlSize(.small)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))

        case .detected(let email):
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.green)
                    Text("New account detected")
                        .font(.system(size: 12, weight: .semibold))
                }

                Text(email)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(email)

                TextField("Label (optional)", text: $addLabel)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)

                HStack(spacing: 8) {
                    Button("Save account") {
                        let label = addLabel
                        addLabel = ""
                        Task { await store.savePendingAdd(label: label) }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                    Button("Cancel") {
                        addLabel = ""
                        store.cancelAddAccount()
                    }
                    .controlSize(.small)

                    Spacer(minLength: 0)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
        }
    }

    // MARK: - Actions

    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Actions")

            ActionRow(
                icon: "person.badge.plus",
                title: "Add account",
                isEnabled: !store.isBusy && store.addState == .idle
            ) {
                store.beginAddAccount()
            }

            ActionRow(
                icon: "square.and.arrow.down",
                title: "Save current account",
                isEnabled: !store.isBusy && store.liveProfile != nil
            ) {
                Task { await store.saveCurrent() }
            }

            ActionRow(
                icon: "square.grid.2x2",
                title: "Open Antigravity",
                showsChevron: true
            ) {
                store.openAntigravity()
            }

            ActionRow(
                icon: "chevron.left.forwardslash.chevron.right",
                title: "Open Antigravity IDE",
                showsChevron: true
            ) {
                store.openAntigravityIDE()
            }
        }
    }

    // MARK: - Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Settings")

            settingToggle(
                icon: "power",
                title: "Launch at login",
                caption: "Start AGY Switch when you log in",
                isOn: Binding(
                    get: { store.launchAtLoginEnabled },
                    set: { store.setLaunchAtLogin($0) }
                )
            )

            settingToggle(
                icon: "hand.raised",
                title: "Confirm before switching",
                caption: "Ask before interrupting running agents",
                isOn: Binding(
                    get: { !store.dontAskAgain },
                    set: { store.dontAskAgain = !$0 }
                )
            )
        }
    }

    private func settingToggle(icon: String, title: String, caption: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 8) {
                IconChip(systemName: icon)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.callout)
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
            }
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "power")
                        .font(.system(size: 11, weight: .medium))
                    Text("Quit")
                        .font(.caption)
                }
            }
            .buttonStyle(.link)
            .keyboardShortcut("q")

            Spacer(minLength: 8)

            Text("AGY Switch 1.0")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    // MARK: - Compliance

    private var complianceContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color.orange.opacity(0.14))
                        .frame(width: 44, height: 44)
                    Image(systemName: "exclamationmark.shield")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.orange)
                }
                .accessibilityHidden(true)

                Text("Before you start")
                    .font(.system(size: 14, weight: .semibold))
            }

            VStack(alignment: .leading, spacing: 10) {
                complianceRow(
                    icon: "person.2",
                    text: "Only for Google accounts you personally own"
                )
                complianceRow(
                    icon: "hand.tap",
                    text: "Switching is always manual. Nothing switches automatically."
                )
                complianceRow(
                    icon: "lock.shield",
                    text: "The app never contacts Google and never sends your tokens anywhere. A small residual risk remains; signing out and back in inside Antigravity is the zero-risk option."
                )
            }

            Button {
                store.acknowledgeCompliance()
            } label: {
                Text("I understand")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "power")
                        .font(.system(size: 11, weight: .medium))
                    Text("Quit")
                        .font(.caption)
                }
            }
            .buttonStyle(.link)
        }
    }

    private func complianceRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Helpers

    private func expiryDescription(_ expiry: Date) -> String {
        let relative = expiry.formatted(.relative(presentation: .named))
        guard let source = liveSourceLabel else {
            return "Token expires \(relative)"
        }
        return "Token expires \(relative) · \(source)"
    }

    private var liveSourceLabel: String? {
        switch store.liveSource {
        case .keychain: "Keychain"
        case .file: "fallback file"
        case nil: nil
        }
    }

    private func requestSwitch(_ profile: Profile) {
        if store.dontAskAgain {
            Task { await store.switchTo(email: profile.email) }
        } else {
            pendingEmail = profile.email
            showSwitchDialog = true
        }
    }

    private func performPendingSwitch() {
        guard let email = pendingEmail else { return }
        pendingEmail = nil
        Task { await store.switchTo(email: email) }
    }
}

// MARK: - Components

private struct SectionHeader: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(.secondary)
            .padding(.leading, 2)
    }
}

private struct Avatar: View {
    let email: String
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(AvatarColor.color(for: email))
            Text(AvatarColor.initial(for: email))
                .font(.system(size: size * 0.39, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private enum AvatarColor {
    // Muted, solid palette. FNV-1a keeps the choice stable across launches,
    // unlike Swift's per-process randomized Hasher.
    private static let palette: [Color] = [
        Color(red: 0.40, green: 0.49, blue: 0.60),
        Color(red: 0.33, green: 0.53, blue: 0.52),
        Color(red: 0.47, green: 0.55, blue: 0.42),
        Color(red: 0.63, green: 0.52, blue: 0.33),
        Color(red: 0.62, green: 0.44, blue: 0.44),
        Color(red: 0.45, green: 0.48, blue: 0.52),
    ]

    static func color(for email: String) -> Color {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in email.lowercased().utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1_099_511_628_211
        }
        return palette[Int(hash % UInt64(palette.count))]
    }

    static func initial(for email: String) -> String {
        let localPart = email.split(separator: "@", maxSplits: 1).first.map(String.init) ?? email
        guard let first = localPart.first else { return "?" }
        return String(first).uppercased()
    }
}

private struct IconChip: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 24, height: 24)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
            .accessibilityHidden(true)
    }
}

private struct StepRow: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(number)")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 16, height: 16)
                .background(Circle().fill(Color.primary.opacity(0.06)))
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

private struct RowButtonStyle: ButtonStyle {
    let hovered: Bool
    let reduceMotion: Bool
    let cornerRadius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(hovered ? Color.primary.opacity(0.05) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.15), value: hovered)
    }
}

private struct AccountRow: View {
    let profile: Profile
    let busy: Bool
    let onSwitch: () -> Void
    let onRemove: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 4) {
            if profile.isLive {
                rowContent
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color.accentColor.opacity(0.08))
                    )
            } else {
                Button(action: onSwitch) {
                    rowContent
                }
                .buttonStyle(
                    RowButtonStyle(
                        hovered: hovering && !busy,
                        reduceMotion: reduceMotion,
                        cornerRadius: 10
                    )
                )
                .disabled(busy)
                .accessibilityLabel("Switch to \(profile.email)")
            }

            Button(action: onRemove) {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(busy)
            .accessibilityLabel("Remove \(profile.email)")
            .help("Remove \(profile.email)")
        }
        .onHover { hovering = $0 }
    }

    private var rowContent: some View {
        HStack(spacing: 8) {
            Avatar(email: profile.email, size: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text(profile.displayName)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(profile.displayName)

                if let label = profile.label, !label.isEmpty {
                    Text(profile.email)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(profile.email)
                }
            }

            Spacer(minLength: 8)

            if profile.isLive {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.green)
                    Text("Active")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                }
            } else {
                HStack(spacing: 4) {
                    Text("Switch")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(minHeight: 40)
        .contentShape(Rectangle())
    }
}

private struct ActionRow: View {
    let icon: String
    let title: String
    var showsChevron = false
    var isEnabled = true
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                IconChip(systemName: icon)
                Text(title)
                    .font(.callout)
                    .foregroundStyle(isEnabled ? Color.primary : Color.secondary)
                Spacer(minLength: 8)
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(
            RowButtonStyle(
                hovered: hovering && isEnabled,
                reduceMotion: reduceMotion,
                cornerRadius: 10
            )
        )
        .disabled(!isEnabled)
        .onHover { hovering = $0 }
    }
}
