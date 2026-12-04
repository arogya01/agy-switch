import AppKit
import Foundation

enum ProviderID: String, CaseIterable, Sendable {
    case antigravity
    case chatgpt
}

enum AccentKey: Sendable {
    case blue
    case green
}

struct OpenAction: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    /// The section header already names the provider, so the button repeats only what differs.
    let shortTitle: String
    let appPath: String

    var appName: String {
        URL(fileURLWithPath: appPath).lastPathComponent
    }
}

struct RestartRateLimit: Sendable {
    let maxPerMinute: Int
    let warning: String
}

struct ProviderDescriptor: Sendable {
    let name: String
    let shortName: String
    let glyph: String
    let accent: AccentKey
    let confirmMessage: String
    let removeMessage: @Sendable (String) -> String
    let addInstructions: [String]
    let signedOutHint: String
    let restartRateLimit: RestartRateLimit?
    let openActions: [OpenAction]
    let labelKeyPrefix: String
}

protocol AccountProvider: Sendable {
    var id: ProviderID { get }
    var descriptor: ProviderDescriptor { get }

    func readLive() async throws -> Credential?
    func listProfiles() async throws -> [String]
    func save(_ credential: Credential) async throws -> String
    func remove(email: String) async throws
    func loadProfile(email: String) async throws -> Credential?
    func install(_ credential: Credential) async throws
    /// Stops the provider's app and brings it back. Returns whether it came back.
    func restart() async -> Bool
    /// Leaves the app ready for a different sign-in without losing the current account.
    func prepareForNewSignIn() async throws
    @MainActor func openApp(_ action: OpenAction) -> Bool
}

extension AccountProvider {
    @MainActor
    func openApp(_ action: OpenAction) -> Bool {
        AppLauncher.open(path: action.appPath)
    }
}

enum AppLauncher {
    @MainActor
    static func open(path: String) -> Bool {
        guard FileManager.default.fileExists(atPath: path) else { return false }
        return NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }
}

struct ProviderRegistry: Sendable {
    static let live = ProviderRegistry([AntigravityProvider(), ChatGPTProvider()])

    private let table: [ProviderID: any AccountProvider]

    init(_ providers: [any AccountProvider]) {
        table = Dictionary(uniqueKeysWithValues: providers.map { ($0.id, $0) })
    }

    var ids: [ProviderID] {
        ProviderID.allCases.filter { table[$0] != nil }
    }

    subscript(id: ProviderID) -> any AccountProvider {
        guard let provider = table[id] else {
            preconditionFailure("No provider registered for \(id.rawValue)")
        }
        return provider
    }
}
