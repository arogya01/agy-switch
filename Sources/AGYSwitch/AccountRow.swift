import SwiftUI

struct AccountRow: View {
    let profile: Profile
    let accent: ProviderAccent
    let busy: Bool
    let onSwitch: () -> Void
    let onSave: () -> Void
    let onRemove: () -> Void

    @Environment(\.theme) private var theme
    @State private var hovering = false

    var body: some View {
        HStack(spacing: Layout.columnGap) {
            Avatar(email: profile.email)

            VStack(alignment: .leading, spacing: 0) {
                Text(profile.displayName)
                    .font(.system(size: 13))
                    .foregroundStyle(theme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let secondary {
                    Text(secondary)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .help(profile.email)

            Spacer(minLength: 4)

            if profile.isSaved {
                Button(action: onRemove) {
                    Image(systemName: "trash")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.faint)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(busy)
                .opacity(hovering ? 1 : 0)
                .accessibilityLabel("Remove \(profile.email)")
                .help("Remove \(profile.email)")
            } else {
                PillButton(title: "Save", isEnabled: !busy, action: onSave)
                    .accessibilityLabel("Save \(profile.email)")
            }

            if profile.isLive {
                Text("Current")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(accent.accent)
                    .padding(.horizontal, 8)
            } else {
                PillButton(title: "Switch", isEnabled: !busy, action: onSwitch)
                    .accessibilityLabel("Switch to \(profile.email)")
            }
        }
        .padding(.leading, Layout.rowInset)
        .padding(.trailing, Layout.rowInset - 8)
        .frame(height: 36)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(profile.isLive || hovering ? theme.hover : Color.clear)
        )
        .onHover { hovering = $0 }
    }

    private var secondary: String? {
        if let label = profile.label, !label.isEmpty { return profile.email }
        return profile.detail
    }
}
