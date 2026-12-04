import Foundation
@testable import AGYSwitch

actor FakeSecretBackend: SecretBackend {
    private var values: [String: String] = [:]

    func get(service: String, account: String) async throws -> String? {
        values[key(service, account)]
    }

    func set(service: String, account: String, value: String) async throws {
        values[key(service, account)] = value
    }

    func delete(service: String, account: String) async throws {
        values.removeValue(forKey: key(service, account))
    }

    func accounts(service: String) async throws -> [String] {
        let prefix = service + "\u{0}"
        return values.keys
            .filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
            .sorted()
    }

    private func key(_ service: String, _ account: String) -> String {
        service + "\u{0}" + account
    }
}

func makeTempDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

func posixPermissions(_ url: URL) throws -> Int? {
    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
    return (attributes[.posixPermissions] as? NSNumber)?.intValue
}

func unsignedJWT(claims: [String: Any]) throws -> String {
    func segment(_ object: [String: Any]) throws -> String {
        try JSONSerialization.data(withJSONObject: object).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
    return try segment(["alg": "none", "typ": "JWT"]) + "." + segment(claims) + ".sig"
}
