import Foundation

struct Profile: Identifiable, Equatable, Sendable {
    let email: String
    var label: String?
    var isLive: Bool
    var isSaved: Bool
    var expiry: Date?
    var detail: String?

    var id: String { email }

    var displayName: String {
        if let label, !label.isEmpty { return label }
        return email
    }
}

enum AddAccountState: Equatable, Sendable {
    case idle
    case preparing
    case watching(previousEmail: String?)
    case detected(email: String)
}

struct ProviderState: Equatable, Sendable {
    var live: Profile?
    var profiles: [Profile] = []
    var addState: AddAccountState = .idle
    var notice: String?
    var rateWarning: String?

    var savedCount: Int { profiles.filter(\.isSaved).count }
}
