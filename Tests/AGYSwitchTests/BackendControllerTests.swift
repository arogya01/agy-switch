import Foundation
import XCTest
@testable import AGYSwitch

final class BackendControllerTests: XCTestCase {
    func testHubPIDsReadsOnlyValidHubFiles() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        try Data(#"{"pid":1234}"#.utf8)
            .write(to: directory.appendingPathComponent("hub_1234.json"))
        try Data(#"{"pid":"not-a-number"}"#.utf8)
            .write(to: directory.appendingPathComponent("hub_bad.json"))
        try Data(#"{"pid":9999}"#.utf8)
            .write(to: directory.appendingPathComponent("other.json"))

        let controller = BackendController(daemonDirectory: directory)
        XCTAssertEqual(controller.hubPIDs(), [1234])
    }

    func testHubPIDsReturnsEmptyWhenDirectoryIsMissing() {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)

        let controller = BackendController(daemonDirectory: missing)
        XCTAssertTrue(controller.hubPIDs().isEmpty)
    }
}
