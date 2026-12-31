import Foundation

public struct LegSetting: Equatable, Hashable, Sendable {
    public var avoid: Bool
    public var short: Bool

    public init(avoid: Bool, short: Bool = false) { (self.avoid, self.short) = (avoid, short) }

    public static let prefers = ["std", "fast", "short", "eco", "balanced"]
    public static let label = ["std": "Standard", "fast": "Schnellste", "short": "Kürzeste", "eco": "Spritsparend",
                               "balanced": "Ausgewogen"]

    public static func prefer(_ v: String?) -> String { v.flatMap { prefers.contains($0) ? $0 : nil } ?? "std" }

    public static func preferLine(_ stops: [(name: String, prefer: String?)]) -> String? {
        let p = stops.map { prefer($0.prefer) }
        if p.allSatisfy({ $0 == "std" }) { return nil }
        if Set(p).count == 1 { return "Route bevorzugt: \(label[p[0]] ?? p[0]) (aus der Reise)" }
        return "Route bevorzugt: " + stops.indices.filter { p[$0] != "std" }
            .map { "bis \(stops[$0].name) \(label[p[$0]] ?? p[$0])" }.joined(separator: ", ")
    }
}

public final class LegModes: @unchecked Sendable {
    public struct Leg: Equatable, Sendable {
        public let mode: String?
        public let prefer: String?
        public init(mode: String?, prefer: String?) { (self.mode, self.prefer) = (mode, prefer) }
    }

    private let lock = NSLock()
    private var legs: [Leg] = []

    public init() {}

    public func set(_ legs: [Leg]) { lock.withLock { self.legs = legs } }

    public func groups<T>(_ items: [T], avoidDefault: Bool) -> [(LegSetting, [T])] {
        let all = lock.withLock { legs }
        let known: [Leg?] = items.count <= all.count ? all.suffix(items.count).map { $0 } : Array(repeating: nil, count: items.count)
        var out: [(LegSetting, [T])] = []
        for (i, w) in items.enumerated() {
            let l = known[i]
            let s = LegSetting(avoid: l?.mode.map { $0 == "noway" } ?? avoidDefault,
                               short: LegSetting.prefer(l?.prefer) == "short")
            if let last = out.last, last.0 == s { out[out.count - 1].1.append(w) } else { out.append((s, [w])) }
        }
        return out
    }
}

public enum TripLegs {
    public struct Point: Sendable {
        public let halt: Bool
        public let prefer: String?
        public init(halt: Bool, prefer: String?) { (self.halt, self.prefer) = (halt, prefer) }
    }

    public static func prefers(_ points: [Point], trip: String?) -> [String] {
        let tripPrefer = LegSetting.prefer(trip)
        var out = Array(repeating: tripPrefer, count: points.count)
        var end = points.count - 1
        guard end > 0 else { return out }
        var i = end
        while i > 0 {
            if points[i].halt || i == points.count - 1 { end = i }
            let p = points[end].prefer
            out[i] = LegSetting.prefers.contains(p ?? "") ? p! : tripPrefer
            i -= 1
        }
        return out
    }
}
