import XCTest
@testable import AGYSwitch

final class CodecTests: XCTestCase {
    private var bundle: TokenBundle {
        TokenBundle(json: [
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
        let encoded = try TokenCodec.encode(bundle)
        XCTAssertTrue(encoded.hasPrefix(TokenCodec.prefix))

        let base64 = String(encoded.dropFirst(TokenCodec.prefix.count))
        let data = try XCTUnwrap(Data(base64Encoded: base64))
        let json = try XCTUnwrap(String(data: data, encoding: .utf8))

        XCTAssertTrue(json.hasPrefix("{"))
        XCTAssertTrue(json.contains("\"access_token\":\"ya29.fake\""))
        XCTAssertFalse(json.contains(" "))
        XCTAssertFalse(json.contains("\\/"))
    }

    func testRoundTripPreservesUnknownKeys() throws {
        let decoded = try TokenCodec.decode(try TokenCodec.encode(bundle))

        XCTAssertEqual(decoded, bundle)
        XCTAssertEqual(decoded.email, "me@example.com")
        XCTAssertEqual(decoded.accessToken, "ya29.fake")
        XCTAssertEqual(decoded.refreshToken, "1//fake-refresh")
        XCTAssertEqual(decoded.writerID, "writer-123")
        XCTAssertEqual(decoded.authMethod, "consumer")
        XCTAssertNotNil(decoded.json["future_flag"])
        XCTAssertNotNil(decoded.expiryDate)
    }

    func testDecodeAcceptsPlainJSONFileFormat() throws {
        let plain = #"{"id_token_email":"file@example.com","token":{"access_token":"ya29.file"}}"#
        let decoded = try TokenCodec.decode(plain)

        XCTAssertEqual(decoded.email, "file@example.com")
        XCTAssertEqual(decoded.accessToken, "ya29.file")
    }

    func testDecodeFileDataAcceptsPlainJSON() throws {
        let data = Data(#"{"id_token_email":"file@example.com"}"#.utf8)
        XCTAssertEqual(try TokenCodec.decodeFileData(data).email, "file@example.com")
    }

    func testMalformedInputThrows() {
        XCTAssertThrowsError(try TokenCodec.decode(""))
        XCTAssertThrowsError(try TokenCodec.decode("not json"))
        XCTAssertThrowsError(try TokenCodec.decode("[]"))
        XCTAssertThrowsError(try TokenCodec.decode(TokenCodec.prefix + "not-base64!!!"))

        let arrayPayload = TokenCodec.prefix + Data("[]".utf8).base64EncodedString()
        XCTAssertThrowsError(try TokenCodec.decode(arrayPayload))

        let invalidData = Data("[]".utf8)
        XCTAssertThrowsError(try TokenCodec.decodeFileData(invalidData))
    }
}
