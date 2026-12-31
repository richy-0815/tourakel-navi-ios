import Foundation

public protocol PackageFetching: Sendable {
    func manifest(_ tripId: String) async throws -> PackageManifest
    func download(_ tripId: String, file: FileEntry, to target: URL, onBytes: @escaping (Int64) -> Void) async throws
}

public enum PackageDownload {
    public static let margin: Int64 = 500_000_000

    public static func requiredBytes(_ m: PackageManifest, dir: URL) -> Int64 {
        m.files.reduce(margin) { sum, f in sum + max(0, f.size - size(dir.appendingPathComponent(f.name))) }
    }

    static func size(_ u: URL) -> Int64 { (try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? Int64 ?? 0 }

    public static func run(_ tripId: String, fetcher: PackageFetching, store: PackageStore, freeBytes: Int64? = nil,
                           onProgress: @escaping (Int64, Int64) -> Void) async throws -> ActivePackage {
        let m = try await fetcher.manifest(tripId)
        let dir = store.downloadDir(tripId, built: m.built)
        let fm = FileManager.default
        for other in (try? fm.contentsOfDirectory(at: store.dirFor(tripId), includingPropertiesForKeys: nil)) ?? []
            where other.lastPathComponent.hasPrefix("neu-") && other.lastPathComponent != dir.lastPathComponent
            && !store.isComplete(other) {
            try? fm.removeItem(at: other)
        }
        let need = requiredBytes(m, dir: dir)
        let free = freeBytes ?? store.freeBytes()
        if free < need { throw PackageError.noSpace(missing: need - free) }

        let total = m.files.reduce(Int64(0)) { $0 + $1.size }
        var before: Int64 = 0
        for f in m.files {
            let target = dir.appendingPathComponent(f.name)
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            for attempt in 1 ... 2 {
                try Task.checkCancellation()
                let base = before
                try await fetcher.download(tripId, file: f, to: target) { onProgress(base + $0, total) }
                if size(target) == f.size, (try? PackageStore.sha256(target)) == f.sha256 { break }
                try? fm.removeItem(at: target)
                if attempt == 2 { throw PackageError.corrupt(f.name) }
            }
            before += f.size
        }
        try store.activate(tripId: tripId, dir: dir, m)
        guard let a = store.active() else { throw PackageError.incomplete }
        return a
    }
}
