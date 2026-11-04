import XCTest
@testable import AGYSwitch

final class SecretBackendTests: XCTestCase {
    func testParseAccountsFromDumpKeepsOnlyTheRequestedService() {
        let dump = """
        keychain: "/Users/me/Library/Keychains/login.keychain-db"
        version: 512
        class: "genp"
        attributes:
            0x00000007 <blob>="gemini-profile"
            0x00000008 <blob>=<NULL>
            "acct"<blob>="work@example.com"
            "svce"<blob>="gemini-profile"
        keychain: "/Users/me/Library/Keychains/login.keychain-db"
        version: 512
        class: "genp"
        attributes:
            0x00000007 <blob>="gemini"
            "acct"<blob>="antigravity"
            "svce"<blob>="gemini"
        keychain: "/Users/me/Library/Keychains/login.keychain-db"
        version: 512
        class: "genp"
        attributes:
            0x00000007 <blob>="gemini-profile"
            "acct"<blob>="me@example.com"
            "svce"<blob>="gemini-profile"
        """

        XCTAssertEqual(
            SecurityCLI.parseAccounts(from: dump, service: "gemini-profile"),
            ["me@example.com", "work@example.com"]
        )
    }

    func testParseAccountsDeduplicates() {
        let dump = """
        keychain: "a"
        attributes:
            "acct"<blob>="me@example.com"
            "svce"<blob>="gemini-profile"
        keychain: "b"
        attributes:
            "acct"<blob>="me@example.com"
            "svce"<blob>="gemini-profile"
        """

        XCTAssertEqual(
            SecurityCLI.parseAccounts(from: dump, service: "gemini-profile"),
            ["me@example.com"]
        )
    }
}
