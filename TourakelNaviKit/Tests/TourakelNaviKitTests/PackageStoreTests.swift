import XCTest
@testable import TourakelNaviKit

final class PackageStoreTests: XCTestCase {
    var root: URL!
    var store: PackageStore!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("pakete-\(UUID().uuidString)")
        store = PackageStore(root: root)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private func manifest(sha: String, size: Int64 = 3, built: String = "2026-12-08T10:00:00") throws -> PackageManifest {
        try PackageManifest.parse(Data("""
        {"format":1,"trip_id":"t1","name":"Test","built":"\(built)","vehicle":{},"polygon":[],
         "files":[{"name":"strassen.tar","size":\(size),"sha256":"\(sha)"}]}
        """.utf8))
    }

    private func dirWithFile(_ name: String) throws -> URL {
        let d = store.dirFor("t1").appendingPathComponent(name)
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        try Data("abc".utf8).write(to: d.appendingPathComponent("strassen.tar"))
        return d
    }

    let abc = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"

    func testSha256Known() throws {
        let d = try dirWithFile("x")
        XCTAssertEqual(try PackageStore.sha256(d.appendingPathComponent("strassen.tar")), abc)
    }

    func testActivateRejectsWrongHash() throws {
        let d = try dirWithFile("neu-1")
        XCTAssertThrowsError(try store.activate(tripId: "t1", dir: d, manifest(sha: "falsch")))
        XCTAssertNil(store.active())
    }

    func testActivateWritesPointerAndManifest() throws {
        let d = try dirWithFile("neu-1")
        try store.activate(tripId: "t1", dir: d, manifest(sha: abc))
        let a = try XCTUnwrap(store.active())
        XCTAssertEqual(a.tripId, "t1")
        XCTAssertEqual(a.dir.standardizedFileURL, d.standardizedFileURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: d.appendingPathComponent("paket.json").path))
    }

    func testActivateRemovesOtherDirsOfTrip() throws {
        let old = try dirWithFile("alt")
        let d = try dirWithFile("neu-2")
        try store.activate(tripId: "t1", dir: d, manifest(sha: abc))
        XCTAssertFalse(FileManager.default.fileExists(atPath: old.path))
    }

    private func tripDir(_ trip: String) throws -> URL {
        let d = store.dirFor(trip).appendingPathComponent("neu-1")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        try Data("abc".utf8).write(to: d.appendingPathComponent("strassen.tar"))
        return d
    }

    func testInstalledKeepsInactivePackageOfOtherTrip() throws {
        try store.activate(tripId: "t1", dir: tripDir("t1"), manifest(sha: abc))
        try store.activate(tripId: "t2", dir: tripDir("t2"), manifest(sha: abc))
        XCTAssertEqual(store.active()?.tripId, "t2")
        let t1 = try XCTUnwrap(store.installed("t1"))
        XCTAssertEqual(t1.tripId, "t1")
        try store.activate(tripId: "t1", dir: t1.dir, t1.manifest)
        XCTAssertEqual(store.active()?.tripId, "t1")
    }

    func testInstalledIgnoresPartialDownload() throws {
        _ = try dirWithFile("neu-1")
        XCTAssertNil(store.installed("t1"))
    }

    func testDeleteClearsPointer() throws {
        let d = try dirWithFile("neu-1")
        try store.activate(tripId: "t1", dir: d, manifest(sha: abc))
        store.delete("t1")
        XCTAssertNil(store.active())
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.dirFor("t1").path))
    }

    func testDownloadDirUsesBuiltLettersAndDigits() {
        XCTAssertEqual(store.downloadDir("t1", built: "2026-12-08T10:00:00").lastPathComponent, "neu-20261208T100000")
    }

    func testIsOutdated() throws {
        let m = try manifest(sha: abc)
        XCTAssertFalse(PackageStore.isOutdated(local: m, serverBuilt: m.built))
        XCTAssertTrue(PackageStore.isOutdated(local: m, serverBuilt: "2026-12-09T10:00:00"))
        XCTAssertFalse(PackageStore.isOutdated(local: m, serverBuilt: nil))
        XCTAssertFalse(PackageStore.isOutdated(local: nil, serverBuilt: "2026-12-09T10:00:00"))
    }

    func testRootExcludedFromBackup() throws {
        _ = store.freeBytes()
        let v = try root.resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertEqual(v.isExcludedFromBackup, true)
    }

    func testFreeBytesPositive() { XCTAssertGreaterThan(store.freeBytes(), 0) }
}
