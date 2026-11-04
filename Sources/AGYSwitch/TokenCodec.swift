import Foundation

enum TokenCodecError: Error, Equatable, LocalizedError {
    case malformed

    var errorDescription: String? {
        "The token data is not valid JSON."
    }
}

enum TokenCodec {
    static let prefix = "go-keyring-base64:"

    static func encode(_ bundle: TokenBundle) throws -> String {
        let data = try JSONSerialization.data(
            withJSONObject: bundle.json,
            options: [.withoutEscapingSlashes]
        )
        return prefix + data.base64EncodedString()
    }

    /// Accepts both the Keychain form and the plain-JSON fallback-file form.
    static func decode(_ raw: String) throws -> TokenBundle {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let jsonString: String

        if trimmed.hasPrefix(prefix) {
            let encoded = String(trimmed.dropFirst(prefix.count))
            guard let data = Data(base64Encoded: encoded, options: [.ignoreUnknownCharacters]),
                  let decoded = String(data: data, encoding: .utf8)
            else { throw TokenCodecError.malformed }
            jsonString = decoded
        } else {
            jsonString = trimmed
        }

        guard !jsonString.isEmpty,
              let data = jsonString.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dictionary = object as? [String: Any]
        else { throw TokenCodecError.malformed }

        return TokenBundle(json: dictionary)
    }

    static func fileData(_ bundle: TokenBundle) throws -> Data {
        try JSONSerialization.data(
            withJSONObject: bundle.json,
            options: [.withoutEscapingSlashes]
        )
    }

    static func decodeFileData(_ data: Data) throws -> TokenBundle {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let dictionary = object as? [String: Any]
        else { throw TokenCodecError.malformed }
        return TokenBundle(json: dictionary)
    }
}
