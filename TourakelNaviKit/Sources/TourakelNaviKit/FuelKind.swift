import Foundation

public enum FuelKind: String, Sendable {
    case diesel, e5, e10

    public static func of(fuel: String?, octane: String?) -> FuelKind? {
        switch fuel {
        case "petrol": return octane == "e10" ? .e10 : .e5
        case "gas", "electric": return nil
        default: return .diesel
        }
    }

    public var label: String {
        switch self {
        case .diesel: return "Diesel"
        case .e5: return "Super E5"
        case .e10: return "Super E10"
        }
    }

    public func body(stations: [[Any]]) -> [String: Any] {
        self == .diesel ? ["stations": stations] : ["stations": stations, "kind": rawValue]
    }
}

public struct FuelPrice: Equatable, Sendable {
    public let eur: Double?
    public let product: String?
    public let cc: String?
    public let open: Bool?
    public let source: String?

    public init?(_ o: [String: Any], kind: FuelKind) {
        eur = (o["price"] as? NSNumber)?.doubleValue ?? (kind == .diesel ? (o["diesel"] as? NSNumber)?.doubleValue : nil)
        if eur == nil && o["out"] as? Bool != true { return nil }
        product = o["product"] as? String
        cc = o["cc"] as? String
        open = o["open"] as? Bool
        source = o["src"] as? String
    }
}
