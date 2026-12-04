import Foundation

struct AntigravityProvider: AccountProvider {
    static let liveService = "gemini"
    static let liveAccount = "antigravity"
    static let profileService = "gemini-profile"
    static let hubAppPath = "/Applications/Antigravity.app"

    static var defaultTokenFileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/jetski-standalone-oauth-token")
    }

    static let descriptor = ProviderDescriptor(
        name: "Antigravity",
        shortName: "Antigravity",
        glyph: "atom",
        accent: .blue,
        confirmMessage: "This interrupts running agents in Hub, IDE, and agy. Antigravity restarts on the new account.",
        removeMessage: { email in
            "The saved copy of \(email) is deleted. Your current Antigravity sign-in is not affected."
        },
        addInstructions: [
            "Open Antigravity",
            "Sign out, then sign in with the new account",
            "Return here",
        ],
        signedOutHint: "Not signed in. Open Antigravity to sign in.",
        restartRateLimit: RestartRateLimit(
            maxPerMinute: 3,
            warning: "More than 3 switches in a minute. Antigravity may stop auto-restarting its backend."
        ),
        openActions: [
            OpenAction(id: "antigravity", title: "Open Antigravity", shortTitle: "Open app", appPath: hubAppPath),
            OpenAction(
                id: "antigravity-ide",
                title: "Open Antigravity IDE",
                shortTitle: "Open IDE",
                appPath: "/Applications/Antigravity IDE.app"
            ),
        ],
        labelKeyPrefix: "agySwitch.label."
    )

    let id = ProviderID.antigravity
    var descriptor: ProviderDescriptor { Self.descriptor }

    private let backend: SecretBackend
    private let tokenFileURL: URL
    private let controller: BackendController
    private let vault: ProfileVault

    init(
        backend: SecretBackend = SecurityCLI(),
        tokenFileURL: URL = AntigravityProvider.defaultTokenFileURL,
        controller: BackendController = BackendController()
    ) {
        self.backend = backend
        self.tokenFileURL = tokenFileURL
        self.controller = controller
        self.vault = ProfileVault(
            backend: backend,
            service: Self.profileService,
            parser: AntigravityCredentials.parse
        )
    }

    func readLive() async throws -> Credential? {
        // Keychain wins. A denied or missing Keychain item falls through to the
        // login-time file, matching the backend's own read order.
        if let raw = (try? await backend.get(service: Self.liveService, account: Self.liveAccount)) ?? nil,
           let credential = try? TokenCodec.decode(raw, parser: AntigravityCredentials.parse),
           !credential.json.isEmpty {
            return credential
        }

        guard FileManager.default.fileExists(atPath: tokenFileURL.path) else { return nil }
        let data = try Data(contentsOf: tokenFileURL)
        return try? TokenCodec.decodeFileData(data, parser: AntigravityCredentials.parse)
    }

    func install(_ credential: Credential) async throws {
        try await backend.set(
            service: Self.liveService,
            account: Self.liveAccount,
            value: try TokenCodec.encode(credential)
        )
        try AtomicFile.write(try TokenCodec.fileData(credential), to: tokenFileURL)
    }

    func listProfiles() async throws -> [String] { try await vault.list() }
    func save(_ credential: Credential) async throws -> String { try await vault.save(credential) }
    func remove(email: String) async throws { try await vault.remove(email: email) }
    func loadProfile(email: String) async throws -> Credential? { try await vault.load(email: email) }

    func restart() async -> Bool {
        let stopped = await controller.stopAll()
        guard !stopped.hub.isEmpty else { return true }

        if await controller.waitForRespawn(oldHub: stopped.hub, timeout: 15) { return true }
        guard await MainActor.run(body: { AppLauncher.open(path: Self.hubAppPath) }) else { return false }
        return await controller.waitForRespawn(oldHub: stopped.hub, timeout: 10)
    }

    func prepareForNewSignIn() async throws {}
}

enum AntigravityCredentials {
    static func parse(_ json: [String: Any]) -> Credential {
        let token = json["token"] as? [String: Any]
        return Credential(
            json: json,
            email: json["id_token_email"] as? String,
            expiry: (token?["expiry"] as? String).flatMap(parseExpiry)
        )
    }

    private static func parseExpiry(_ text: String) -> Date? {
        guard !text.isEmpty else { return nil }

        for format in ["yyyy-MM-dd'T'HH:mm:ss.SSSSSSXXXXX", "yyyy-MM-dd'T'HH:mm:ssXXXXX"] {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }

        return ISO8601DateFormatter().date(from: text)
    }
}
