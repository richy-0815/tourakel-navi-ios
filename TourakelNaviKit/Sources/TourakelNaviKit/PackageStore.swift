import CryptoKit
import Foundation

public struct ActivePackage: Equatable, Sendable {
    public let tripId: String
    public let dir: URL
    public let manifest: PackageManifest
}

public final class PackageStore: @unchecked Sendable {
    public let root: URL
    private var activeFile: URL { root.appendingPathComponent("aktiv") }
    private let fm = FileManager.default

    public init(root: URL) { self.root = root }

    public func dirFor(_ tripId: String) -> URL { root.appendingPathComponent(tripId, isDirectory: true) }

    public func downloadDir(_ tripId: String, built: String) -> URL {
        dirFor(tripId).appendingPathComponent("neu-" + built.filter { $0.isLetter || $0.isNumber }, isDirectory: true)
    }

    public func verify(dir: URL, _ m: PackageManifest) -> Bool {
        m.files.allSatisfy { f in
            let u = dir.appendingPathComponent(f.name)
            guard let size = (try? fm.attributesOfItem(atPath: u.path))?[.size] as? Int64, size == f.size else { return false }
            return (try? Self.sha256(u)) == f.sha256
        }
    }

    public func activate(tripId: String, dir: URL, _ m: PackageManifest) throws {
        guard verify(dir: dir, m) else { throw PackageError.incomplete }
        let mf = dir.appendingPathComponent("paket.json")
        if !fm.fileExists(atPath: mf.path) { try JSONEncoder().encode(m).write(to: mf) }
        try prepareRoot()
        let tmp = root.appendingPathComponent("aktiv.tmp")
        try Data("\(tripId)/\(dir.lastPathComponent)".utf8).write(to: tmp)
        _ = try fm.replaceItemAt(activeFile, withItemAt: tmp)
        for other in (try? fm.contentsOfDirectory(at: dirFor(tripId), includingPropertiesForKeys: nil)) ?? []
            where other.lastPathComponent != dir.lastPathComponent {
            try? fm.removeItem(at: other)
        }
    }

    public func active() -> ActivePackage? {
        guard let ref = try? String(contentsOf: activeFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
              let slash = ref.firstIndex(of: "/") else { return nil }
        let tripId = String(ref[..<slash])
        let dir = dirFor(tripId).appendingPathComponent(String(ref[ref.index(after: slash)...]), isDirectory: true)
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("paket.json")),
              let m = try? PackageManifest.parse(data) else { return nil }
        return ActivePackage(tripId: tripId, dir: dir, manifest: m)
    }

    public func installed(_ tripId: String) -> ActivePackage? {
        let dirs = (try? fm.contentsOfDirectory(at: dirFor(tripId), includingPropertiesForKeys: nil)) ?? []
        for dir in dirs {
            guard let data = try? Data(contentsOf: dir.appendingPathComponent("paket.json")),
                  let m = try? PackageManifest.parse(data) else { continue }
            return ActivePackage(tripId: tripId, dir: dir, manifest: m)
        }
        return nil
    }

    public func isComplete(_ dir: URL) -> Bool { fm.fileExists(atPath: dir.appendingPathComponent("paket.json").path) }

    public func delete(_ tripId: String) {
        if active()?.tripId == tripId { try? fm.removeItem(at: activeFile) }
        try? fm.removeItem(at: dirFor(tripId))
    }

    public func freeBytes() -> Int64 {
        try? prepareRoot()
        let v = try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return v?.volumeAvailableCapacityForImportantUsage ?? 0
    }

    func prepareRoot() throws {
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        var r = root
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try r.setResourceValues(v)
    }

    public static func sha256(_ url: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: url)
        defer { try? h.close() }
        var hasher = SHA256()
        while let chunk = try h.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public static func isOutdated(local: PackageManifest?, serverBuilt: String?) -> Bool {
        guard let local, let serverBuilt else { return false }
        return serverBuilt > local.built
    }
}
