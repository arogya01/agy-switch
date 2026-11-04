import Foundation
import XCTest
@testable import AGYSwitch

final class AccountStoreTests: XCTestCase {
    private var directory: URL!
    private var fileURL: URL!
    private var backend: FakeSecretBackend!
    private var store: KeychainTokenStore!

    private var sample: TokenBundle {
        TokenBundle(json: [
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
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        fileURL = directory.appendingPathComponent("jetski-standalone-oauth-token")
        backend = FakeSecretBackend()
        store = KeychainTokenStore(backend: backend, tokenFileURL: fileURL)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testWriteLiveWritesKeychainAndPrivateFile() async throws {
        try await store.writeLive(sample)

        let fromKeychain = try await store.readLive()
        XCTAssertEqual(fromKeychain?.source, .keychain)
        XCTAssertEqual(fromKeychain?.bundle, sample)

        let raw = try await backend.get(
            service: KeychainTokenStore.liveService,
            account: KeychainTokenStore.liveAccount
        )
        XCTAssertTrue(raw?.hasPrefix(TokenCodec.prefix) ?? false)

        let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
    }

    func testReadLiveFallsBackToFile() async throws {
        try await store.writeLive(sample)
        try await backend.delete(
            service: KeychainTokenStore.liveService,
            account: KeychainTokenStore.liveAccount
        )

        let fromFile = try await store.readLive()
        XCTAssertEqual(fromFile?.source, .file)
        XCTAssertEqual(fromFile?.bundle, sample)
    }

    func testProfileSaveListLoadRemove() async throws {
        let saved = try await store.save(sample)
        XCTAssertEqual(saved, "me@example.com")

        let listed = try await store.listProfiles()
        XCTAssertEqual(listed, ["me@example.com"])

        let loaded = try await store.loadProfile(email: "me@example.com")
        XCTAssertEqual(loaded, sample)

        try await store.remove(email: "me@example.com")

        let afterRemove = try await store.listProfiles()
        XCTAssertTrue(afterRemove.isEmpty)

        let missing = try await store.loadProfile(email: "me@example.com")
        XCTAssertNil(missing)
    }

    func testSaveRequiresEmail() async {
        let bundle = TokenBundle(json: ["token": ["access_token": "ya29.fake"]])

        do {
            _ = try await store.save(bundle)
            XCTFail("Expected save to reject a bundle without an email")
        } catch {
            XCTAssertEqual(error as? TokenStoreError, .missingEmail)
        }
    }

    func testCorruptProfileThrows() async throws {
        try await backend.set(
            service: KeychainTokenStore.profileService,
            account: "broken@example.com",
            value: "not-a-token"
        )

        do {
            _ = try await store.loadProfile(email: "broken@example.com")
            XCTFail("Expected corrupt profile to throw")
        } catch {
            XCTAssertEqual(error as? TokenCodecError, .malformed)
        }
    }
}

actor FakeSecretBackend: SecretBackend {
    private var values: [String: String] = [:]

    func get(service: String, account: String) async throws -> String? {
        values[key(service, account)]
    }

    func set(service: String, account: String, value: String) async throws {
        values[key(service, account)] = value
    }

    func delete(service: String, account: String) async throws {
        values.removeValue(forKey: key(service, account))
    }

    func accounts(service: String) async throws -> [String] {
        let prefix = service + "\u{0}"
        return values.keys
            .filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
            .sorted()
    }

    private func key(_ service: String, _ account: String) -> String {
        service + "\u{0}" + account
    }
}
