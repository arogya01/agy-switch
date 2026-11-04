import Foundation

/// Wraps the raw token JSON so keys we do not know about survive a round trip.
struct TokenBundle: @unchecked Sendable, Equatable {
    let json: [String: Any]

    init(json: [String: Any]) {
        self.json = json
    }

    private var tokenObject: [String: Any] {
        json["token"] as? [String: Any] ?? [:]
    }

    var accessToken: String? { tokenObject["access_token"] as? String }
    var refreshToken: String? { tokenObject["refresh_token"] as? String }
    var expiry: String? { tokenObject["expiry"] as? String }
    var authMethod: String? { json["auth_method"] as? String }
    var email: String? { json["id_token_email"] as? String }
    var writerID: String? { json["writer_id"] as? String }

    var expiryDate: Date? {
        guard let expiry, !expiry.isEmpty else { return nil }

        let fractional = DateFormatter()
        fractional.locale = Locale(identifier: "en_US_POSIX")
        fractional.timeZone = TimeZone(secondsFromGMT: 0)
        fractional.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSSSSXXXXX"
        if let date = fractional.date(from: expiry) { return date }

        let plain = DateFormatter()
        plain.locale = Locale(identifier: "en_US_POSIX")
        plain.timeZone = TimeZone(secondsFromGMT: 0)
        plain.dateFormat = "yyyy-MM-dd'T'HH:mm:ssXXXXX"
        if let date = plain.date(from: expiry) { return date }

        return ISO8601DateFormatter().date(from: expiry)
    }

    static func == (lhs: TokenBundle, rhs: TokenBundle) -> Bool {
        NSDictionary(dictionary: lhs.json).isEqual(to: rhs.json)
    }
}

struct Profile: Identifiable, Equatable, Sendable {
    let email: String
    var label: String?
    var isLive: Bool
    var expiry: Date?

    var id: String { email }

    var displayName: String {
        if let label, !label.isEmpty { return label }
        return email
    }
}

enum SwitchPhase: Equatable, Sendable {
    case idle
    case savingOutgoing
    case installing
    case stoppingBackends
    case awaitingRestart
    case verifying
    case succeeded(email: String)
    case failed(message: String)

    var isBusy: Bool {
        switch self {
        case .savingOutgoing, .installing, .stoppingBackends, .awaitingRestart, .verifying:
            true
        case .idle, .succeeded, .failed:
            false
        }
    }

    var isTerminal: Bool {
        switch self {
        case .succeeded, .failed:
            true
        default:
            false
        }
    }

    var isFailure: Bool {
        if case .failed = self { return true }
        return false
    }

    var statusText: String {
        switch self {
        case .idle:
            "Ready."
        case .savingOutgoing:
            "Saving the outgoing account…"
        case .installing:
            "Installing the selected account…"
        case .stoppingBackends:
            "Stopping Antigravity backends…"
        case .awaitingRestart:
            "Waiting for Antigravity to restart…"
        case .verifying:
            "Verifying the live account…"
        case .succeeded(let email):
            "Now on \(email)."
        case .failed(let message):
            "Failed: \(message)"
        }
    }
}

enum SwitchEvent: Equatable, Sendable {
    case beginSwitch
    case outgoingSaved
    case installed
    case backendsStopped
    case restartObserved
    case verified(email: String)
    case failed(message: String)
    case reset
}

func reduce(_ phase: SwitchPhase, _ event: SwitchEvent) -> SwitchPhase {
    switch event {
    case .failed(let message):
        return phase.isTerminal ? phase : .failed(message: message)

    case .reset:
        return phase.isTerminal ? .idle : phase

    case .beginSwitch:
        return phase == .idle ? .savingOutgoing : phase

    case .outgoingSaved:
        return phase == .savingOutgoing ? .installing : phase

    case .installed:
        return phase == .installing ? .stoppingBackends : phase

    case .backendsStopped:
        return phase == .stoppingBackends ? .awaitingRestart : phase

    case .restartObserved:
        return phase == .awaitingRestart ? .verifying : phase

    case .verified(let email):
        return phase == .verifying ? .succeeded(email: email) : phase
    }
}
