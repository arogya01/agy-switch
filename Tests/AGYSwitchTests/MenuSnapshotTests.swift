import AppKit
import SwiftUI
import XCTest
@testable import AGYSwitch

private struct SnapProvider: AccountProvider {
    let id: ProviderID
    let descriptor: ProviderDescriptor
    let live: String
    let saved: [String]

    func readLive() async throws -> Credential? { Credential(json: ["e": live], email: live, detail: id == .chatgpt ? "Plus plan" : nil) }
    func listProfiles() async throws -> [String] { saved }
    func save(_ credential: Credential) async throws -> String { credential.email ?? "" }
    func remove(email: String) async throws {}
    func loadProfile(email: String) async throws -> Credential? { nil }
    func install(_ credential: Credential) async throws {}
    func restart() async -> Bool { true }
    func prepareForNewSignIn() async throws {}
    @MainActor func openApp(_ action: OpenAction) -> Bool { true }
}

@MainActor
final class MenuSnapshotTests: XCTestCase {
    func testRenderMenuWhenSnapDirIsSet() async throws {
        let out = ProcessInfo.processInfo.environment["SNAP_DIR"] ?? ""
        try XCTSkipIf(out.isEmpty)
        let suite = "snap.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let registry = ProviderRegistry([
            SnapProvider(id: .antigravity, descriptor: AntigravityProvider.descriptor, live: "work@example.com",
                         saved: ["personal@example.com", "side@example.com", "work@example.com", "lab@example.com"]),
            SnapProvider(id: .chatgpt, descriptor: ChatGPTProvider.descriptor, live: "plus@example.com",
                         saved: ["team@example.com", "plus@example.com", "pro@example.com"]),
        ])
        let store = AppStore(registry: registry, defaults: defaults)
        store.acknowledgeCompliance()
        await store.refresh()
        store.setOpen(true, for: .antigravity)
        store.setOpen(true, for: .chatgpt)

        for scheme in [ColorScheme.light, .dark] {
            let view = MenuView().environment(store).environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.nsImage)
            let rep = NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation))!
            let png = rep.representation(using: .png, properties: [:])!
            try png.write(to: URL(fileURLWithPath: out).appendingPathComponent("menu-\(scheme == .light ? "light" : "dark").png"))
        }
    }
}
