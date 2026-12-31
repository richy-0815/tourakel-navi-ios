import Foundation
import TourakelNaviKit

struct UrlFetcher: PackageFetching {
    let allowCellular: Bool

    func manifest(_ tripId: String) async throws -> PackageManifest {
        var req = Api.request("api/trips/\(tripId)/package")
        req.allowsCellularAccess = allowCellular
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw ApiError(message: "Login fehlt oder falsch – in den Einstellungen eintragen.") }
        if code == 404 { throw ApiError(message: "Auf dem Server gibt es noch kein fertiges Paket.") }
        guard (200 ..< 300).contains(code) else { throw ApiError(message: "Paket gerade nicht abrufbar (\(code)).") }
        return try PackageManifest.parse(data)
    }

    func download(_ tripId: String, file: FileEntry, to target: URL, onBytes: @escaping (Int64) -> Void) async throws {
        let have = (try? FileManager.default.attributesOfItem(atPath: target.path))?[.size] as? Int64 ?? 0
        if have == file.size { return onBytes(have) }
        let path = file.name.split(separator: "/").map { String($0).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String($0) }
        var req = Api.request("api/trips/\(tripId)/package/" + path.joined(separator: "/"), timeout: 120)
        req.allowsCellularAccess = allowCellular
        if have > 0, have < file.size { req.setValue("bytes=\(have)-", forHTTPHeaderField: "Range") }
        let writer = FileWriter(target: target, have: have, onBytes: onBytes)
        try await writer.run(req)
    }
}

private final class FileWriter: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    let target: URL
    let have: Int64
    let onBytes: (Int64) -> Void
    private var handle: FileHandle?
    private var done: Int64 = 0
    private var failure: Error?
    private var cont: CheckedContinuation<Void, Error>?
    private var task: URLSessionDataTask?

    init(target: URL, have: Int64, onBytes: @escaping (Int64) -> Void) {
        (self.target, self.have, self.onBytes) = (target, have, onBytes)
    }

    func run(_ req: URLRequest) async throws {
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                cont = c
                task = session.dataTask(with: req)
                task?.resume()
            }
        } onCancel: { [weak self] in self?.task?.cancel() }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 || code == 206 else {
            failure = ApiError(message: code == 401 ? "Login fehlt oder falsch – in den Einstellungen eintragen."
                : "Download \(target.lastPathComponent): Fehler \(code)")
            return completionHandler(.cancel)
        }
        do {
            let fm = FileManager.default
            if code == 200 || !fm.fileExists(atPath: target.path) {
                fm.createFile(atPath: target.path, contents: nil)
            }
            handle = try FileHandle(forWritingTo: target)
            done = code == 206 ? have : 0
            if code == 206 { try handle?.seekToEnd() }
            completionHandler(.allow)
        } catch {
            failure = error
            completionHandler(.cancel)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        do {
            try handle?.write(contentsOf: data)
            done += Int64(data.count)
            onBytes(done)
        } catch {
            failure = error
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        try? handle?.close()
        if let e = failure ?? error { cont?.resume(throwing: e) } else { cont?.resume() }
        cont = nil
    }
}
