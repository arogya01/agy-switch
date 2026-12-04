import Foundation
import XCTest
@testable import AGYSwitch

final class AntigravityProviderTests: XCTestCase {
    private var directory: URL!
    private var fileURL: URL!
    private var backend: FakeSecretBackend!
    private var provider: AntigravityProvider!

    private var sample: Credential {
        AntigravityCredentials.parse([
            "token": [
                "access_token": "ya29.fake",
                "refresh_token": "1//fake",
                "expiry": "2026-11-04T15:15:50.218053+05:30",
            ],
            "auth_method": "consumer",
            "id_token_email": "me@example.com",
        ])
    }

    override func setUpWithError() throws {
        directory = try makeTempDirectory()
        fileURL = directory.appendingPathComponent("jetski-standalone-oauth-token")
        backend = FakeSecretBackend()
        provider = AntigravityProvider(backend: backend, tokenFileURL: fileURL)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testInstallWritesKeychainAndPrivateFile() async throws {
        try await provider.install(sample)

        let live = try await provider.readLive()
        XCTAssertEqual(live, sample)
        XCTAssertEqual(live?.email, "me@example.com")

        let raw = try await backend.get(
            service: AntigravityProvider.liveService,
            account: AntigravityProvider.liveAccount
        )
        XCTAssertTrue(raw?.hasPrefix(TokenCodec.prefix) ?? false)
        XCTAssertEqual(try posixPermissions(fileURL), 0o600)
    }

    func testReadLiveFallsBackToFile() async throws {
        try await provider.install(sample)
        try await backend.delete(
            service: AntigravityProvider.liveService,
            account: AntigravityProvider.liveAccount
        )

        let fromFile = try await provider.readLive()
        XCTAssertEqual(fromFile, sample)
        XCTAssertEqual(fromFile?.email, "me@example.com")
    }

    func testReadLiveIsNilWithoutKeychainItemOrFile() async throws {
        let live = try await provider.readLive()
        XCTAssertNil(live)
    }

    func testProfileSaveListLoadRemove() async throws {
        let saved = try await provider.save(sample)
        XCTAssertEqual(saved, "me@example.com")

        let listed = try await provider.listProfiles()
        XCTAssertEqual(listed, ["me@example.com"])

        let raw = try await backend.get(service: "gemini-profile", account: "me@example.com")
        XCTAssertNotNil(raw)

        let loaded = try await provider.loadProfile(email: "me@example.com")
        XCTAssertEqual(loaded, sample)

        try await provider.remove(email: "me@example.com")

        let afterRemove = try await provider.listProfiles()
        XCTAssertTrue(afterRemove.isEmpty)

        let missing = try await provider.loadProfile(email: "me@example.com")
        XCTAssertNil(missing)
    }

    func testSaveRequiresEmail() async {
        let credential = AntigravityCredentials.parse(["token": ["access_token": "ya29.fake"]])

        do {
            _ = try await provider.save(credential)
            XCTFail("Expected save to reject a credential without an email")
        } catch {
            XCTAssertEqual(error as? TokenStoreError, .missingEmail)
        }
    }

    func testCorruptProfileThrows() async throws {
        try await backend.set(
            service: AntigravityProvider.profileService,
            account: "broken@example.com",
            value: "not-a-token"
        )

        do {
            _ = try await provider.loadProfile(email: "broken@example.com")
            XCTFail("Expected corrupt profile to throw")
        } catch {
            XCTAssertEqual(error as? TokenCodecError, .malformed)
        }
    }
}
