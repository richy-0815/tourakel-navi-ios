import XCTest
@testable import TourakelNaviKit

final class RouteChoiceTests: XCTestCase {
    func testSourcePackageOnlyInside() {
        XCTAssertEqual(RouteChoice.source(active: true, inside: true), .package)
        XCTAssertEqual(RouteChoice.source(active: true, inside: false), .server)
        XCTAssertEqual(RouteChoice.source(active: false, inside: true), .server)
    }

    func testMessages() {
        XCTAssertEqual(RouteChoice.failureMessage(hasPackage: false, navigating: true), RouteChoice.msgNoServer)
        XCTAssertEqual(RouteChoice.failureMessage(hasPackage: true, navigating: true), RouteChoice.msgOutside)
        XCTAssertEqual(RouteChoice.failureMessage(hasPackage: true, navigating: false), RouteChoice.msgOutsideStart)
        XCTAssertEqual(RouteChoice.msgOutside, "Außerhalb des Reisegebiets – folge der Route zurück")
        XCTAssertEqual(RouteChoice.msgOutsideStart, "Außerhalb des Reisegebiets und ohne Netz – hier ist keine Route möglich")
        XCTAssertEqual(RouteChoice.msgNoRoute, "Keine Route im Reisegebiet gefunden – die bisherige Route bleibt")
        XCTAssertEqual(RouteChoice.msgNoServer, "Server nicht erreichbar – ohne Reisepaket geht offline keine neue Route")
    }
}
