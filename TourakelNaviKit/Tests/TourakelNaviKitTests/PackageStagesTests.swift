import XCTest
@testable import TourakelNaviKit

final class PackageStagesTests: XCTestCase {
    func testReadsStagesWithVia() throws {
        let data = Data("""
        {"name":"Verdon","stages":[
          {"n":1,"name":"E1","from":"Berlin","to":"Lyon","lat":45.76,"lon":4.83,"via":[{"name":"Dijon","lat":47.3,"lon":5.0,"stay":30}]},
          {"n":2,"name":"E2","from":"Lyon","to":"Castellane","lat":43.85,"lon":6.51}]}
        """.utf8)
        let s = PackageStage.parse(reiseJSON: data)
        XCTAssertEqual(s.count, 2)
        XCTAssertEqual(s[0].from, "Berlin")
        XCTAssertEqual(s[0].to, PackageStop(name: "Lyon", lat: 45.76, lon: 4.83, stay: 0))
        XCTAssertEqual(s[0].via, [PackageStop(name: "Dijon", lat: 47.3, lon: 5.0, stay: 30)])
        XCTAssertEqual(s[1].via, [])
    }

    func testBrokenJsonIsEmpty() { XCTAssertEqual(PackageStage.parse(reiseJSON: Data("x".utf8)), []) }

    func testReadsModeAndPrefer() {
        let data = Data("""
        {"name":"P","stages":[{"n":1,"name":"E1","from":"A","to":"B","lat":1,"lon":2,"mode":"noway","prefer":"short",
          "via":[{"name":"V","lat":1.5,"lon":2.5,"mode":"fast","prefer":"eco"}]}]}
        """.utf8)
        let s = PackageStage.parse(reiseJSON: data)[0]
        XCTAssertEqual(s.to.mode, "noway"); XCTAssertEqual(s.to.prefer, "short")
        XCTAssertEqual(s.via[0].mode, "fast"); XCTAssertEqual(s.via[0].prefer, "eco")
    }
}
