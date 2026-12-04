import Foundation
import XCTest
@testable import AGYSwitch

actor FakeAppControl: AppControl {
    private var running: Bool
    private let honorsQuitRequest: Bool
    private let launchSucceeds: Bool
    private(set) var events: [String] = []

    init(running: Bool, honorsQuitRequest: Bool = true, launchSucceeds: Bool = true) {
        self.running = running
        self.honorsQuitRequest = honorsQuitRequest
        self.launchSucceeds = launchSucceeds
    }

    func isRunning(bundleID: String) async -> Bool { running }

    func requestQuit(bundleID: String) async {
        events.append("quit:\(bundleID)")
        if honorsQuitRequest { running = false }
    }

    func forceQuit(bundleID: String) async {
        events.append("force:\(bundleID)")
        running = false
    }

    func launch(appAt url: URL) async -> Bool {
        events.append("launch:\(url.lastPathComponent)")
        if launchSucceeds { running = true }
        return launchSucceeds
    }
}

final class ChatGPTProviderTests: XCTestCase {
    private var directory: URL!
    private var authURL: URL!
    private var backend: FakeSecretBackend!

    private let fastTiming = ChatGPTProvider.Timing(
        quit: .milliseconds(60),
        launch: .milliseconds(60),
        poll: .milliseconds(5)
    )

    override func setUpWithError() throws {
        directory = try makeTempDirectory()
        authURL = directory.appendingPathComponent(".codex/auth.json")
        backend = FakeSecretBackend()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func provider(apps: AppControl = FakeAppControl(running: false)) -> ChatGPTProvider {
        ChatGPTProvider(backend: backend, authFileURL: authURL, apps: apps, timing: fastTiming)
    }

    private func authJSON(email: String?, plan: String? = "plus", exp: Int = 1_800_000_000) throws -> [String: Any] {
        var claims: [String: Any] = [
            "exp": exp,
            "https://api.openai.com/auth": ["chatgpt_plan_type": plan ?? "", "chatgpt_user_id": "u-1"],
        ]
        if let email { claims["email"] = email }
        return [
            "auth_mode": "chatgpt",
            "OPENAI_API_KEY": NSNull(),
            "tokens": [
                "id_token": try unsignedJWT(claims: claims),
                "access_token": "access-fake",
                "refresh_token": "refresh-fake",
                "account_id": "acct-1",
                "oauth_provenance": ["client": "codex", "nested": ["flag": true]],
            ],
            "last_refresh": "2026-12-01T10:00:00Z",
            "future_key": ["keep": 1],
        ]
    }


    func testParseReadsEmailExpiryAndPlanFromTheIDToken() throws {
        let credential = ChatGPTCredentials.parse(try authJSON(email: "me@example.com", plan: "plus"))

        XCTAssertEqual(credential.email, "me@example.com")
        XCTAssertEqual(credential.expiry, Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(credential.detail, "Plus plan")
    }

    func testParseWithoutAnIDTokenYieldsNoEmail() {
        for json in [
            [:],
            ["tokens": [:]],
            ["tokens": ["id_token": "not-a-jwt"]],
            ["tokens": ["id_token": "a.%%%not-base64%%%.c"]],
            ["tokens": ["id_token": "a." + Data("[1,2]".utf8).base64EncodedString() + ".c"]],
            ["tokens": ["id_token": 42]],
        ] as [[String: Any]] {
            let credential = ChatGPTCredentials.parse(json)
            XCTAssertNil(credential.email)
            XCTAssertNil(credential.expiry)
            XCTAssertNil(credential.detail)
            XCTAssertEqual(credential.json.count, json.count)
        }
    }

    func testParseToleratesAMissingPlanClaim() throws {
        let jwt = try unsignedJWT(claims: ["email": "me@example.com"])
        let credential = ChatGPTCredentials.parse(["tokens": ["id_token": jwt]])

        XCTAssertEqual(credential.email, "me@example.com")
        XCTAssertNil(credential.detail)
        XCTAssertNil(credential.expiry)
    }


    func testReadLiveIsNilWhenAuthFileIsMissing() async throws {
        let live = try await provider().readLive()
        XCTAssertNil(live)
    }

    func testReadLiveThrowsOnGarbledAuthFile() async throws {
        try FileManager.default.createDirectory(
            at: authURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("{broken".utf8).write(to: authURL)

        do {
            _ = try await provider().readLive()
            XCTFail("Expected a garbled auth.json to throw")
        } catch {
            XCTAssertEqual(error as? TokenCodecError, .malformed)
        }
    }

    func testInstallRoundTripsPrivatelyAndKeepsUnknownKeys() async throws {
        let chatgpt = provider()
        let credential = ChatGPTCredentials.parse(try authJSON(email: "me@example.com"))

        try await chatgpt.install(credential)

        XCTAssertEqual(try posixPermissions(authURL), 0o600)
        XCTAssertEqual(try posixPermissions(authURL.deletingLastPathComponent()), 0o700)

        let live = try await chatgpt.readLive()
        XCTAssertEqual(live, credential)
        XCTAssertEqual(live?.email, "me@example.com")
        XCTAssertNotNil(live?.json["future_key"])
        let tokens = live?.json["tokens"] as? [String: Any]
        XCTAssertEqual((tokens?["oauth_provenance"] as? [String: Any])?["client"] as? String, "codex")
        XCTAssertTrue(live?.json["OPENAI_API_KEY"] is NSNull)
    }

    func testInstallReplacesTheFileAndLeavesNoTemporaryFiles() async throws {
        let chatgpt = provider()
        try await chatgpt.install(ChatGPTCredentials.parse(try authJSON(email: "first@example.com")))
        try await chatgpt.install(ChatGPTCredentials.parse(try authJSON(email: "second@example.com")))

        let live = try await chatgpt.readLive()
        XCTAssertEqual(live?.email, "second@example.com")

        let names = try FileManager.default.contentsOfDirectory(atPath: authURL.deletingLastPathComponent().path)
        XCTAssertEqual(names, ["auth.json"])
    }

    func testInstallQuitsARunningAppBeforeTheSwap() async throws {
        let apps = FakeAppControl(running: true)
        try await provider(apps: apps).install(ChatGPTCredentials.parse(try authJSON(email: "me@example.com")))

        let events = await apps.events
        XCTAssertEqual(events, ["quit:com.openai.codex"])
        let stillRunning = await apps.isRunning(bundleID: ChatGPTProvider.bundleID)
        XCTAssertFalse(stillRunning)
    }


    func testProfileSaveListLoadRemoveUsesTheChatGPTService() async throws {
        let chatgpt = provider()
        let credential = ChatGPTCredentials.parse(try authJSON(email: "me@example.com"))

        let saved = try await chatgpt.save(credential)
        XCTAssertEqual(saved, "me@example.com")

        let listed = try await chatgpt.listProfiles()
        XCTAssertEqual(listed, ["me@example.com"])

        let inChatGPTService = try await backend.accounts(service: "chatgpt-profile")
        let inAntigravityService = try await backend.accounts(service: "gemini-profile")
        XCTAssertEqual(inChatGPTService, ["me@example.com"])
        XCTAssertTrue(inAntigravityService.isEmpty)

        let raw = try await backend.get(service: "chatgpt-profile", account: "me@example.com")
        XCTAssertTrue(raw?.hasPrefix(TokenCodec.prefix) ?? false)

        let loaded = try await chatgpt.loadProfile(email: "me@example.com")
        XCTAssertEqual(loaded, credential)
        XCTAssertEqual(loaded?.detail, "Plus plan")

        try await chatgpt.remove(email: "me@example.com")
        let afterRemove = try await chatgpt.listProfiles()
        XCTAssertTrue(afterRemove.isEmpty)
    }

    func testSaveRejectsACredentialWithoutAnEmail() async throws {
        let credential = ChatGPTCredentials.parse(try authJSON(email: nil))

        do {
            _ = try await provider().save(credential)
            XCTFail("Expected save to reject a credential without an email")
        } catch {
            XCTAssertEqual(error as? TokenStoreError, .missingEmail)
        }
    }


    func testRestartQuitsThenRelaunchesARunningApp() async {
        let apps = FakeAppControl(running: true)
        let came = await provider(apps: apps).restart()

        XCTAssertTrue(came)
        let events = await apps.events
        XCTAssertEqual(events, ["quit:com.openai.codex", "launch:ChatGPT.app"])
    }

    func testRestartJustLaunchesWhenTheAppWasNotRunning() async {
        let apps = FakeAppControl(running: false)
        let came = await provider(apps: apps).restart()

        XCTAssertTrue(came)
        let events = await apps.events
        XCTAssertEqual(events, ["launch:ChatGPT.app"])
    }

    func testRestartForceQuitsAnAppThatIgnoresTheQuitRequest() async {
        let apps = FakeAppControl(running: true, honorsQuitRequest: false)
        let came = await provider(apps: apps).restart()

        XCTAssertTrue(came)
        let events = await apps.events
        XCTAssertEqual(events, ["quit:com.openai.codex", "force:com.openai.codex", "launch:ChatGPT.app"])
    }

    func testRestartReportsFailureWhenTheAppCannotLaunch() async {
        let apps = FakeAppControl(running: false, launchSucceeds: false)
        let came = await provider(apps: apps).restart()
        XCTAssertFalse(came)
    }


    func testPrepareForNewSignInSavesTheLiveAccountThenClearsAuthAndRestarts() async throws {
        let apps = FakeAppControl(running: true)
        let chatgpt = provider(apps: apps)
        let credential = ChatGPTCredentials.parse(try authJSON(email: "me@example.com"))
        try await provider().install(credential)

        try await chatgpt.prepareForNewSignIn()

        let saved = try await chatgpt.loadProfile(email: "me@example.com")
        XCTAssertEqual(saved, credential)
        let live = try await chatgpt.readLive()
        XCTAssertNil(live)
        let events = await apps.events
        XCTAssertEqual(events, ["quit:com.openai.codex", "launch:ChatGPT.app"])
    }

    func testPrepareForNewSignInKeepsAuthFileWhenTheLiveAccountCannotBeSaved() async throws {
        let apps = FakeAppControl(running: true)
        let chatgpt = provider(apps: apps)
        try await provider().install(ChatGPTCredentials.parse(try authJSON(email: nil)))

        do {
            try await chatgpt.prepareForNewSignIn()
            XCTFail("Expected prepare to refuse when the live account cannot be saved")
        } catch {
            XCTAssertEqual(error as? TokenStoreError, .missingEmail)
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: authURL.path))
        let events = await apps.events
        XCTAssertTrue(events.isEmpty)
    }
}
