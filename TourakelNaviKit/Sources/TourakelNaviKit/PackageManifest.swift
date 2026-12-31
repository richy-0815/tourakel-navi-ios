import Foundation

public struct TripVehicle: Codable, Equatable, Sendable {
    public var height = 3.2
    public var width = 2.35
    public var length = 7.5
    public var weight = 3.5
    public var axle = 2.5
    public var vmax = 100.0
    public var tank = 90.0
    public var consumption = 12.0
    public var trailer = false
    public var zgg: Double?
    public var tempo100 = false

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = TripVehicle()
        height = try c.decodeIfPresent(Double.self, forKey: .height) ?? d.height
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? d.width
        length = try c.decodeIfPresent(Double.self, forKey: .length) ?? d.length
        weight = try c.decodeIfPresent(Double.self, forKey: .weight) ?? d.weight
        axle = try c.decodeIfPresent(Double.self, forKey: .axle) ?? d.axle
        vmax = try c.decodeIfPresent(Double.self, forKey: .vmax) ?? d.vmax
        tank = try c.decodeIfPresent(Double.self, forKey: .tank) ?? d.tank
        consumption = try c.decodeIfPresent(Double.self, forKey: .consumption) ?? d.consumption
        trailer = try c.decodeIfPresent(Bool.self, forKey: .trailer) ?? d.trailer
        zgg = try c.decodeIfPresent(Double.self, forKey: .zgg)
        tempo100 = try c.decodeIfPresent(Bool.self, forKey: .tempo100) ?? d.tempo100
    }
}

public struct FileEntry: Codable, Equatable, Sendable {
    public let name: String
    public let size: Int64
    public let sha256: String

    public init(name: String, size: Int64, sha256: String) {
        self.name = name
        self.size = size
        self.sha256 = sha256
    }
}

public enum PackageError: LocalizedError, Equatable {
    case formatTooNew(Int)
    case corrupt(String)
    case noSpace(missing: Int64)
    case incomplete

    public var errorDescription: String? {
        switch self {
        case let .formatTooNew(f): return "Paketformat \(f) ist neuer als diese App – bitte Tourakel Navi aktualisieren."
        case let .corrupt(name): return "Paketdatei \(name) ist beschädigt."
        case let .noSpace(missing):
            return String(format: "Zu wenig Speicher: %.1f GB fehlen.", locale: Locale(identifier: "de_DE"), Double(missing) / 1e9)
        case .incomplete: return "Paket unvollständig oder beschädigt."
        }
    }
}

public struct PackageManifest: Codable, Equatable, Sendable {
    public static let format = 1

    public let format: Int
    public let tripId: String
    public let name: String
    public let built: String
    public let vehicle: TripVehicle
    public let polygon: [[Double]]
    public let files: [FileEntry]
    public let dataDates: [String: String]
    public let holes: [[[Double]]]
    public let mode: String
    public let legModes: [String]
    public let avoidToll: Bool
    public let avoidFerry: Bool
    public let prefer: String
    public let legPrefers: [String]

    enum CodingKeys: String, CodingKey {
        case format, name, built, vehicle, polygon, files, holes, mode, prefer
        case tripId = "trip_id", dataDates = "data_dates", legModes = "leg_modes", legPrefers = "leg_prefers"
        case avoidToll = "avoid_toll", avoidFerry = "avoid_ferry"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decode(Int.self, forKey: .format)
        tripId = try c.decode(String.self, forKey: .tripId)
        name = try c.decode(String.self, forKey: .name)
        built = try c.decode(String.self, forKey: .built)
        vehicle = try c.decode(TripVehicle.self, forKey: .vehicle)
        polygon = try c.decode([[Double]].self, forKey: .polygon)
        files = try c.decode([FileEntry].self, forKey: .files)
        dataDates = try c.decodeIfPresent([String: String].self, forKey: .dataDates) ?? [:]
        holes = try c.decodeIfPresent([[[Double]]].self, forKey: .holes) ?? []
        mode = try c.decodeIfPresent(String.self, forKey: .mode) ?? "fast"
        legModes = try c.decodeIfPresent([String].self, forKey: .legModes) ?? []
        avoidToll = try c.decodeIfPresent(Bool.self, forKey: .avoidToll) ?? false
        avoidFerry = try c.decodeIfPresent(Bool.self, forKey: .avoidFerry) ?? false
        prefer = LegSetting.prefer(try c.decodeIfPresent(String.self, forKey: .prefer))
        legPrefers = try c.decodeIfPresent([String].self, forKey: .legPrefers) ?? []
    }

    public static func parse(_ data: Data) throws -> PackageManifest {
        let m = try JSONDecoder().decode(PackageManifest.self, from: data)
        if m.format > format { throw PackageError.formatTooNew(m.format) }
        return m
    }
}
