import CryptoKit
import XCTest
@testable import TourakelNaviKit

final class FakeFetcher: PackageFetching, @unchecked Sendable {
    var files: [String: Data]
    var manifestValue: PackageManifest
    var corrupt = false
    var calls: [(name: String, from: Int64)] = []

    init(files: [String: Data], built: String = "2026-12-08T10:00:00") throws {
        self.files = files
        let entries = files.keys.sorted().map { n -> String in
            let d = files[n]!
            let sha = SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined()
            return "{\"name\":\"\(n)\",\"size\":\(d.count),\"sha256\":\"\(sha)\"}"
        }.joined(separator: ",")
        manifestValue = try PackageManifest.parse(Data("""
        {"format":1,"trip_id":"t1","name":"Test","built":"\(built)","vehicle":{},"polygon":[],"files":[\(entries)]}
        """.utf8))
    }

    func manifest(_ tripId: String) async throws -> PackageManifest { manifestValue }

    func download(_ tripId: String, file: FileEntry, to target: URL, onBytes: @escaping (Int64) -> Void) async throws {
        let have = (try? FileManager.default.attributesOfItem(atPath: target.path))?[.size] as? Int64 ?? 0
        calls.append((file.name, have))
        var data = files[file.name]!
        if corrupt { data = Data(repeating: 0x58, count: data.count) }
        if !FileManager.default.fileExists(atPath: target.path) {
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: target.path, contents: nil)
        }
        let h = try FileHandle(forWritingTo: target)
        defer { try? h.close() }
        try h.seekToEnd()
        try h.write(contentsOf: data.suffix(from: Int(have)))
        onBytes(Int64(data.count))
    }
}

final class FailingFetcher: PackageFetching, @unchecked Sendable {
    let inner: FakeFetcher
    init(files: [String: Data], built: String) throws { inner = try FakeFetcher(files: files, built: built) }
    func manifest(_ tripId: String) async throws -> PackageManifest { inner.manifestValue }
    func download(_ tripId: String, file: FileEntry, to target: URL, onBytes: @escaping (Int64) -> Void) async throws {
        throw URLError(.networkConnectionLost)
    }
}

final class PackageDownloadTests: XCTestCase {
    var root: URL!
    var store: PackageStore!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("dl-\(UUID().uuidString)")
        store = PackageStore(root: root)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private let files = ["strassen.tar": Data("0123456789".utf8), "stil/hell.json": Data("{}".utf8)]

    func testDownloadsVerifiesActivates() async throws {
        let f = try FakeFetcher(files: files)
        let a = try await PackageDownload.run("t1", fetcher: f, store: store, freeBytes: 10_000_000_000) { _, _ in }
        XCTAssertEqual(a.tripId, "t1")
        XCTAssertEqual(store.active()?.manifest.built, "2026-12-08T10:00:00")
        XCTAssertEqual(try Data(contentsOf: a.dir.appendingPathComponent("stil/hell.json")), Data("{}".utf8))
    }

    func testResumesPartialFile() async throws {
        let f = try FakeFetcher(files: files)
        let dir = store.downloadDir("t1", built: f.manifestValue.built)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("012".utf8).write(to: dir.appendingPathComponent("strassen.tar"))
        _ = try await PackageDownload.run("t1", fetcher: f, store: store, freeBytes: 10_000_000_000) { _, _ in }
        XCTAssertEqual(f.calls.first { $0.name == "strassen.tar" }?.from, 3)
        XCTAssertNotNil(store.active())
    }

    func testCorruptFileRetriedOnceThenFails() async throws {
        let f = try FakeFetcher(files: files)
        f.corrupt = true
        do {
            _ = try await PackageDownload.run("t1", fetcher: f, store: store, freeBytes: 10_000_000_000) { _, _ in }
            XCTFail("muss scheitern")
        } catch let e as PackageError {
            guard case .corrupt = e else { return XCTFail("\(e)") }
        }
        XCTAssertEqual(f.calls.filter { $0.name == f.manifestValue.files[0].name }.count, 2)
        XCTAssertNil(store.active())
    }

    func testNoSpace() async throws {
        let f = try FakeFetcher(files: files)
        do {
            _ = try await PackageDownload.run("t1", fetcher: f, store: store, freeBytes: 0) { _, _ in }
            XCTFail("muss scheitern")
        } catch let e as PackageError {
            XCTAssertEqual(e, .noSpace(missing: 500_000_012))
            XCTAssertEqual(e.localizedDescription, "Zu wenig Speicher: 0,5 GB fehlen.")
        }
        XCTAssertTrue(f.calls.isEmpty)
    }

    func testOlderPartialDirsRemoved() async throws {
        let old = store.dirFor("t1").appendingPathComponent("neu-alt")
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        let f = try FakeFetcher(files: files)
        _ = try await PackageDownload.run("t1", fetcher: f, store: store, freeBytes: 10_000_000_000) { _, _ in }
        XCTAssertFalse(FileManager.default.fileExists(atPath: old.path))
    }

    func testInterruptedUpdateKeepsActivePackage() async throws {
        let f = try FakeFetcher(files: files)
        _ = try await PackageDownload.run("t1", fetcher: f, store: store, freeBytes: 10_000_000_000) { _, _ in }
        let newer = try FailingFetcher(files: files, built: "2026-12-09T10:00:00")
        do {
            _ = try await PackageDownload.run("t1", fetcher: newer, store: store, freeBytes: 10_000_000_000) { _, _ in }
            XCTFail("Abbruch erwartet")
        } catch {}
        XCTAssertEqual(store.active()?.manifest.built, "2026-12-08T10:00:00")
    }

    func testProgressReachesTotal() async throws {
        let f = try FakeFetcher(files: files)
        var last: (Int64, Int64) = (0, 0)
        _ = try await PackageDownload.run("t1", fetcher: f, store: store, freeBytes: 10_000_000_000) { last = ($0, $1) }
        XCTAssertEqual(last.0, 12)
        XCTAssertEqual(last.1, 12)
    }

    func testRequiredBytesCountsOnlyMissing() throws {
        let f = try FakeFetcher(files: ["strassen.tar": Data("0123456789".utf8)])
        let dir = store.downloadDir("t1", built: f.manifestValue.built)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("0123".utf8).write(to: dir.appendingPathComponent("strassen.tar"))
        XCTAssertEqual(PackageDownload.requiredBytes(f.manifestValue, dir: dir), 6 + PackageDownload.margin)
    }
}
