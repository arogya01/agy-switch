import Foundation

/// Raw credential JSON kept whole so keys we do not know about survive a round trip,
/// plus the fields each provider parsed out of it.
struct Credential: @unchecked Sendable, Equatable {
    let json: [String: Any]
    let email: String?
    let expiry: Date?
    let detail: String?

    init(json: [String: Any], email: String? = nil, expiry: Date? = nil, detail: String? = nil) {
        self.json = json
        self.email = email
        self.expiry = expiry
        self.detail = detail
    }

    static func == (lhs: Credential, rhs: Credential) -> Bool {
        NSDictionary(dictionary: lhs.json).isEqual(to: rhs.json)
    }
}

typealias CredentialParser = @Sendable ([String: Any]) -> Credential

enum TokenStoreError: Error, LocalizedError, Equatable {
    case missingEmail
    case fileWriteFailed

    var errorDescription: String? {
        switch self {
        case .missingEmail:
            "The live credential has no email address, so it cannot be saved."
        case .fileWriteFailed:
            "The credential file could not be written."
        }
    }
}
