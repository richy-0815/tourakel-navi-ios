import Foundation

public struct CostingVehicle: Equatable, Sendable {
    public var height, width, length, weight, axle: Double
    public var vmax: Int
    public var trailer: Bool
    public var avoidMotorway: Bool
    public var avoidToll: Bool
    public var avoidFerry: Bool

    public init(height: Double, width: Double, length: Double, weight: Double, axle: Double, vmax: Int, trailer: Bool,
                avoidMotorway: Bool, avoidToll: Bool = false, avoidFerry: Bool = false) {
        (self.height, self.width, self.length, self.weight, self.axle) = (height, width, length, weight, axle)
        (self.vmax, self.trailer, self.avoidMotorway) = (vmax, trailer, avoidMotorway)
        (self.avoidToll, self.avoidFerry) = (avoidToll, avoidFerry)
    }
}

public enum VehicleCosting {
    static let navKeys: Set<String> = ["locations", "format", "banner_instructions", "voice_instructions",
                                       "directions_options", "alternates", "roundabout_exits", "id", "filters",
                                       "linear_references"]

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { min(max(v, lo), hi) }

    public static func of(_ v: CostingVehicle, short: Bool = false) -> (costing: String, options: [String: Any]) {
        let weight = clamp(v.weight, 1, 40)
        let truck = !(weight <= 3.5 && !v.trailer)
        var o: [String: Any] = [
            "height": clamp(v.height, 1.5, 5),
            "width": clamp(v.width, 1, 4),
            "top_speed": Int(clamp(Double(v.vmax), 40, 130)),
            "exclude_unpaved": true,
            "use_highways": v.avoidMotorway ? 0.0 : 1.0,
        ]
        if v.avoidToll { o["use_tolls"] = 0.0 }
        if v.avoidFerry { o["use_ferry"] = 0.0 }
        if short { o["use_distance"] = 1.0 }
        if truck {
            o["length"] = clamp(v.length, 3, 25)
            o["weight"] = weight
            o["axle_load"] = clamp(v.axle, 0.5, 12)
            o["hazmat"] = false
        }
        return (truck ? "truck" : "auto", o)
    }

    public static func offlineBody(ferrostarBody: Data, vehicle: CostingVehicle, short: Bool = false) throws -> Data {
        let src = (try JSONSerialization.jsonObject(with: ferrostarBody) as? [String: Any]) ?? [:]
        let (costing, opts) = of(vehicle, short: short)
        var out = src.filter { navKeys.contains($0.key) }
        out["costing"] = costing
        out["costing_options"] = [costing: opts]
        out["units"] = "kilometers"
        out["language"] = "de-DE"
        return try JSONSerialization.data(withJSONObject: out)
    }
}
