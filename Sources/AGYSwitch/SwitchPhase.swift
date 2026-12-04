import Foundation

enum SwitchStage: Int, CaseIterable, Equatable, Sendable {
    case savingOutgoing
    case installing
    case restarting
    case verifying

    func title(_ descriptor: ProviderDescriptor) -> String {
        switch self {
        case .savingOutgoing: "Saving the outgoing account"
        case .installing: "Installing the selected account"
        case .restarting: "Restarting \(descriptor.shortName)"
        case .verifying: "Verifying the live account"
        }
    }
}

/// One switch runs at a time across all providers, so a busy phase always names its provider.
enum SwitchPhase: Equatable, Sendable {
    case idle
    case running(ProviderID, SwitchStage)
    case succeeded(ProviderID, email: String)
    case failed(ProviderID, message: String)

    var provider: ProviderID? {
        switch self {
        case .idle: nil
        case .running(let id, _), .succeeded(let id, _), .failed(let id, _): id
        }
    }

    var stage: SwitchStage? {
        if case .running(_, let stage) = self { return stage }
        return nil
    }

    var isBusy: Bool { stage != nil }

    var isTerminal: Bool {
        switch self {
        case .succeeded, .failed: true
        case .idle, .running: false
        }
    }

    var isFailure: Bool {
        if case .failed = self { return true }
        return false
    }

    func statusText(_ descriptor: ProviderDescriptor) -> String {
        switch self {
        case .idle:
            "Ready."
        case .running(_, let stage):
            stage.title(descriptor) + "…"
        case .succeeded(_, let email):
            "Now on \(email)."
        case .failed(_, let message):
            "Failed: \(message)"
        }
    }
}

enum SwitchEvent: Equatable, Sendable {
    case beginSwitch(ProviderID)
    case outgoingSaved
    case installed
    case restarted
    case verified(email: String)
    case failed(message: String)
    case reset
}

func reduce(_ phase: SwitchPhase, _ event: SwitchEvent) -> SwitchPhase {
    func advance(from: SwitchStage, to next: SwitchStage) -> SwitchPhase {
        guard case .running(let id, from) = phase else { return phase }
        return .running(id, next)
    }

    switch event {
    case .failed(let message):
        guard case .running(let id, _) = phase else { return phase }
        return .failed(id, message: message)

    case .reset:
        return phase.isTerminal ? .idle : phase

    case .beginSwitch(let id):
        return phase == .idle ? .running(id, .savingOutgoing) : phase

    case .outgoingSaved:
        return advance(from: .savingOutgoing, to: .installing)

    case .installed:
        return advance(from: .installing, to: .restarting)

    case .restarted:
        return advance(from: .restarting, to: .verifying)

    case .verified(let email):
        guard case .running(let id, .verifying) = phase else { return phase }
        return .succeeded(id, email: email)
    }
}
