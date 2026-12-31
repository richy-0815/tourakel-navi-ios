#if DEBUG
import FerrostarCore
import FerrostarCoreFFI
import Foundation

enum SelfTest {
    @MainActor
    static func runExtras() {
        let env = ProcessInfo.processInfo.environment
        let fm = FileManager.default
        if env["TOURAKEL_SELFTEST_CLEAN"] == "1" {
            let tmp = NSHomeDirectory() + "/tmp"
            for f in (try? fm.contentsOfDirectory(atPath: tmp)) ?? [] where f.hasSuffix(".tar") || f.hasPrefix("spike") {
                try? fm.removeItem(atPath: tmp + "/" + f)
            }
            try? fm.removeItem(at: fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("spike"))
        }
        guard let trip = env["TOURAKEL_SELFTEST_LOAD"] else { return }
        let center = PackageCenter.shared
        let t0 = Date()
        center.load(trip, allowCellular: false)
        Task { @MainActor in
            var log = ""
            while center.isLoading(trip) {
                log += String(format: "%.0f s: %.0f %%\n", Date().timeIntervalSince(t0), (center.progress[trip] ?? 0) * 100)
                try? log.write(toFile: NSHomeDirectory() + "/tmp/selftest-load.txt", atomically: true, encoding: .utf8)
                try? await Task.sleep(nanoseconds: 5_000_000_000)
            }
            log += String(format: "ENDE nach %.0f s: aktiv=%@ Fehler=%@\n", Date().timeIntervalSince(t0),
                          center.active?.manifest.name ?? "-", center.errors[trip] ?? "-")
            try? log.write(toFile: NSHomeDirectory() + "/tmp/selftest-load.txt", atomically: true, encoding: .utf8)
        }
    }

    static func runIfRequested(_ provider: RouteSwitch) {
        guard let spec = ProcessInfo.processInfo.environment["TOURAKEL_SELFTEST"] else { return }
        let pts = spec.split(separator: ";").map { $0.split(separator: ",").compactMap { Double($0) } }.filter { $0.count == 2 }
        guard pts.count >= 2 else { return }
        Task.detached {
            var log = "Paket: \(PackageCenter.shared.store.active()?.manifest.name ?? "keins"), online: \(NetworkState.shared.isOnline)\n"
            let start = UserLocation(coordinates: GeographicCoordinate(lat: pts[0][0], lng: pts[0][1]), horizontalAccuracy: 5,
                                     courseOverGround: nil, timestamp: Date(), speed: nil)
            let wps = pts.dropFirst().map { Waypoint(coordinate: GeographicCoordinate(lat: $0[0], lng: $0[1]), kind: .break) }
            var source: String = "?"
            provider.onResult = { s, m in source = "\(String(describing: s)) \(m ?? "")" }
            let t0 = Date()
            do {
                let r = try await provider.getRoutes(userLocation: start, waypoints: Array(wps))
                log += String(format: "OK %.0f km, %d Schritte, %.2f s, Quelle %@\n", (r.first?.distance ?? 0) / 1000,
                              r.first?.steps.count ?? 0, Date().timeIntervalSince(t0), source)
                log += "Erste Ansage: \(r.first?.steps.first?.instruction ?? "-")\n"
            } catch {
                log += "FEHLER \(error.localizedDescription) (\(source))\n"
            }
            try? log.write(toFile: NSHomeDirectory() + "/tmp/selftest.txt", atomically: true, encoding: .utf8)
        }
    }
}
#endif
