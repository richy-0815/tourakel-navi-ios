import CoreLocation
import FerrostarCoreFFI
import Foundation
import TourakelNaviKit

struct FuelStop: Identifiable, Equatable {
    let id: String
    let name: String
    let brand: String
    let lat: Double
    let lon: Double
    let km: Double
    let offM: Double
    let truck: Bool
    let hours: String
    var price: FuelPrice?

    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
    var place: Place { Place(name: brand.isEmpty || name.contains(brand) ? name : "\(brand) \(name)", coordinate: coordinate) }
}

struct CampStop: Identifiable, Equatable {
    let id: String
    let name: String
    let kind: String?
    let lat: Double
    let lon: Double
    let km: Double
    let offKm: Double
    let fits: String
    let flags: [String: Any]
    var review: ReviewSummary?

    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
    var place: Place { Place(name: name, coordinate: coordinate) }

    static func == (a: CampStop, b: CampStop) -> Bool { a.id == b.id && a.review == b.review }

    func flag(_ k: String) -> Any? { flags[k] }
    func bool(_ k: String) -> Bool? { flags[k] as? Bool }
    func num(_ k: String) -> Double? { (flags[k] as? NSNumber)?.doubleValue }
    func text(_ k: String) -> String? { (flags[k] as? String).flatMap { $0.isEmpty ? nil : $0 } }
}

struct ReviewSummary: Equatable {
    let n: Int
    let avg: Double
}

struct Review: Identifiable, Equatable {
    var id: String { user + String(at) }
    let user: String
    let at: Double
    let stars: Int
    let text: String
    let price: Double?
    let night: String?
    let fit: String?

    init(_ o: [String: Any]) {
        user = o["user"] as? String ?? "?"
        at = (o["at"] as? NSNumber)?.doubleValue ?? 0
        stars = (o["stars"] as? NSNumber)?.intValue ?? 0
        text = o["text"] as? String ?? ""
        price = (o["price"] as? NSNumber)?.doubleValue
        night = o["night"] as? String
        fit = o["fit"] as? String
    }

    static let fitText = ["ok": "passte gut", "eng": "wurde eng", "nein": "passte nicht"]
}

@MainActor
final class RouteExtras: ObservableObject {
    @Published private(set) var fuel: [FuelStop] = []
    @Published private(set) var camps: [CampStop] = []
    @Published private(set) var loading = false
    @Published private(set) var note: String?
    @Published private(set) var priceSource: String?
    @Published private(set) var fuelKind: FuelKind? = AppSettings.fuelKind

    private var priceChecked: [String: Date] = [:]
    private var kindChecked = Date.distantPast
    private var task: Task<Void, Never>?

    func clear() {
        task?.cancel()
        fuel = []; camps = []; note = nil; priceChecked = [:]; loading = false
    }

    func load(route: Route, vehicle: Vehicle) {
        task?.cancel()
        fuel = []; camps = []; note = nil; priceChecked = [:]
        loading = true
        let geom = route.geometry
        task = Task { [weak self] in
            do {
                await self?.syncFuelKind()
                let (f, c) = try await Self.fetchPois(geom, vehicle: vehicle)
                guard !Task.isCancelled, let self else { return }
                self.fuel = f
                self.camps = c
                self.loading = false
                if f.isEmpty && c.isEmpty { self.note = "Keine Tankstellen oder Plätze an dieser Strecke gefunden." }
                await self.refreshPrices(aheadOf: 0)
                await self.loadReviews()
            } catch {
                guard !Task.isCancelled else { return }
                self?.loading = false
                self?.note = error.localizedDescription
            }
        }
    }

    func refreshPrices(aheadOf km: Double) async {
        guard !due(km).isEmpty else { return }
        if kindChecked < Date().addingTimeInterval(-60) { await syncFuelKind() }
        guard let kind = fuelKind else { return }
        let todo = due(km), now = Date()
        guard !todo.isEmpty else { return }
        todo.forEach { priceChecked[$0.id] = now }
        let stations: [[Any]] = todo.map { [$0.id, $0.lat, $0.lon] }
        guard let obj = try? await Api.postJSON("api/fuel/prices", kind.body(stations: stations)), kind == fuelKind,
              let prices = obj["prices"] as? [String: [String: Any]] else { return }
        if let src = obj["source"] as? String { priceSource = src }
        fuel = fuel.map { f in
            guard let p = prices[f.id].flatMap({ FuelPrice($0, kind: kind) }) else { return f }
            var g = f
            g.price = p
            return g
        }
    }

    private func due(_ km: Double) -> [FuelStop] {
        let old = Date().addingTimeInterval(-600)
        return fuel.filter { $0.km >= km - 1 }.prefix(40).filter { (priceChecked[$0.id] ?? .distantPast) < old }
    }

    private func syncFuelKind() async {
        kindChecked = Date()
        await Api.refreshFuel()
        let kind = AppSettings.fuelKind
        guard kind != fuelKind else { return }
        fuelKind = kind
        priceChecked = [:]
        priceSource = nil
        fuel = fuel.map { f in
            var g = f
            g.price = nil
            return g
        }
    }

    func loadReviews() async {
        guard !camps.isEmpty else { return }
        let places: [[Any]] = camps.prefix(3000).map { [$0.id, $0.lat, $0.lon] }
        guard let obj = try? await Api.postJSON("api/reviews/lookup", ["places": places]),
              let got = obj["places"] as? [String: [String: Any]], !got.isEmpty else { return }
        camps = camps.map { c in
            guard let s = got[c.id] else { return c }
            var d = c
            d.review = ReviewSummary(n: (s["n"] as? NSNumber)?.intValue ?? 0, avg: (s["avg"] as? NSNumber)?.doubleValue ?? 0)
            return d
        }
    }

    func reloadReviews() { Task { await loadReviews() } }

    private static func fetchPois(_ geom: [GeographicCoordinate], vehicle: Vehicle) async throws -> ([FuelStop], [CampStop]) {
        let step = max(1, geom.count / 5000)
        var shape: [[Double]] = stride(from: 0, to: geom.count, by: step).map { [geom[$0].lat, geom[$0].lng] }
        if let last = geom.last, step > 1 { shape.append([last.lat, last.lng]) }
        let veh: [String: Any] = ["height": vehicle.height, "length": vehicle.length, "weight": vehicle.weight,
                                  "fuel": AppSettings.fuel]
        let obj = try await Api.postJSON("api/nav/pois", ["shape": shape, "vehicle": veh], timeout: 90)
        let fuel: [FuelStop] = (obj["fuel"] as? [[String: Any]] ?? []).compactMap { o in
            guard let lat = (o["lat"] as? NSNumber)?.doubleValue, let lon = (o["lon"] as? NSNumber)?.doubleValue else { return nil }
            return FuelStop(id: String(format: "%.5f,%.5f", locale: Locale(identifier: "en_US_POSIX"), lat, lon),
                            name: o["name"] as? String ?? "Tankstelle", brand: o["brand"] as? String ?? "",
                            lat: lat, lon: lon, km: (o["km"] as? NSNumber)?.doubleValue ?? 0,
                            offM: (o["off_m"] as? NSNumber)?.doubleValue ?? 0, truck: o["truck"] as? Bool ?? false,
                            hours: o["hours"] as? String ?? "")
        }
        let camps: [CampStop] = (obj["camps"] as? [[String: Any]] ?? []).compactMap { o in
            guard let lat = (o["lat"] as? NSNumber)?.doubleValue, let lon = (o["lon"] as? NSNumber)?.doubleValue else { return nil }
            let osm = o["osm"] as? String ?? ""
            let key = osm.range(of: #"^(node|way|relation)/\d+$"#, options: .regularExpression) != nil
                ? osm : String(format: "ll:%.5f,%.5f", locale: Locale(identifier: "en_US_POSIX"), lat, lon)
            return CampStop(id: key, name: o["name"] as? String ?? "Platz", kind: o["kind"] as? String, lat: lat, lon: lon,
                            km: (o["km"] as? NSNumber)?.doubleValue ?? 0, offKm: (o["off_km"] as? NSNumber)?.doubleValue ?? 0,
                            fits: o["fits"] as? String ?? "unknown", flags: o["flags"] as? [String: Any] ?? [:])
        }
        return (fuel, camps)
    }
}

extension Format {
    static func price(_ p: FuelPrice) -> String { p.eur.map(euro) ?? "ausverkauft" }

    static func euro(_ v: Double) -> String {
        String(format: "%.3f €", locale: Locale(identifier: "de_DE"), v)
    }

    static func clock(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    static func meters(_ v: Double) -> String {
        String(format: "%.2f m", locale: Locale(identifier: "de_DE"), v)
    }
}

enum MapLinks {
    static func google(_ c: CLLocationCoordinate2D, name: String? = nil) -> URL {
        var comps = URLComponents(string: "https://www.google.com/maps/search/")!
        comps.queryItems = [URLQueryItem(name: "api", value: "1"),
                            URLQueryItem(name: "query", value: String(format: "%.6f,%.6f", locale: Locale(identifier: "en_US_POSIX"),
                                                                      c.latitude, c.longitude))]
        return comps.url!
    }

    static func apple(_ c: CLLocationCoordinate2D, name: String) -> URL {
        var comps = URLComponents(string: "https://maps.apple.com/")!
        comps.queryItems = [URLQueryItem(name: "ll", value: String(format: "%.6f,%.6f", locale: Locale(identifier: "en_US_POSIX"),
                                                                   c.latitude, c.longitude)),
                            URLQueryItem(name: "q", value: name)]
        return comps.url!
    }
}
