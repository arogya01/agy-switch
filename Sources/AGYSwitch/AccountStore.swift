import Darwin
import Foundation

enum TokenSource: String, Sendable {
    case keychain
    case file
}

struct LiveToken: Sendable {
    let bundle: TokenBundle
    let source: TokenSource
}

enum TokenStoreError: Error, LocalizedError, Equatable {
    case missingEmail
    case fileWriteFailed

    var errorDescription: String? {
        switch self {
        case .missingEmail:
            "The live token has no email address, so it cannot be saved."
        case .fileWriteFailed:
            "The fallback token file could not be written."
        }
    }
}

protocol TokenStore: Sendable {
    func readLive() async throws -> LiveToken?
    func writeLive(_ bundle: TokenBundle) async throws
    func listProfiles() async throws -> [String]
    func save(_ bundle: TokenBundle) async throws -> String
    func remove(email: String) async throws
    func loadProfile(email: String) async throws -> TokenBundle?
}

struct KeychainTokenStore: TokenStore {
    static let liveService = "gemini"
    static let liveAccount = "antigravity"
    static let profileService = "gemini-profile"

    static var defaultTokenFileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/jetski-standalone-oauth-token")
    }

    private let backend: SecretBackend
    private let tokenFileURL: URL

    init(
        backend: SecretBackend = SecurityCLI(),
        tokenFileURL: URL = KeychainTokenStore.defaultTokenFileURL
    ) {
        self.backend = backend
        self.tokenFileURL = tokenFileURL
    }

    func readLive() async throws -> LiveToken? {
        // Keychain wins. A denied or missing Keychain item falls through to the
        // login-time file, matching the backend's own read order.
        if let raw = (try? await backend.get(service: Self.liveService, account: Self.liveAccount)) ?? nil,
           let bundle = try? TokenCodec.decode(raw),
           !bundle.json.isEmpty {
            return LiveToken(bundle: bundle, source: .keychain)
        }

        guard FileManager.default.fileExists(atPath: tokenFileURL.path) else { return nil }
        let data = try Data(contentsOf: tokenFileURL)
        guard let bundle = try? TokenCodec.decodeFileData(data) else { return nil }
        return LiveToken(bundle: bundle, source: .file)
    }

    func writeLive(_ bundle: TokenBundle) async throws {
        let encoded = try TokenCodec.encode(bundle)
        try await backend.set(
            service: Self.liveService,
            account: Self.liveAccount,
            value: encoded
        )
        try writeTokenFile(bundle)
    }

    func listProfiles() async throws -> [String] {
        try await backend.accounts(service: Self.profileService)
    }

    func save(_ bundle: TokenBundle) async throws -> String {
        guard let email = bundle.email, !email.isEmpty else {
            throw TokenStoreError.missingEmail
        }
        let encoded = try TokenCodec.encode(bundle)
        try await backend.set(
            service: Self.profileService,
            account: email,
            value: encoded
        )
        return email
    }

    func remove(email: String) async throws {
        try await backend.delete(service: Self.profileService, account: email)
    }

    func loadProfile(email: String) async throws -> TokenBundle? {
        guard let raw = try await backend.get(service: Self.profileService, account: email) else {
            return nil
        }
        return try TokenCodec.decode(raw)
    }

    private func writeTokenFile(_ bundle: TokenBundle) throws {
        let data = try TokenCodec.fileData(bundle)
        let fileManager = FileManager.default
        let directory = tokenFileURL.deletingLastPathComponent()

        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )

        let temporary = directory.appendingPathComponent(
            ".jetski-standalone-oauth-token.\(UUID().uuidString).tmp"
        )

        guard fileManager.createFile(
            atPath: temporary.path,
            contents: data,
            attributes: [.posixPermissions: 0o600]
        ) else {
            throw TokenStoreError.fileWriteFailed
        }

        guard rename(temporary.path, tokenFileURL.path) == 0 else {
            try? fileManager.removeItem(at: temporary)
            throw TokenStoreError.fileWriteFailed
        }
    }
}

final class ProfileLabels {
    private static let prefix = "agySwitch.label."
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func label(for email: String) -> String? {
        guard let raw = defaults.string(forKey: Self.prefix + email) else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    func setLabel(_ label: String?, for email: String) {
        let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            defaults.removeObject(forKey: Self.prefix + email)
        } else {
            defaults.set(trimmed, forKey: Self.prefix + email)
        }
    }

    func remove(email: String) {
        defaults.removeObject(forKey: Self.prefix + email)
    }
}
