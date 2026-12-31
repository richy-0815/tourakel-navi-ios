import XCTest
@testable import TourakelNaviKit

final class QueueTimeoutTests: XCTestCase {
    let queue = DispatchQueue(label: "test-timeout")

    func testReturnsResultInTime() async throws {
        let v = try await QueueTimeout.run(on: queue, seconds: 1) { 42 }
        XCTAssertEqual(v, 42)
    }

    func testHangingWorkTimesOut() async throws {
        let start = Date()
        do {
            _ = try await QueueTimeout.run(on: queue, seconds: 0.2) { Thread.sleep(forTimeInterval: 3); return 1 }
            XCTFail("Zeitlimit erwartet")
        } catch is QueueTimeout.Expired {}
        XCTAssertLessThan(Date().timeIntervalSince(start), 1.5)
    }

    func testPassesErrorThrough() async {
        struct Boom: Error {}
        do {
            _ = try await QueueTimeout.run(on: queue, seconds: 1) { () throws -> Int in throw Boom() }
            XCTFail("Fehler erwartet")
        } catch is Boom {} catch { XCTFail("falscher Fehler \(error)") }
    }
}
