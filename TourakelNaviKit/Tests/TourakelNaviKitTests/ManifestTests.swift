import XCTest
@testable import TourakelNaviKit

final class ManifestTests: XCTestCase {
    private func json(_ format: Int, extra: String = "") -> Data {
        Data("""
        {"format":\(format),"trip_id":"0123456789ab","name":"Verdon","built":"2026-10-25T17:40:00",\(extra)
         "data_dates":{"strassen":"2026-10-23","karte":"20261025.pmtiles"},
         "vehicle":{"height":3.0,"width":2.35,"length":12.5,"weight":5.0,"axle":2.5,"vmax":100.0,"tank":90.0,"consumption":12.0,"trailer":true},
         "polygon":[[6.0,43.0],[7.0,43.0],[7.0,44.0],[6.0,43.0]],
         "files":[{"name":"strassen.tar","size":10,"sha256":"abc"}]}
        """.utf8)
    }

    func testParsesKnownFormat() throws {
        let m = try PackageManifest.parse(json(1))
        XCTAssertEqual(m.tripId, "0123456789ab")
        XCTAssertEqual(m.vehicle.height, 3.0)
        XCTAssertTrue(m.vehicle.trailer)
        XCTAssertEqual(m.polygon.count, 4)
        XCTAssertEqual(m.files, [FileEntry(name: "strassen.tar", size: 10, sha256: "abc")])
        XCTAssertEqual(m.dataDates["strassen"], "2026-10-23")
        XCTAssertFalse(m.avoidToll)
        XCTAssertFalse(m.avoidFerry)
    }

    func testParsesMinimalManifest() throws {
        let m = try PackageManifest.parse(Data("""
        {"format":1,"trip_id":"x","name":"n","built":"b","vehicle":{},"polygon":[],"files":[]}
        """.utf8))
        XCTAssertEqual(m.mode, "fast")
        XCTAssertEqual(m.holes.count, 0)
        XCTAssertEqual(m.legModes, [])
        XCTAssertEqual(m.vehicle, TripVehicle())
    }

    func testIgnoresUnknownKeys() throws {
        XCTAssertNoThrow(try PackageManifest.parse(json(1, extra: "\"neu\":{\"x\":1},")))
    }

    func testReadsAvoidFlagsAndMode() throws {
        let m = try PackageManifest.parse(json(1, extra: "\"avoid_toll\":true,\"avoid_ferry\":true,\"mode\":\"noway\","))
        XCTAssertTrue(m.avoidToll)
        XCTAssertTrue(m.avoidFerry)
        XCTAssertEqual(m.mode, "noway")
    }

    func testReadsPrefer() throws {
        let m = try PackageManifest.parse(json(1, extra: "\"prefer\":\"eco\",\"leg_prefers\":[\"short\",\"eco\"],"))
        XCTAssertEqual(m.prefer, "eco")
        XCTAssertEqual(m.legPrefers, ["short", "eco"])
        let old = try PackageManifest.parse(json(1))
        XCTAssertEqual(old.prefer, "std")
        XCTAssertEqual(old.legPrefers, [])
    }

    func testFormatTooNew() {
        XCTAssertThrowsError(try PackageManifest.parse(json(2))) { e in
            XCTAssertEqual(e as? PackageError, .formatTooNew(2))
            XCTAssertEqual(e.localizedDescription, "Paketformat 2 ist neuer als diese App – bitte Tourakel Navi aktualisieren.")
        }
    }
}
