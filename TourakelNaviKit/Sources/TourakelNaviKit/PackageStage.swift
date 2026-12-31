import Foundation

public struct PackageStop: Equatable, Sendable {
    public let name: String
    public let lat: Double
    public let lon: Double
    public let stay: Int
    public let mode: String?
    public let prefer: String?

    public init(name: String, lat: Double, lon: Double, stay: Int, mode: String? = nil, prefer: String? = nil) {
        (self.name, self.lat, self.lon, self.stay) = (name, lat, lon, stay)
        (self.mode, self.prefer) = (mode, prefer)
    }
}

public struct PackageStage: Equatable, Sendable {
    public let n: Int
    public let from: String
    public let to: PackageStop
    public let via: [PackageStop]

    private struct Via: Decodable {
        let name: String; let lat: Double; let lon: Double; let stay: Int?; let mode: String?; let prefer: String?
    }
    private struct Stage: Decodable {
        let n: Int; let from: String; let to: String; let lat: Double; let lon: Double; let via: [Via]?
        let mode: String?; let prefer: String?
    }
    private struct Reise: Decodable { let stages: [Stage]? }

    public static func parse(reiseJSON: Data) -> [PackageStage] {
        guard let r = try? JSONDecoder().decode(Reise.self, from: reiseJSON) else { return [] }
        return (r.stages ?? []).map { s in
            PackageStage(n: s.n, from: s.from,
                         to: PackageStop(name: s.to, lat: s.lat, lon: s.lon, stay: 0, mode: s.mode, prefer: s.prefer),
                         via: (s.via ?? []).map {
                             PackageStop(name: $0.name, lat: $0.lat, lon: $0.lon, stay: $0.stay ?? 0, mode: $0.mode, prefer: $0.prefer)
                         })
        }
    }
}
