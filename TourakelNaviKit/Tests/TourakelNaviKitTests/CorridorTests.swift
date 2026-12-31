import XCTest
@testable import TourakelNaviKit

final class CorridorTests: XCTestCase {
    private let square: [[Double]] = [[6, 43], [7, 43], [7, 44], [6, 44], [6, 43]]

    func testInsideSquare() { XCTAssertTrue(Corridor(ring: square).contains(lat: 43.847, lon: 6.513)) }
    func testOutsideSquare() { XCTAssertFalse(Corridor(ring: square).contains(lat: 51.31, lon: 9.48)) }
    func testJustOutsideEast() { XCTAssertFalse(Corridor(ring: square).contains(lat: 43.5, lon: 7.0001)) }

    func testHoleIsOutside() {
        let hole: [[Double]] = [[6.4, 43.4], [6.6, 43.4], [6.6, 43.6], [6.4, 43.6], [6.4, 43.4]]
        let c = Corridor(ring: square, holes: [hole])
        XCTAssertFalse(c.contains(lat: 43.5, lon: 6.5))
        XCTAssertTrue(c.contains(lat: 43.2, lon: 6.2))
    }

    func testDegenerateRingIsOutside() {
        XCTAssertFalse(Corridor(ring: []).contains(lat: 43.5, lon: 6.5))
        XCTAssertFalse(Corridor(ring: [[6, 43], [7, 43], [6, 43]]).contains(lat: 43.1, lon: 6.5))
    }
}
