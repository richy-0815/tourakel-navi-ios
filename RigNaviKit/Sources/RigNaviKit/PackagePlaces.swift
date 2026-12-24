import Foundation

public struct PackagePlace: Equatable, Sendable {
    public let name: String
    public let lat: Double
    public let lon: Double

    public init(name: String, lat: Double, lon: Double) {
        (self.name, self.lat, self.lon) = (name, lat, lon)
    }
}

public struct PackagePlaces: Sendable {
    private struct Stage: Decodable { let to: String; let lat: Double; let lon: Double }
    private struct Poi: Decodable { let label: String?; let name: String?; let lat: Double; let lon: Double; let km: Double }
    private struct Reise: Decodable { let stages: [Stage]?; let pois: [Poi]? }

    private let stages: [PackagePlace]
    private let pois: [(PackagePlace, String)]

    public init?(reiseJSON: Data) {
        guard let r = try? JSONDecoder().decode(Reise.self, from: reiseJSON) else { return nil }
        stages = (r.stages ?? []).map { PackagePlace(name: $0.to, lat: $0.lat, lon: $0.lon) }
        pois = (r.pois ?? []).map { p in
            let name = (p.name ?? "").trimmingCharacters(in: .whitespaces).isEmpty
                ? "\(p.label ?? "") (km \(Int(p.km)))" : p.name!
            return (PackagePlace(name: name, lat: p.lat, lon: p.lon), "\(p.name ?? "") \(p.label ?? "")")
        }
    }

    private static func norm(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
    }

    public func search(_ q: String, limit: Int = 10) -> [PackagePlace] {
        let needle = Self.norm(q.trimmingCharacters(in: .whitespaces))
        guard !needle.isEmpty else { return [] }
        let hits = stages.filter { Self.norm($0.name).contains(needle) }
            + pois.filter { Self.norm($0.1).contains(needle) }.map(\.0)
        var seen = Set<String>()
        return Array(hits.filter { seen.insert($0.name).inserted }.prefix(limit))
    }
}
