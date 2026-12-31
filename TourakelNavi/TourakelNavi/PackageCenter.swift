import Foundation
import TourakelNaviKit
import UIKit

@MainActor
final class PackageCenter: ObservableObject {
    static let shared = PackageCenter()

    nonisolated let store: PackageStore
    @Published private(set) var active: ActivePackage?
    @Published private(set) var progress: [String: Double] = [:]
    @Published private(set) var errors: [String: String] = [:]
    private var tasks: [String: Task<Void, Never>] = [:]

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        store = PackageStore(root: base.appendingPathComponent("pakete", isDirectory: true))
        refresh()
    }

    func refresh() { active = store.active() }

    func local(_ tripId: String) -> PackageManifest? {
        active?.tripId == tripId ? active?.manifest : store.installed(tripId)?.manifest
    }

    func isActive(_ tripId: String) -> Bool { active?.tripId == tripId }

    func activate(_ tripId: String) {
        guard let p = store.installed(tripId) else { return }
        do {
            try store.activate(tripId: tripId, dir: p.dir, p.manifest)
            adopt(p.manifest)
            errors[tripId] = nil
        } catch {
            errors[tripId] = error.localizedDescription
        }
        refresh()
    }

    private func adopt(_ m: PackageManifest) {
        AppSettings.shared.vehicle.avoidMotorway = m.mode == "noway"
        AppSettings.shared.vehicle.avoidToll = m.avoidToll
        AppSettings.shared.vehicle.avoidFerry = m.avoidFerry
    }

    private func stages(_ a: ActivePackage) -> [PackageStage] {
        (try? Data(contentsOf: a.dir.appendingPathComponent("reise.json"))).map { PackageStage.parse(reiseJSON: $0) } ?? []
    }

    func offlineTrip() -> TripSummary? {
        guard let a = active else { return nil }
        let st = stages(a)
        return TripSummary(["id": a.tripId, "name": a.manifest.name, "updated": a.manifest.built, "stages": st.count,
                            "stops": st.count + 1 + st.reduce(0) { $0 + $1.via.count },
                            "from": st.first?.from ?? "", "to": st.last?.to.name ?? "",
                            "package": ["state": "ready", "built": a.manifest.built]])
    }

    func offlineStages(_ tripId: String) -> [TripStage] {
        guard let a = active, a.tripId == tripId else { return [] }
        var start = TripStop(id: 0, name: stages(a).first?.from ?? "Start", lat: 0, lon: 0, stop: true)
        return stages(a).enumerated().map { i, s in
            let via = s.via.enumerated().map { j, v in
                TripStop(id: i * 100 + j + 1, name: v.name, lat: v.lat, lon: v.lon, stop: false, stay: v.stay,
                         mode: v.mode, prefer: v.prefer)
            }
            let end = TripStop(id: i * 100 + 99, name: s.to.name, lat: s.to.lat, lon: s.to.lon, stop: true,
                               mode: s.to.mode, prefer: s.to.prefer)
            defer { start = end }
            return TripStage(id: i + 1, start: start, via: via, end: end)
        }
    }

    private var styleCache: [String: URL] = [:]
    private var placesCache: (URL, PackagePlaces?)?

    func styleURL(dark: Bool) -> URL? {
        guard let a = active else { return nil }
        let key = "\(a.dir.path)|\(dark)"
        if let u = styleCache[key] { return u }
        guard let u = try? OfflineStyle.write(dir: a.dir, dark: dark) else { return nil }
        styleCache[key] = u
        return u
    }

    var places: PackagePlaces? {
        guard let a = active else { return nil }
        if let (dir, p) = placesCache, dir == a.dir { return p }
        let p = (try? Data(contentsOf: a.dir.appendingPathComponent("reise.json"))).flatMap { PackagePlaces(reiseJSON: $0) }
        placesCache = (a.dir, p)
        return p
    }

    func isLoading(_ tripId: String) -> Bool { tasks[tripId] != nil }

    func load(_ tripId: String, allowCellular: Bool) {
        guard tasks[tripId] == nil else { return }
        errors[tripId] = nil
        progress[tripId] = 0
        let store = store
        tasks[tripId] = Task {
            let bg = UIApplication.shared.beginBackgroundTask(withName: "reisepaket")
            defer { UIApplication.shared.endBackgroundTask(bg) }
            do {
                let a = try await PackageDownload.run(tripId, fetcher: UrlFetcher(allowCellular: allowCellular), store: store) { done, total in
                    let p = total > 0 ? Double(done) / Double(total) : 0
                    Task { @MainActor in self.progress[tripId] = p }
                }
                adopt(a.manifest)
                refresh()
            } catch is CancellationError {
                errors[tripId] = "Abgebrochen – „Laden“ setzt fort."
            } catch {
                errors[tripId] = error.localizedDescription
            }
            progress[tripId] = nil
            tasks[tripId] = nil
        }
    }

    func cancel(_ tripId: String) { tasks[tripId]?.cancel() }

    func remove(_ tripId: String) {
        cancel(tripId)
        store.delete(tripId)
        refresh()
    }
}
