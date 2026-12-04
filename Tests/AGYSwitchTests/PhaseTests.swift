import XCTest
@testable import AGYSwitch

final class PhaseTests: XCTestCase {
    private let id = ProviderID.chatgpt

    func testLegalSwitchPath() {
        var phase = SwitchPhase.idle

        phase = reduce(phase, .beginSwitch(id))
        XCTAssertEqual(phase, .running(id, .savingOutgoing))

        phase = reduce(phase, .outgoingSaved)
        XCTAssertEqual(phase, .running(id, .installing))

        phase = reduce(phase, .installed)
        XCTAssertEqual(phase, .running(id, .restarting))

        phase = reduce(phase, .restarted)
        XCTAssertEqual(phase, .running(id, .verifying))

        phase = reduce(phase, .verified(email: "me@example.com"))
        XCTAssertEqual(phase, .succeeded(id, email: "me@example.com"))
    }

    func testFailureLandsInFailedFromEveryRunningStage() {
        for stage in SwitchStage.allCases {
            XCTAssertEqual(
                reduce(.running(id, stage), .failed(message: "boom")),
                .failed(id, message: "boom"),
                "failure from \(stage)"
            )
        }
    }

    func testFailureOnlyAppliesWhileRunning() {
        XCTAssertEqual(reduce(.idle, .failed(message: "stray")), .idle)
        XCTAssertEqual(
            reduce(.succeeded(id, email: "me@example.com"), .failed(message: "late")),
            .succeeded(id, email: "me@example.com")
        )
        XCTAssertEqual(
            reduce(.failed(id, message: "first"), .failed(message: "second")),
            .failed(id, message: "first")
        )
    }

    func testIllegalEventsLeavePhaseUnchanged() {
        let skippedEvents: [SwitchEvent] = [
            .outgoingSaved,
            .installed,
            .restarted,
            .verified(email: "me@example.com"),
        ]

        for event in skippedEvents {
            XCTAssertEqual(reduce(.idle, event), .idle, "event \(event) from idle")
        }

        XCTAssertEqual(reduce(.running(id, .savingOutgoing), .installed), .running(id, .savingOutgoing))
        XCTAssertEqual(reduce(.running(id, .installing), .restarted), .running(id, .installing))
        XCTAssertEqual(
            reduce(.running(id, .restarting), .verified(email: "x")),
            .running(id, .restarting)
        )
        XCTAssertEqual(
            reduce(.succeeded(id, email: "x"), .beginSwitch(.antigravity)),
            .succeeded(id, email: "x")
        )
        XCTAssertEqual(
            reduce(.running(id, .verifying), .beginSwitch(.antigravity)),
            .running(id, .verifying)
        )
    }

    func testResetLeavesOnlyTerminalOrIdleStates() {
        XCTAssertEqual(reduce(.failed(id, message: "x"), .reset), .idle)
        XCTAssertEqual(reduce(.succeeded(id, email: "x"), .reset), .idle)
        XCTAssertEqual(reduce(.idle, .reset), .idle)
        XCTAssertEqual(reduce(.running(id, .installing), .reset), .running(id, .installing))
    }

    func testBusyPhaseAlwaysNamesItsProvider() {
        XCTAssertEqual(SwitchPhase.running(.antigravity, .verifying).provider, .antigravity)
        XCTAssertTrue(SwitchPhase.running(.antigravity, .verifying).isBusy)
        XCTAssertNil(SwitchPhase.idle.provider)
        XCTAssertFalse(SwitchPhase.succeeded(.chatgpt, email: "x").isBusy)
    }

    func testStatusTextUsesTheProviderName() {
        let text = SwitchPhase.running(.chatgpt, .restarting).statusText(ChatGPTProvider.descriptor)
        XCTAssertEqual(text, "Restarting ChatGPT…")
        XCTAssertEqual(
            SwitchPhase.failed(.antigravity, message: "boom").statusText(AntigravityProvider.descriptor),
            "Failed: boom"
        )
    }
}
