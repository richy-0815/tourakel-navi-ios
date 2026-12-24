import XCTest
@testable import RigNaviKit

final class ServerAddressTests: XCTestCase {
    func testAddsHttpsAndTrims() {
        XCTAssertEqual(ServerAddress.normalize(" rig.example.org/ "), "https://rig.example.org")
        XCTAssertEqual(ServerAddress.normalize("https://Rig.example.org:8443/rig/"), "https://rig.example.org:8443/rig")
    }

    func testEmptyMeansNoServer() { XCTAssertEqual(ServerAddress.normalize("  "), "") }

    func testRejectsUnsafeOrBroken() {
        for s in ["http://rig.example.org", "ftp://rig.example.org", "https://", "https://a:b@rig.example.org",
                  "https://rig.example.org/?x=1", "https://rig.example.org/#x", "zwei worte"] {
            XCTAssertNil(ServerAddress.normalize(s), s)
        }
    }

    func testLabel() {
        XCTAssertEqual(ServerAddress.label("https://rig.example.org"), "rig.example.org")
        XCTAssertEqual(ServerAddress.label(""), "dein RigAnalyzer")
    }
}
