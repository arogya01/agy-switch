import AppKit
import Foundation

protocol AppControl: Sendable {
    func isRunning(bundleID: String) async -> Bool
    func requestQuit(bundleID: String) async
    func forceQuit(bundleID: String) async
    func launch(appAt url: URL) async -> Bool
}

struct WorkspaceAppControl: AppControl {
    func isRunning(bundleID: String) async -> Bool {
        await MainActor.run {
            !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
        }
    }

    func requestQuit(bundleID: String) async {
        await MainActor.run {
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .forEach { _ = $0.terminate() }
        }
    }

    func forceQuit(bundleID: String) async {
        await MainActor.run {
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .forEach { _ = $0.forceTerminate() }
        }
    }

    func launch(appAt url: URL) async -> Bool {
        await MainActor.run { NSWorkspace.shared.open(url) }
    }
}

struct ChatGPTProvider: AccountProvider {
    static let profileService = "chatgpt-profile"
    static let bundleID = "com.openai.codex"
    static let appPath = "/Applications/ChatGPT.app"

    static var defaultAuthFileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex/auth.json")
    }

    struct Timing: Sendable {
        var quit: Duration = .seconds(10)
        var launch: Duration = .seconds(15)
        var poll: Duration = .milliseconds(200)
    }

    static let descriptor = ProviderDescriptor(
        name: "ChatGPT",
        shortName: "ChatGPT",
        glyph: "bubble.left",
        accent: .green,
        confirmMessage: "ChatGPT quits and reopens on the new account, so running tasks in the app stop. Terminal codex sessions may also pick up the new account.",
        removeMessage: { email in
            "The saved copy of \(email) is deleted. Your current ChatGPT sign-in is not affected."
        },
        addInstructions: [
            "ChatGPT restarts at its sign-in screen",
            "Sign in with the new account",
            "Return here",
        ],
        signedOutHint: "Not signed in. Open ChatGPT to sign in.",
        restartRateLimit: nil,
        openActions: [OpenAction(id: "chatgpt", title: "Open ChatGPT", shortTitle: "Open app", appPath: appPath)],
        labelKeyPrefix: "agySwitch.chatgpt.label."
    )

    let id = ProviderID.chatgpt
    var descriptor: ProviderDescriptor { Self.descriptor }

    private let authFileURL: URL
    private let apps: AppControl
    private let timing: Timing
    private let vault: ProfileVault

    init(
        backend: SecretBackend = SecurityCLI(),
        authFileURL: URL = ChatGPTProvider.defaultAuthFileURL,
        apps: AppControl = WorkspaceAppControl(),
        timing: Timing = Timing()
    ) {
        self.authFileURL = authFileURL
        self.apps = apps
        self.timing = timing
        self.vault = ProfileVault(
            backend: backend,
            service: Self.profileService,
            parser: ChatGPTCredentials.parse
        )
    }

    func readLive() async throws -> Credential? {
        guard FileManager.default.fileExists(atPath: authFileURL.path) else { return nil }
        let data = try Data(contentsOf: authFileURL)
        return try TokenCodec.decodeFileData(data, parser: ChatGPTCredentials.parse)
    }

    /// A running app can refresh and rewrite auth.json at any time, so it quits before the swap.
    func install(_ credential: Credential) async throws {
        let data = try JSONSerialization.data(
            withJSONObject: credential.json,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
        await quitApp()
        try AtomicFile.write(data, to: authFileURL)
    }

    func listProfiles() async throws -> [String] { try await vault.list() }
    func save(_ credential: Credential) async throws -> String { try await vault.save(credential) }
    func remove(email: String) async throws { try await vault.remove(email: email) }
    func loadProfile(email: String) async throws -> Credential? { try await vault.load(email: email) }

    func restart() async -> Bool {
        await quitApp()
        guard await apps.launch(appAt: URL(fileURLWithPath: Self.appPath)) else { return false }
        return await wait(timeout: timing.launch) { await apps.isRunning(bundleID: Self.bundleID) }
    }

    private func quitApp() async {
        let bundleID = Self.bundleID
        guard await apps.isRunning(bundleID: bundleID) else { return }

        await apps.requestQuit(bundleID: bundleID)
        if await wait(timeout: timing.quit, until: { await !apps.isRunning(bundleID: bundleID) }) { return }
        await apps.forceQuit(bundleID: bundleID)
        _ = await wait(timeout: timing.quit) { await !apps.isRunning(bundleID: bundleID) }
    }

    /// The live account is saved before auth.json goes, so nothing is lost.
    /// No logout endpoint is called, which keeps the saved refresh token valid.
    func prepareForNewSignIn() async throws {
        if let live = try await readLive() {
            _ = try await save(live)
        }
        await quitApp()
        if FileManager.default.fileExists(atPath: authFileURL.path) {
            try FileManager.default.removeItem(at: authFileURL)
        }
        _ = await restart()
    }

    private func wait(timeout: Duration, until condition: () async -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while true {
            if await condition() { return true }
            if ContinuousClock.now >= deadline { return false }
            try? await Task.sleep(for: timing.poll)
        }
    }
}

enum ChatGPTCredentials {
    static func parse(_ json: [String: Any]) -> Credential {
        let tokens = json["tokens"] as? [String: Any]
        let claims = (tokens?["id_token"] as? String).flatMap(jwtClaims)
        let auth = claims?["https://api.openai.com/auth"] as? [String: Any]

        return Credential(
            json: json,
            email: claims?["email"] as? String,
            expiry: (claims?["exp"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) },
            detail: (auth?["chatgpt_plan_type"] as? String).flatMap(planDescription)
        )
    }

    private static func jwtClaims(_ jwt: String) -> [String: Any]? {
        let parts = jwt.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2 else { return nil }

        var base64 = parts[1]
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)

        guard let data = Data(base64Encoded: base64),
              let object = try? JSONSerialization.jsonObject(with: data)
        else { return nil }
        return object as? [String: Any]
    }

    private static func planDescription(_ plan: String) -> String? {
        let words = plan.replacingOccurrences(of: "_", with: " ")
        guard !words.isEmpty else { return nil }
        return words.prefix(1).uppercased() + words.dropFirst() + " plan"
    }
}
