import SwiftUI

struct ProviderAccent: Sendable {
    let accent: Color
    let tint: Color
}

struct AvatarPair: Sendable {
    let background: Color
    let letter: Color
}

struct Theme: Sendable {
    let panel: Color
    let line: Color
    let hover: Color
    let controlFill: Color
    let text: Color
    let muted: Color
    let faint: Color
    let danger: Color
    let accents: [AccentKey: ProviderAccent]
    let avatars: [AvatarPair]

    func accent(_ key: AccentKey) -> ProviderAccent {
        accents[key] ?? ProviderAccent(accent: text, tint: hover)
    }

    /// FNV-1a keeps the pick stable across launches, unlike Swift's per-process Hasher.
    func avatar(for email: String) -> AvatarPair {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in email.lowercased().utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1_099_511_628_211
        }
        return avatars[Int(hash % UInt64(avatars.count))]
    }

    static func initial(for email: String) -> String {
        let localPart = email.split(separator: "@", maxSplits: 1).first.map(String.init) ?? email
        guard let first = localPart.first else { return "?" }
        return String(first).uppercased()
    }

    static let light = Theme(
        panel: Color(hex: 0xFFFFFF),
        line: Color(hex: 0xE9E9E7),
        hover: Color(hex: 0xF3F3F1),
        controlFill: Color(hex: 0xEAEAE8),
        text: Color(hex: 0x2F2E2B),
        muted: Color(hex: 0x6F6E69),
        faint: Color(hex: 0x7A7973),
        danger: Color(hex: 0xB4443A),
        accents: [
            .blue: ProviderAccent(accent: Color(hex: 0x4F6FAE), tint: Color(hex: 0xEAEFF8)),
            .green: ProviderAccent(accent: Color(hex: 0x3F7D5C), tint: Color(hex: 0xE7F1EB)),
        ],
        avatars: [
            AvatarPair(background: Color(hex: 0xF6EBE5), letter: Color(hex: 0x94553A)),
            AvatarPair(background: Color(hex: 0xE4F0F2), letter: Color(hex: 0x2F6672)),
            AvatarPair(background: Color(hex: 0xF3EFDC), letter: Color(hex: 0x6F5F1F)),
            AvatarPair(background: Color(hex: 0xF6E8EE), letter: Color(hex: 0x8A3F5E)),
        ]
    )

    static let dark = Theme(
        panel: Color(hex: 0x18181A),
        line: Color(hex: 0x262628),
        hover: Color(hex: 0x212123),
        controlFill: Color(hex: 0x2C2C2F),
        text: Color(hex: 0xEDEDEC),
        muted: Color(hex: 0xA3A3A0),
        faint: Color(hex: 0x8B8B88),
        danger: Color(hex: 0xE58A80),
        accents: [
            .blue: ProviderAccent(
                accent: Color(hex: 0x8FA9DD),
                tint: Color(hex: 0x8FA9DD, opacity: 0.14)
            ),
            .green: ProviderAccent(
                accent: Color(hex: 0x7CC19B),
                tint: Color(hex: 0x7CC19B, opacity: 0.13)
            ),
        ],
        avatars: [
            AvatarPair(background: Color(hex: 0xD68C6E, opacity: 0.16), letter: Color(hex: 0xE3A78D)),
            AvatarPair(background: Color(hex: 0x6EAAB9, opacity: 0.16), letter: Color(hex: 0x8FC3CF)),
            AvatarPair(background: Color(hex: 0xC8B464, opacity: 0.16), letter: Color(hex: 0xD6C27F)),
            AvatarPair(background: Color(hex: 0xC87896, opacity: 0.16), letter: Color(hex: 0xDD9DB4)),
        ]
    )
}

/// One set of edges for the whole menu, so headers, rows, notes and links share a left and right line.
enum Layout {
    static let panelInset: CGFloat = 6
    static let rowInset: CGFloat = 10
    /// The chevron width plus its gap, so row avatars sit under the provider tile.
    static let indent: CGFloat = 20
    static let columnGap: CGFloat = 8
    /// The avatar width. Step markers and icons use it too, so their text lines up with account names.
    static let leadColumn: CGFloat = 22
}

extension Theme {
    init(_ scheme: ColorScheme) {
        self = scheme == .dark ? Self.dark : Self.light
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue: Theme = .light
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}
