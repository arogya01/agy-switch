import XCTest
@testable import AGYSwitch

final class LabelTests: XCTestCase {
    private var suite: String!
    private var defaults: UserDefaults!
    private var labels: ProfileLabels!

    private let antigravity = AntigravityProvider.descriptor.labelKeyPrefix
    private let chatgpt = ChatGPTProvider.descriptor.labelKeyPrefix

    override func setUp() {
        suite = "agyswitch.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        labels = ProfileLabels(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    func testLabelStoredBeforeMultiProviderIsStillReadForAntigravity() {
        defaults.set("Work", forKey: "agySwitch.label.me@example.com")

        XCTAssertEqual(labels.label(for: "me@example.com", prefix: antigravity), "Work")
    }

    func testLabelsAreNamespacedPerProvider() {
        labels.setLabel("Personal", for: "me@example.com", prefix: chatgpt)

        XCTAssertEqual(labels.label(for: "me@example.com", prefix: chatgpt), "Personal")
        XCTAssertNil(labels.label(for: "me@example.com", prefix: antigravity))

        labels.setLabel("Work", for: "me@example.com", prefix: antigravity)
        labels.remove(email: "me@example.com", prefix: chatgpt)

        XCTAssertNil(labels.label(for: "me@example.com", prefix: chatgpt))
        XCTAssertEqual(labels.label(for: "me@example.com", prefix: antigravity), "Work")
    }

    func testBlankLabelClearsTheStoredValue() {
        labels.setLabel("Work", for: "me@example.com", prefix: chatgpt)
        labels.setLabel("   ", for: "me@example.com", prefix: chatgpt)

        XCTAssertNil(labels.label(for: "me@example.com", prefix: chatgpt))
    }
}
