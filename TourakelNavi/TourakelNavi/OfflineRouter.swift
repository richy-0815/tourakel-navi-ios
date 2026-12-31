import Foundation
import TourakelNaviKit
import Valhalla
import ValhallaConfigModels

final class OfflineRouter: @unchecked Sendable {
    static let timeout: Double = 10

    let pkg: ActivePackage
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var engine: Valhalla?
    private var _broken = false

    var broken: Bool { lock.withLock { _broken } }

    init(pkg: ActivePackage) {
        self.pkg = pkg
        queue = DispatchQueue(label: "valhalla-\(pkg.tripId)", qos: .userInitiated)
    }

    private func valhalla() throws -> Valhalla {
        if let engine { return engine }
        let cfg = try ValhallaConfig(tileExtractTar: pkg.dir.appendingPathComponent("strassen.tar"))
        let v = try Valhalla(cfg, configName: "valhalla-\(pkg.tripId).json")
        engine = v
        return v
    }

    func route(_ body: Data) async throws -> Data {
        let request = String(decoding: body, as: UTF8.self)
        do {
            return try await QueueTimeout.run(on: queue, seconds: Self.timeout) {
                Data(try self.valhalla().route(rawRequest: request).utf8)
            }
        } catch is QueueTimeout.Expired {
            lock.withLock { _broken = true }
            throw ApiError(message: "Offline-Route: Zeitlimit")
        }
    }

    func close() {
        guard !broken else { return }
        queue.async { self.engine?.close(); self.engine = nil }
    }
}
