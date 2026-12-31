import XCTest
@testable import TourakelNaviKit

final class PackagePlacesTests: XCTestCase {
    private let reise = Data("""
    {"name":"Verdon","stages":[{"n":1,"name":"E1","from":"Berlin","to":"Moustiers-Sainte-Marie","lat":43.84,"lon":6.22}],
     "pois":[{"group":"food","label":"Café","name":"Café du Lac","lat":43.8,"lon":6.2,"km":12.0},
             {"group":"fuel","label":"Tankstelle","name":"","lat":43.7,"lon":6.1,"km":42.7},
             {"group":"camp","label":"Platz","name":"Moustiers-Sainte-Marie","lat":43.85,"lon":6.23,"km":99}]}
    """.utf8)

    func testFindsStageAndPoiIgnoringCaseAndAccents() throws {
        let p = try XCTUnwrap(PackagePlaces(reiseJSON: reise))
        XCTAssertEqual(p.search("moustiers").first?.name, "Moustiers-Sainte-Marie")
        XCTAssertEqual(p.search("cafe").first?.name, "Café du Lac")
    }

    func testUnnamedPoiGetsLabelAndKm() throws {
        let p = try XCTUnwrap(PackagePlaces(reiseJSON: reise))
        XCTAssertEqual(p.search("tankstelle").first, PackagePlace(name: "Tankstelle (km 42)", lat: 43.7, lon: 6.1))
    }

    func testNoDuplicates() throws {
        let p = try XCTUnwrap(PackagePlaces(reiseJSON: reise))
        XCTAssertEqual(p.search("moustiers").count, 1)
    }

    func testEmptyQueryFindsNothing() throws {
        XCTAssertEqual(try XCTUnwrap(PackagePlaces(reiseJSON: reise)).search("  "), [])
    }

    func testBrokenJsonIsNil() { XCTAssertNil(PackagePlaces(reiseJSON: Data("kaputt".utf8))) }
}
