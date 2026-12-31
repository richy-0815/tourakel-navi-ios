import XCTest
@testable import TourakelNaviKit

final class CountryRulesTests: XCTestCase {
    private static func asset(_ name: String) throws -> Data {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: root.appendingPathComponent("TourakelNavi/TourakelNavi/\(name)"))
    }

    private func ctx(_ month: Int, _ day: Int, heavy: Bool = false, trailer: Bool = false) -> RuleContext {
        let cal = Calendar(identifier: .gregorian)
        return RuleContext(heavy: heavy, trailer: trailer, date: cal.date(from: DateComponents(year: 2027, month: month, day: day))!)
    }

    func testCountries() throws {
        let c = try Countries(data: Self.asset("countries.json"))
        XCTAssertEqual(c.at(lat: 52.52, lon: 13.40), "DE")
        XCTAssertEqual(c.at(lat: 43.8466, lon: 6.5131), "FR")
        XCTAssertEqual(c.at(lat: 46.948, lon: 7.447), "CH")
        XCTAssertEqual(c.at(lat: 45.46, lon: 9.19), "IT")
        XCTAssertNil(c.at(lat: 42.5, lon: 5.0))
    }

    func testTrackerNeedsTwoReadings() {
        var t = CountryTracker()
        XCTAssertEqual(t.update("DE"), "DE")
        XCTAssertEqual(t.update("FR"), "DE")
        XCTAssertEqual(t.update("DE"), "DE")
        XCTAssertEqual(t.update("FR"), "DE")
        XCTAssertEqual(t.update("FR"), "FR")
    }

    func testEntryHint() throws {
        let r = try CountryRules.parse(Self.asset("countryrules.json"))
        XCTAssertEqual(r.entryHint("FR", ctx(7, 1)), "Warnweste beim Aussteigen · Warndreieck · 0,5 ‰")
        let heavy = try XCTUnwrap(r.entryHint("FR", ctx(1, 10, heavy: true)))
        XCTAssertTrue(heavy.contains("Toter-Winkel-Aufkleber"))
        XCTAssertTrue(heavy.contains("Winterpflicht in den Bergen"))
        XCTAssertTrue(try XCTUnwrap(r.entryHint("LU", ctx(7, 1, trailer: true))).contains("50 m Abstand"))
        XCTAssertFalse(try XCTUnwrap(r.entryHint("NO", ctx(7, 1))).contains("Hunde"))
        XCTAssertEqual(try XCTUnwrap(r.entryHint("CZ", ctx(1, 10))).components(separatedBy: "Winterreifen").count, 2)
        XCTAssertNil(r.entryHint("RS", ctx(7, 1)))
        XCTAssertEqual(r.name("CH"), "Schweiz")
        XCTAssertEqual(CountryRules.flag("FR"), "🇫🇷")
    }

    func testRangeAcrossNewYear() {
        XCTAssertTrue(CountryRules.inRange("01-10", ["11-01", "03-31"]))
        XCTAssertFalse(CountryRules.inRange("07-01", ["11-01", "03-31"]))
        XCTAssertTrue(CountryRules.inRange("07-01", nil))
    }
}
