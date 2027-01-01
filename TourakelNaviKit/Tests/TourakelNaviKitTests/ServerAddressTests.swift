import XCTest
@testable import TourakelNaviKit

final class ServerAddressTests: XCTestCase {
    func testAddsHttpsAndTrims() {
        XCTAssertEqual(ServerAddress.normalize(" tourakel.example.org/ "), "https://tourakel.example.org")
        XCTAssertEqual(ServerAddress.normalize("https://tourakel.example.org:8443/navi/"), "https://tourakel.example.org:8443/navi")
    }

    func testEmptyMeansNoServer() { XCTAssertEqual(ServerAddress.normalize("  "), "") }

    func testRejectsUnsafeOrBroken() {
        for s in ["http://tourakel.example.org", "ftp://tourakel.example.org", "https://", "https://a:b@tourakel.example.org",
                  "https://tourakel.example.org/?x=1", "https://tourakel.example.org/#x", "zwei worte"] {
            XCTAssertNil(ServerAddress.normalize(s), s)
        }
    }

    func testLabel() {
        XCTAssertEqual(ServerAddress.label("https://tourakel.example.org"), "tourakel.example.org")
        XCTAssertEqual(ServerAddress.label(""), "dein Tourakel-Server")
    }

    func testMigrateOnlyOldDefault() {
        let old = "https://alt.example.org", new = "https://neu.example.org"
        XCTAssertEqual(ServerAddress.migrate(old, old: old, new: new), new)
        XCTAssertEqual(ServerAddress.migrate("https://ALT.example.org/", old: old, new: new), new)
        for own in ["", "https://tourakel.example.org", old + "/navi", old + ":8443", "https://x.alt.example.org", new] {
            XCTAssertEqual(ServerAddress.migrate(own, old: old, new: new), own)
        }
        XCTAssertEqual(ServerAddress.migrate(old, old: "", new: new), old)
        XCTAssertEqual(ServerAddress.migrate(old, old: old, new: ""), old)
    }

    func testMigrateEveryFormerDefault() {
        let old = "https://alt.example.org https://uralt.example.org", new = "https://neu.example.org"
        XCTAssertEqual(ServerAddress.migrate("https://alt.example.org", old: old, new: new), new)
        XCTAssertEqual(ServerAddress.migrate("https://uralt.example.org/", old: old, new: new), new)
        for own in ["", "https://tourakel.example.org", new] { XCTAssertEqual(ServerAddress.migrate(own, old: old + " ", new: new), own) }
    }
}
