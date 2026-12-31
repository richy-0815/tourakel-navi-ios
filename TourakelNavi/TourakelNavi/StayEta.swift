import CoreLocation
import Foundation

struct StayStop: Equatable {
    let name: String
    let lat: Double
    let lon: Double
    let stayMin: Int
}

struct StayPlan: Equatable {
    let stops: [StayStop]
    let pause: String?
    let stageKm: Double?
}

struct StayLeg: Equatable {
    let stop: StayStop
    let arrive: Date
    let leave: Date
}

struct StayResult: Equatable {
    let next: StayLeg?
    let arrival: Date
    let extraS: Double
}

enum StayEta {
    static func pauseMin(_ mode: String?, km: Double, driveH: Double) -> Double {
        switch mode {
        case nil, "none": return 0
        case "2h20": return max(0, (max(driveH, 0) / 2 - 1e-9).rounded(.down)) * 20
        default: return min(105, max(45, 45 + (km - 250) / 270 * 60))
        }
    }

    static func restPauseS(_ plan: StayPlan, restDriveS: Double, restKm: Double, totalKm: Double) -> Double {
        switch plan.pause {
        case nil, "none": return 0
        case "2h20": return pauseMin("2h20", km: restKm, driveH: restDriveS / 3600) * 60
        default:
            let km = (plan.stageKm ?? 0) > 0 ? plan.stageKm! : totalKm
            guard km > 0 else { return 0 }
            return pauseMin("auto", km: km, driveH: restDriveS / 3600) * 60 * min(1, max(0, restKm / km))
        }
    }

    static func compute(now: Date, plan: StayPlan, open: [(StayStop, Double?)], restDriveS: Double, restKm: Double,
                        totalKm: Double, stayLeftS: Double = 0) -> StayResult {
        let pauseS = restPauseS(plan, restDriveS: restDriveS, restKm: restKm, totalKm: totalKm)
        let stays = Double(open.reduce(0) { $0 + $1.0.stayMin }) * 60
        var next: StayLeg?
        if let (stop, d) = open.first {
            let drive = min(max(d ?? restDriveS, 0), restDriveS)
            let share = restDriveS > 0 ? drive / restDriveS : 0
            let arrive = now.addingTimeInterval(stayLeftS + drive + pauseS * share)
            next = StayLeg(stop: stop, arrive: arrive, leave: arrive.addingTimeInterval(Double(stop.stayMin) * 60))
        }
        let extra = stayLeftS + stays + pauseS
        return StayResult(next: next, arrival: now.addingTimeInterval(restDriveS + extra), extraS: extra)
    }
}

struct RouteLine {
    let pts: [CLLocationCoordinate2D]
    let cum: [Double]

    init(_ pts: [CLLocationCoordinate2D]) {
        self.pts = pts
        var c = [0.0]
        for i in 1 ..< max(pts.count, 1) {
            c.append(c[i - 1] + RouteLine.dist(pts[i - 1], pts[i]))
        }
        cum = c
    }

    var lengthKm: Double { (cum.last ?? 0) / 1000 }

    static func dist(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let kx = 111_320.0 * cos(a.latitude * .pi / 180)
        return hypot((b.latitude - a.latitude) * 110_540, (b.longitude - a.longitude) * kx)
    }

    func km(of p: CLLocationCoordinate2D, maxOffM: Double, fromKm: Double = 0) -> Double? {
        guard pts.count >= 2 else { return nil }
        var best = Double.greatestFiniteMagnitude
        var at: Double?
        let kx = 111_320.0 * cos(p.latitude * .pi / 180)
        for i in 0 ..< pts.count - 1 {
            let a = pts[i], b = pts[i + 1]
            let dx = (b.longitude - a.longitude) * kx, dy = (b.latitude - a.latitude) * 110_540
            let px = (p.longitude - a.longitude) * kx, py = (p.latitude - a.latitude) * 110_540
            let len2 = dx * dx + dy * dy
            if px * px + py * py > pow(maxOffM + sqrt(len2), 2) { continue }
            let t = len2 == 0 ? 0 : min(1, max(0, (px * dx + py * dy) / len2))
            let d = hypot(px - t * dx, py - t * dy)
            let k = (cum[i] + t * sqrt(len2)) / 1000
            if d <= maxOffM && d < best && k >= fromKm - 0.05 { best = d; at = k }
        }
        return at
    }
}

struct WayPoi: Identifiable, Equatable {
    let id: String
    let group: String
    let label: String
    let name: String
    let lat: Double
    let lon: Double
    var km: Double
    let off: Double?
    let wiki: Bool
    let hours: String
    let kind: String

    var place: Place { Place(name: title, coordinate: .init(latitude: lat, longitude: lon)) }
    var title: String { name.isEmpty ? (label.isEmpty ? (WayList.catLabel[group] ?? "Ort") : label) : name }

    init?(_ o: [String: Any]) {
        guard let g = o["group"] as? String, let lat = (o["lat"] as? NSNumber)?.doubleValue,
              let lon = (o["lon"] as? NSNumber)?.doubleValue else { return nil }
        group = g
        label = o["label"] as? String ?? ""
        name = o["name"] as? String ?? ""
        self.lat = lat
        self.lon = lon
        km = (o["km"] as? NSNumber)?.doubleValue ?? 0
        off = (o["off"] as? NSNumber)?.doubleValue
        wiki = o["wiki"] as? Bool ?? false
        let f = o["flags"] as? [String: Any] ?? [:]
        hours = f["hours"] as? String ?? ""
        kind = f["kind"] as? String ?? ""
        id = (o["osm"] as? String) ?? "\(g):\(lat),\(lon)"
    }
}

enum WayList {
    static let cats = ["sight", "food", "service"]
    static let catLabel = ["sight": "Sehenswertes", "food": "Einkehr", "service": "Service"]
    private static let catIcon = ["sight": "⭐", "food": "🍽", "service": "🔧"]
    private static let sightIcon = ["Aussichtspunkt": "🔭", "Aussichtsturm": "🔭", "Museum": "🏛", "Burg/Schloss": "🏰", "Festung": "🏰",
                                    "Ruine": "🏚", "Kloster": "⛪", "Wasserfall": "💧", "Pass": "⛰", "Gipfel": "🏔", "Badestelle": "🏖",
                                    "Tierpark": "🦌", "Leuchtturm": "🗼"]
    private static let foodIcon = ["Café": "☕", "Restaurant": "🍽", "Biergarten": "🍺", "Eiscafé": "🍦"]
    private static let serviceIcon = ["repair": "🔧", "truck_repair": "🚛", "caravan": "🚐", "gas": "🔥", "laundry": "🧺"]

    static func icon(_ p: WayPoi) -> String {
        let m: String?
        switch p.group {
        case "sight": m = sightIcon[p.label]
        case "food": m = foodIcon[p.label]
        default: m = serviceIcon[p.kind]
        }
        return m ?? catIcon[p.group] ?? "📍"
    }

    static func maxOffM(_ group: String) -> Double {
        switch group {
        case "sight": return 800
        case "food": return 250
        default: return 2000
        }
    }

    static func onRoute(_ pois: [WayPoi], line: RouteLine) -> [WayPoi] {
        pois.compactMap { p in
            guard let k = line.km(of: .init(latitude: p.lat, longitude: p.lon), maxOffM: maxOffM(p.group)) else { return nil }
            var q = p
            q.km = k
            return q
        }.sorted { $0.km < $1.km }
    }
}

extension Api {
    static func tripWay(_ id: String) async -> (pois: [WayPoi], pause: String) {
        guard let obj = try? await send(request("api/trips/\(id)/way")) else { return ([], "auto") }
        let arr = obj["pois"] as? [[String: Any]] ?? []
        return (arr.compactMap(WayPoi.init), obj["pause"] as? String ?? "auto")
    }
}
