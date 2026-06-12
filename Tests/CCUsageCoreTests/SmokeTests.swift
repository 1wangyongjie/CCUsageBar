import XCTest
@testable import CCUsageCore

final class SmokeTests: XCTestCase {
    func testVersion() {
        XCTAssertEqual(CCUsageCore.version, "1.0")
    }
}
