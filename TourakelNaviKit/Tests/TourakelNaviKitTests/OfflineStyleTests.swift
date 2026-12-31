import XCTest
@testable import TourakelNaviKit

final class OfflineStyleTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("stil-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("stil"), withIntermediateDirectories: true)
        let style = #"{"sources":{"protomaps":{"type":"vector","url":"pmtiles://{KARTE}"}},"glyphs":"{STIL}/fonts/{fontstack}/{range}.pbf","sprite":"{STIL}/sprites/NAME"}"#
        try style.replacingOccurrences(of: "NAME", with: "hell").write(to: dir.appendingPathComponent("stil/hell.json"), atomically: true, encoding: .utf8)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func testReplacesPlaceholders() throws {
        let out = try OfflineStyle.write(dir: dir, dark: false)
        XCTAssertEqual(out.lastPathComponent, "aktiv-hell.json")
        let s = try String(contentsOf: out, encoding: .utf8)
        XCTAssertTrue(s.contains("pmtiles://file://\(dir.path)/karte.pmtiles"), s)
        XCTAssertTrue(s.contains("file://\(dir.path)/stil/fonts/{fontstack}/{range}.pbf"), s)
        XCTAssertFalse(s.contains("{KARTE}"))
        XCTAssertFalse(s.contains("{STIL}"))
    }

    func testDarkUsesDarkStyle() throws {
        try #"{"sprite":"{STIL}/sprites/dunkel"}"#.write(to: dir.appendingPathComponent("stil/dunkel.json"), atomically: true, encoding: .utf8)
        XCTAssertEqual(try OfflineStyle.write(dir: dir, dark: true).lastPathComponent, "aktiv-dunkel.json")
    }

    func testDarkFallsBackToLight() throws {
        XCTAssertEqual(try OfflineStyle.write(dir: dir, dark: true).lastPathComponent, "aktiv-hell.json")
    }
}
