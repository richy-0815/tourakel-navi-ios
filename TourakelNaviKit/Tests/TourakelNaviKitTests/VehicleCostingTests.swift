import XCTest
@testable import TourakelNaviKit

final class VehicleCostingTests: XCTestCase {
    private func veh(weight: Double = 3.5, trailer: Bool = false, height: Double = 2.9, vmax: Int = 110,
                     avoid: Bool = false) -> CostingVehicle {
        CostingVehicle(height: height, width: 2.35, length: 7.10, weight: weight, axle: 2, vmax: vmax, trailer: trailer,
                   avoidMotorway: avoid)
    }

    func testCarUpTo35tWithoutTrailer() {
        let (costing, o) = VehicleCosting.of(veh())
        XCTAssertEqual(costing, "auto")
        XCTAssertNil(o["length"])
        XCTAssertEqual(o["height"] as? Double, 2.9)
        XCTAssertEqual(o["exclude_unpaved"] as? Bool, true)
        XCTAssertEqual(o["use_highways"] as? Double, 1.0)
    }

    func testTruckWithTrailer() {
        let (costing, o) = VehicleCosting.of(veh(trailer: true))
        XCTAssertEqual(costing, "truck")
        XCTAssertEqual(o["length"] as? Double, 7.10)
        XCTAssertEqual(o["weight"] as? Double, 3.5)
        XCTAssertEqual(o["axle_load"] as? Double, 2.0)
        XCTAssertEqual(o["hazmat"] as? Bool, false)
    }

    func testTruckAbove35t() { XCTAssertEqual(VehicleCosting.of(veh(weight: 3.6)).costing, "truck") }

    func testClamps() {
        let o = VehicleCosting.of(veh(height: 9, vmax: 200)).options
        XCTAssertEqual(o["height"] as? Double, 5.0)
        XCTAssertEqual(o["top_speed"] as? Int, 130)
    }

    func testAvoidMotorway() { XCTAssertEqual(VehicleCosting.of(veh(avoid: true)).options["use_highways"] as? Double, 0.0) }

    func testOfflineBodyKeepsNavKeysOnly() throws {
        let src = Data("""
        {"locations":[{"lat":1,"lon":2}],"format":"osrm","banner_instructions":true,"costing":"auto",
         "costing_options":{"auto":{"foo":1}},"units":"miles","schnickschnack":1}
        """.utf8)
        let out = try JSONSerialization.jsonObject(with: VehicleCosting.offlineBody(ferrostarBody: src, vehicle: veh(trailer: true))) as! [String: Any]
        XCTAssertNotNil(out["locations"])
        XCTAssertEqual(out["format"] as? String, "osrm")
        XCTAssertEqual(out["banner_instructions"] as? Bool, true)
        XCTAssertNil(out["schnickschnack"])
        XCTAssertEqual(out["costing"] as? String, "truck")
        XCTAssertEqual(out["units"] as? String, "kilometers")
        XCTAssertEqual(out["language"] as? String, "de-DE")
        let opts = (out["costing_options"] as? [String: Any])?["truck"] as? [String: Any]
        XCTAssertNil(opts?["foo"])
        XCTAssertEqual(opts?["length"] as? Double, 7.10)
    }

    func testTollFerryOnlyWhenWanted() {
        let off = VehicleCosting.of(veh()).options
        XCTAssertNil(off["use_tolls"]); XCTAssertNil(off["use_ferry"]); XCTAssertNil(off["use_distance"])
        var v = veh(); v.avoidToll = true; v.avoidFerry = true
        let on = VehicleCosting.of(v).options
        XCTAssertEqual(on["use_tolls"] as? Double, 0.0)
        XCTAssertEqual(on["use_ferry"] as? Double, 0.0)
    }

    func testShortSetsUseDistance() throws {
        XCTAssertEqual(VehicleCosting.of(veh(), short: true).options["use_distance"] as? Double, 1.0)
        let out = try JSONSerialization.jsonObject(with: VehicleCosting.offlineBody(ferrostarBody: Data("{}".utf8), vehicle: veh(),
                                                                                  short: true)) as! [String: Any]
        let o = (out["costing_options"] as! [String: Any])["auto"] as! [String: Any]
        XCTAssertEqual(o["use_distance"] as? Double, 1.0)
    }
}
