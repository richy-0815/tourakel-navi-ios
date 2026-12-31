import TourakelNaviKit
import XCTest

final class FuelKindTests: XCTestCase {
    func testKindFromLoginSettings() {
        XCTAssertEqual(FuelKind.of(fuel: nil, octane: nil), .diesel)
        XCTAssertEqual(FuelKind.of(fuel: "diesel", octane: "e10"), .diesel)
        XCTAssertEqual(FuelKind.of(fuel: "petrol", octane: nil), .e5)
        XCTAssertEqual(FuelKind.of(fuel: "petrol", octane: "e10"), .e10)
        XCTAssertNil(FuelKind.of(fuel: "gas", octane: "e5"))
        XCTAssertNil(FuelKind.of(fuel: "electric", octane: nil))
    }

    func testBodyNamesKindOnlyForPetrol() {
        XCTAssertNil(FuelKind.diesel.body(stations: [])["kind"])
        XCTAssertEqual(FuelKind.e10.body(stations: [])["kind"] as? String, "e10")
    }

    func testPrice() throws {
        let p = try XCTUnwrap(FuelPrice(["price": 1.899, "product": "SP98", "cc": "FR", "open": true, "src": "x"], kind: .e5))
        XCTAssertEqual(p.eur, 1.899)
        XCTAssertEqual(p.product, "SP98")
        XCTAssertEqual(p.open, true)
        let out = try XCTUnwrap(FuelPrice(["out": true], kind: .e5))
        XCTAssertNil(out.eur)
        XCTAssertNil(FuelPrice([:], kind: .diesel))
    }

    func testOldServerKnowsOnlyDiesel() {
        XCTAssertEqual(FuelPrice(["diesel": 1.7], kind: .diesel)?.eur, 1.7)
        XCTAssertNil(FuelPrice(["diesel": 1.7], kind: .e5))
    }
}
