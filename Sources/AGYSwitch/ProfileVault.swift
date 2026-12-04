import Foundation

/// Saved accounts for one provider: one Keychain item per email under a provider service.
struct ProfileVault: Sendable {
    let backend: SecretBackend
    let service: String
    let parser: CredentialParser

    func list() async throws -> [String] {
        try await backend.accounts(service: service)
    }

    func save(_ credential: Credential) async throws -> String {
        guard let email = credential.email, !email.isEmpty else {
            throw TokenStoreError.missingEmail
        }
        try await backend.set(
            service: service,
            account: email,
            value: try TokenCodec.encode(credential)
        )
        return email
    }

    func load(email: String) async throws -> Credential? {
        guard let raw = try await backend.get(service: service, account: email) else {
            return nil
        }
        return try TokenCodec.decode(raw, parser: parser)
    }

    func remove(email: String) async throws {
        try await backend.delete(service: service, account: email)
    }
}
