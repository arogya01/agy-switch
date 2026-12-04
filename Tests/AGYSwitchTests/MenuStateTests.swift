import XCTest
@testable import AGYSwitch

final class MenuStateTests: XCTestCase {
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() {
        suite = "agyswitch.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    func testMostRecentlyChangedProviderOpensByDefault() {
        let memory = SectionMemory(defaults: defaults)
        let start = Date(timeIntervalSince1970: 1_000)
        memory.recordLive(email: "a@example.com", for: .antigravity, now: start)
        memory.recordLive(email: "b@example.com", for: .chatgpt, now: start.addingTimeInterval(60))

        XCTAssertEqual(memory.defaultOpen(among: ProviderID.allCases), .chatgpt)
    }

    func testRecordingTheSameLiveEmailDoesNotBumpItsDate() {
        let memory = SectionMemory(defaults: defaults)
        let start = Date(timeIntervalSince1970: 1_000)
        memory.recordLive(email: "a@example.com", for: .antigravity, now: start)
        memory.recordLive(email: "b@example.com", for: .chatgpt, now: start.addingTimeInterval(60))
        memory.recordLive(email: "a@example.com", for: .antigravity, now: start.addingTimeInterval(120))

        XCTAssertEqual(memory.defaultOpen(among: ProviderID.allCases), .chatgpt)
    }

    func testFirstProviderOpensWhenNothingWasRecordedOrTimesTie() {
        let memory = SectionMemory(defaults: defaults)
        XCTAssertEqual(memory.defaultOpen(among: ProviderID.allCases), .antigravity)

        let moment = Date(timeIntervalSince1970: 1_000)
        memory.recordLive(email: "a@example.com", for: .antigravity, now: moment)
        memory.recordLive(email: "b@example.com", for: .chatgpt, now: moment)
        XCTAssertEqual(memory.defaultOpen(among: ProviderID.allCases), .antigravity)
    }

    func testOpenStateIsRemembered() {
        let memory = SectionMemory(defaults: defaults)
        XCTAssertNil(memory.storedOpen(.chatgpt))

        memory.setOpen(false, for: .chatgpt)
        XCTAssertEqual(SectionMemory(defaults: defaults).storedOpen(.chatgpt), false)
    }

    func testRateTrackerWarnsOnlyPastTheLimit() {
        var tracker = SwitchRateTracker()
        let limit = AntigravityProvider.descriptor.restartRateLimit
        let start = Date(timeIntervalSince1970: 1_000)

        XCTAssertNotNil(limit)
        for offset in 0..<3 {
            XCTAssertNil(tracker.record(at: start.addingTimeInterval(Double(offset)), limit: limit))
        }
        XCTAssertNotNil(tracker.record(at: start.addingTimeInterval(3), limit: limit))
        XCTAssertNil(tracker.record(at: start.addingTimeInterval(300), limit: limit))
        var unlimited = SwitchRateTracker()
        XCTAssertNil(unlimited.record(at: start, limit: nil))
    }

    func testStatusJSONHasOneEntryPerProviderWithSortedKeysAndNoTokens() {
        let text = StatusReporter.render([
            .antigravity: .init(live: "me@example.com", profiles: ["work@example.com", "me@example.com"]),
            .chatgpt: .init(live: nil, profiles: []),
        ])

        XCTAssertEqual(
            text,
            #"{"antigravity":{"live":"me@example.com","profiles":["me@example.com","work@example.com"]},"chatgpt":{"live":null,"profiles":[]}}"#
        )
    }

    func testLiveRegistryCoversEveryProvider() {
        XCTAssertEqual(ProviderRegistry.live.ids, ProviderID.allCases)
        for id in ProviderID.allCases {
            XCTAssertEqual(ProviderRegistry.live[id].id, id)
            XCTAssertFalse(ProviderRegistry.live[id].descriptor.openActions.isEmpty)
        }
    }
}
