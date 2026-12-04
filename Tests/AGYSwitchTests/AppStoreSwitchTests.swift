import Foundation
import XCTest
@testable import AGYSwitch

actor Gate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}

actor FakeProvider: AccountProvider {
    nonisolated let id: ProviderID
    nonisolated let descriptor: ProviderDescriptor

    private var live: Credential?
    private var vault: [String: Credential]
    private let restartResult: Bool
    private let installTakesEffect: Bool
    private let restartGate: Gate?
    private(set) var calls: [String] = []

    init(
        id: ProviderID = .antigravity,
        live: String?,
        saved: [String],
        restartResult: Bool = true,
        installTakesEffect: Bool = true,
        restartGate: Gate? = nil
    ) {
        self.id = id
        self.descriptor = ProviderDescriptor(
            name: "Fake",
            shortName: "Fake",
            glyph: "atom",
            accent: .blue,
            confirmMessage: "",
            removeMessage: { _ in "" },
            addInstructions: [],
            signedOutHint: "",
            restartRateLimit: nil,
            openActions: [],
            labelKeyPrefix: "fake.label."
        )
        self.live = live.map { Self.credential($0) }
        self.vault = Dictionary(uniqueKeysWithValues: saved.map { ($0, Self.credential($0, token: "saved")) })
        self.restartResult = restartResult
        self.installTakesEffect = installTakesEffect
        self.restartGate = restartGate
    }

    static func credential(_ email: String, token: String = "live") -> Credential {
        Credential(json: ["email": email, "token": token], email: email)
    }

    var effects: [String] { calls.filter { !$0.hasPrefix("read") && !$0.hasPrefix("list") } }
    func savedCredential(_ email: String) -> Credential? { vault[email] }

    func rotateLiveToken(to token: String) {
        guard let email = live?.email else { return }
        live = Self.credential(email, token: token)
    }

    func readLive() async throws -> Credential? {
        calls.append("readLive")
        return live
    }

    func listProfiles() async throws -> [String] {
        calls.append("listProfiles")
        return vault.keys.sorted()
    }

    func save(_ credential: Credential) async throws -> String {
        guard let email = credential.email else { throw TokenStoreError.missingEmail }
        calls.append("save:\(email)")
        vault[email] = credential
        return email
    }

    func remove(email: String) async throws {
        calls.append("remove:\(email)")
        vault.removeValue(forKey: email)
    }

    func loadProfile(email: String) async throws -> Credential? {
        calls.append("load:\(email)")
        return vault[email]
    }

    func install(_ credential: Credential) async throws {
        calls.append("install:\(credential.email ?? "?")")
        if installTakesEffect { live = credential }
    }

    func restart() async -> Bool {
        calls.append("restart")
        await restartGate?.wait()
        return restartResult
    }

    func prepareForNewSignIn() async throws {
        calls.append("prepare")
        live = nil
    }
}

@MainActor
final class AppStoreSwitchTests: XCTestCase {
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suite = "agyswitch.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private func makeStore(_ providers: FakeProvider...) async -> AppStore {
        let store = AppStore(registry: ProviderRegistry(providers), defaults: defaults)
        store.acknowledgeCompliance()
        await store.refresh()
        return store
    }

    func testSwitchSavesOutgoingThenInstallsThenRestartsThenVerifies() async throws {
        let provider = FakeProvider(live: "a@example.com", saved: ["a@example.com", "b@example.com"])
        let store = await makeStore(provider)
        await provider.rotateLiveToken(to: "rotated")

        await store.switchTo(.antigravity, email: "b@example.com")

        let effects = await provider.effects
        XCTAssertEqual(effects, ["save:a@example.com", "load:b@example.com", "install:b@example.com", "restart"])
        XCTAssertEqual(store.phase, .succeeded(.antigravity, email: "b@example.com"))
        XCTAssertEqual(store.state(.antigravity).live?.email, "b@example.com")

        let outgoing = await provider.savedCredential("a@example.com")
        XCTAssertEqual(outgoing, FakeProvider.credential("a@example.com", token: "rotated"))
    }

    func testVerificationMismatchFailsTheSwitch() async {
        let provider = FakeProvider(
            live: "a@example.com",
            saved: ["a@example.com", "b@example.com"],
            installTakesEffect: false
        )
        let store = await makeStore(provider)

        await store.switchTo(.antigravity, email: "b@example.com")

        guard case .failed(.antigravity, let message) = store.phase else {
            return XCTFail("Expected a failed phase, got \(store.phase)")
        }
        XCTAssertTrue(message.contains("b@example.com"))
        XCTAssertEqual(store.state(.antigravity).live?.email, "a@example.com")
        XCTAssertFalse(store.isBusy)
    }

    func testRestartThatDoesNotComeBackFailsTheSwitch() async {
        let provider = FakeProvider(
            live: "a@example.com",
            saved: ["a@example.com", "b@example.com"],
            restartResult: false
        )
        let store = await makeStore(provider)

        await store.switchTo(.antigravity, email: "b@example.com")

        XCTAssertTrue(store.phase.isFailure)
        XCTAssertFalse(store.isBusy)
    }

    func testSecondSwitchWhileBusyIsIgnored() async throws {
        let gate = Gate()
        let provider = FakeProvider(
            live: "a@example.com",
            saved: ["a@example.com", "b@example.com", "c@example.com"],
            restartGate: gate
        )
        let store = await makeStore(provider)

        let first = Task { await store.switchTo(.antigravity, email: "b@example.com") }
        for _ in 0..<200 where store.phase.stage != .restarting {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(store.phase, .running(.antigravity, .restarting))

        await store.switchTo(.antigravity, email: "c@example.com")
        XCTAssertEqual(store.phase, .running(.antigravity, .restarting))

        await gate.open()
        await first.value

        let effects = await provider.effects
        XCTAssertEqual(effects.filter { $0.hasPrefix("install:") }, ["install:b@example.com"])
        XCTAssertEqual(store.phase, .succeeded(.antigravity, email: "b@example.com"))
    }

    func testSwitchingToTheLiveAccountDoesNothing() async {
        let provider = FakeProvider(live: "a@example.com", saved: ["a@example.com"])
        let store = await makeStore(provider)

        await store.switchTo(.antigravity, email: "a@example.com")

        XCTAssertEqual(store.phase, .idle)
        let effects = await provider.effects
        XCTAssertTrue(effects.isEmpty)
    }

    func testSwitchesAreIndependentPerProvider() async {
        let antigravity = FakeProvider(id: .antigravity, live: "a@example.com", saved: ["a@example.com"])
        let chatgpt = FakeProvider(id: .chatgpt, live: "c1@example.com", saved: ["c1@example.com", "c2@example.com"])
        let store = await makeStore(antigravity, chatgpt)

        await store.switchTo(.chatgpt, email: "c2@example.com")

        XCTAssertEqual(store.phase, .succeeded(.chatgpt, email: "c2@example.com"))
        XCTAssertEqual(store.state(.chatgpt).live?.email, "c2@example.com")
        XCTAssertEqual(store.state(.antigravity).live?.email, "a@example.com")
        let untouched = await antigravity.effects
        XCTAssertTrue(untouched.isEmpty)
    }

    func testUnsavedLiveAccountShowsAsARowAndCanBeSaved() async {
        let provider = FakeProvider(live: "new@example.com", saved: ["old@example.com"])
        let store = await makeStore(provider)

        let row = store.state(.antigravity).profiles.first { $0.email == "new@example.com" }
        XCTAssertEqual(row?.isLive, true)
        XCTAssertEqual(row?.isSaved, false)
        XCTAssertEqual(store.totalAccounts, 1)

        await store.saveCurrent(.antigravity)

        let saved = store.state(.antigravity).profiles.first { $0.email == "new@example.com" }
        XCTAssertEqual(saved?.isSaved, true)
        XCTAssertEqual(store.totalAccounts, 2)
    }

    func testAddAccountPreparesThenWatchesAndCancels() async {
        let provider = FakeProvider(live: "a@example.com", saved: ["a@example.com"])
        let store = await makeStore(provider)

        await store.beginAddAccount(.antigravity)

        XCTAssertEqual(store.state(.antigravity).addState, .watching(previousEmail: nil))
        let effects = await provider.effects
        XCTAssertEqual(effects, ["prepare"])

        store.cancelAddAccount(.antigravity)
        XCTAssertEqual(store.state(.antigravity).addState, .idle)
    }

    func testRemoveDeletesTheSavedAccountAndItsLabel() async {
        let provider = FakeProvider(live: "a@example.com", saved: ["a@example.com", "b@example.com"])
        let store = await makeStore(provider)
        defaults.set("Work", forKey: "fake.label.b@example.com")
        await store.refresh()
        XCTAssertEqual(store.state(.antigravity).profiles.last?.label, "Work")

        await store.remove(.antigravity, email: "b@example.com")

        XCTAssertEqual(store.state(.antigravity).profiles.map(\.email), ["a@example.com"])
        XCTAssertNil(defaults.string(forKey: "fake.label.b@example.com"))
    }

    func testLiveProviderOpensByDefaultAfterTheFirstRefresh() async {
        let antigravity = FakeProvider(id: .antigravity, live: nil, saved: [])
        let chatgpt = FakeProvider(id: .chatgpt, live: "c@example.com", saved: ["c@example.com"])
        let store = await makeStore(antigravity, chatgpt)

        XCTAssertTrue(store.isOpen(.chatgpt))
        XCTAssertFalse(store.isOpen(.antigravity))

        store.setOpen(true, for: .antigravity)
        let reloaded = await makeStore(antigravity, chatgpt)
        XCTAssertTrue(reloaded.isOpen(.antigravity))
    }
}
