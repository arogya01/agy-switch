import XCTest
@testable import AGYSwitch

final class CodecTests: XCTestCase {
    private let parse = AntigravityCredentials.parse

    private var credential: Credential {
        parse([
            "token": [
                "access_token": "ya29.fake",
                "token_type": "Bearer",
                "refresh_token": "1//fake-refresh",
                "expiry": "2026-11-04T15:15:50.218053+05:30",
                "expires_in": 3599,
            ],
            "auth_method": "consumer",
            "id_token_email": "me@example.com",
            "writer_id": "writer-123",
            "future_flag": ["nested": true, "count": 2],
        ])
    }

    func testEncodeUsesPrefixAndCompactJSON() throws {
        let encoded = try TokenCodec.encode(credential)
        XCTAssertTrue(encoded.hasPrefix(TokenCodec.prefix))

        let base64 = String(encoded.dropFirst(TokenCodec.prefix.count))
        let data = try XCTUnwrap(Data(base64Encoded: base64))
        let json = try XCTUnwrap(String(data: data, encoding: .utf8))

        XCTAssertTrue(json.hasPrefix("{"))
        XCTAssertTrue(json.contains("\"access_token\":\"ya29.fake\""))
        XCTAssertFalse(json.contains(" "))
        XCTAssertFalse(json.contains("\\/"))
    }

    func testRoundTripPreservesUnknownKeysAndParsesAntigravityFields() throws {
        let decoded = try TokenCodec.decode(try TokenCodec.encode(credential), parser: parse)

        XCTAssertEqual(decoded, credential)
        XCTAssertEqual(decoded.email, "me@example.com")
        XCTAssertNotNil(decoded.json["future_flag"])
        XCTAssertNil(decoded.detail)

        let expiry = try XCTUnwrap(decoded.expiry)
        XCTAssertEqual(expiry.timeIntervalSince1970, 1_793_785_550.218, accuracy: 0.01)
    }

    func testDecodeAcceptsPlainJSONFileFormat() throws {
        let plain = #"{"id_token_email":"file@example.com","token":{"access_token":"ya29.file"}}"#
        XCTAssertEqual(try TokenCodec.decode(plain, parser: parse).email, "file@example.com")
    }

    func testDecodeFileDataAcceptsPlainJSON() throws {
        let data = Data(#"{"id_token_email":"file@example.com"}"#.utf8)
        XCTAssertEqual(try TokenCodec.decodeFileData(data, parser: parse).email, "file@example.com")
    }

    func testExpiryWithoutFractionalSecondsParses() {
        let plain = parse(["token": ["expiry": "2026-11-04T09:45:50Z"], "id_token_email": "a@b.c"])
        XCTAssertEqual(plain.expiry?.timeIntervalSince1970, 1_793_785_550)
    }

    func testMalformedInputThrows() {
        XCTAssertThrowsError(try TokenCodec.decode("", parser: parse))
        XCTAssertThrowsError(try TokenCodec.decode("not json", parser: parse))
        XCTAssertThrowsError(try TokenCodec.decode("[]", parser: parse))
        XCTAssertThrowsError(try TokenCodec.decode(TokenCodec.prefix + "not-base64!!!", parser: parse))

        let arrayPayload = TokenCodec.prefix + Data("[]".utf8).base64EncodedString()
        XCTAssertThrowsError(try TokenCodec.decode(arrayPayload, parser: parse))

        XCTAssertThrowsError(try TokenCodec.decodeFileData(Data("[]".utf8), parser: parse))
    }
}
