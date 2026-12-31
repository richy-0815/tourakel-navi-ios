import XCTest
@testable import TourakelNaviKit

final class LegModesTests: XCTestCase {
    private typealias L = LegModes.Leg
    private let a = L(mode: "noway", prefer: nil), b = L(mode: "noway", prefer: nil), c = L(mode: "fast", prefer: nil)

    func testGroupsConsecutiveModes() {
        let lm = LegModes(); lm.set([a, b, c])
        let g = lm.groups(["A", "B", "C"], avoidDefault: false)
        XCTAssertEqual(g.map(\.0.avoid), [true, false])
        XCTAssertEqual(g.map(\.1), [["A", "B"], ["C"]])
    }

    func testRerouteKeepsFollowingModesByOrder() {
        let lm = LegModes(); lm.set([a, b, c])
        XCTAssertEqual(lm.groups(["B'", "C'"], avoidDefault: false).map(\.0.avoid), [true, false])
    }

    func testUnknownOrUnsetUsesDefault() {
        let lm = LegModes(); lm.set([L(mode: nil, prefer: nil)])
        let g = lm.groups(["A", "X"], avoidDefault: true)
        XCTAssertEqual(g.count, 1); XCTAssertTrue(g[0].0.avoid); XCTAssertFalse(g[0].0.short)
    }

    func testOnlyShortSplitsByPrefer() {
        let lm = LegModes()
        lm.set([L(mode: "noway", prefer: "eco"), L(mode: "noway", prefer: "short"), L(mode: "noway", prefer: "fast")])
        let g = lm.groups([1, 2, 3], avoidDefault: false)
        XCTAssertEqual(g.map(\.0), [LegSetting(avoid: true), LegSetting(avoid: true, short: true), LegSetting(avoid: true)])
    }

    func testPreferFallback() {
        XCTAssertEqual(LegSetting.prefer("quatsch"), "std")
        XCTAssertEqual(LegSetting.prefer(nil), "std")
        XCTAssertEqual(LegSetting.prefer("eco"), "eco")
    }

    func testTripLegsLikeServer() {
        let p = [TripLegs.Point(halt: true, prefer: nil), .init(halt: false, prefer: "eco"), .init(halt: true, prefer: "short"),
                 .init(halt: false, prefer: nil), .init(halt: true, prefer: nil)]
        XCTAssertEqual(Array(TripLegs.prefers(p, trip: "fast").dropFirst()), ["short", "short", "fast", "fast"])
        XCTAssertEqual(Array(TripLegs.prefers(p, trip: nil).dropFirst()), ["short", "short", "std", "std"])
    }

    func testPreferLine() {
        XCTAssertNil(LegSetting.preferLine([("A", nil), ("B", "std")]))
        XCTAssertEqual(LegSetting.preferLine([("A", "short"), ("B", "short")]), "Route bevorzugt: Kürzeste (aus der Reise)")
        XCTAssertEqual(LegSetting.preferLine([("A", nil), ("B", "eco")]), "Route bevorzugt: bis B Spritsparend")
    }
}
