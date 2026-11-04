import XCTest
@testable import AGYSwitch

final class PhaseTests: XCTestCase {
    func testLegalSwitchPath() {
        var phase = SwitchPhase.idle

        phase = reduce(phase, .beginSwitch)
        XCTAssertEqual(phase, .savingOutgoing)

        phase = reduce(phase, .outgoingSaved)
        XCTAssertEqual(phase, .installing)

        phase = reduce(phase, .installed)
        XCTAssertEqual(phase, .stoppingBackends)

        phase = reduce(phase, .backendsStopped)
        XCTAssertEqual(phase, .awaitingRestart)

        phase = reduce(phase, .restartObserved)
        XCTAssertEqual(phase, .verifying)

        phase = reduce(phase, .verified(email: "me@example.com"))
        XCTAssertEqual(phase, .succeeded(email: "me@example.com"))
    }

    func testFailureLandsInFailedFromEveryNonTerminalPhase() {
        let nonTerminal: [SwitchPhase] = [
            .idle,
            .savingOutgoing,
            .installing,
            .stoppingBackends,
            .awaitingRestart,
            .verifying,
        ]

        for phase in nonTerminal {
            XCTAssertEqual(
                reduce(phase, .failed(message: "boom")),
                .failed(message: "boom"),
                "failure from \(phase)"
            )
        }
    }

    func testFailureDoesNotReplaceTerminalPhase() {
        XCTAssertEqual(
            reduce(.succeeded(email: "me@example.com"), .failed(message: "late")),
            .succeeded(email: "me@example.com")
        )
        XCTAssertEqual(
            reduce(.failed(message: "first"), .failed(message: "second")),
            .failed(message: "first")
        )
    }

    func testIllegalEventsLeavePhaseUnchanged() {
        let skippedEvents: [SwitchEvent] = [
            .outgoingSaved,
            .installed,
            .backendsStopped,
            .restartObserved,
            .verified(email: "me@example.com"),
        ]

        for event in skippedEvents {
            XCTAssertEqual(reduce(.idle, event), .idle, "event \(event) from idle")
        }

        XCTAssertEqual(reduce(.savingOutgoing, .installed), .savingOutgoing)
        XCTAssertEqual(reduce(.installing, .backendsStopped), .installing)
        XCTAssertEqual(reduce(.awaitingRestart, .verified(email: "x")), .awaitingRestart)
        XCTAssertEqual(reduce(.succeeded(email: "x"), .beginSwitch), .succeeded(email: "x"))
    }

    func testResetLeavesOnlyTerminalOrIdleStates() {
        XCTAssertEqual(reduce(.failed(message: "x"), .reset), .idle)
        XCTAssertEqual(reduce(.succeeded(email: "x"), .reset), .idle)
        XCTAssertEqual(reduce(.idle, .reset), .idle)
        XCTAssertEqual(reduce(.installing, .reset), .installing)
    }
}
