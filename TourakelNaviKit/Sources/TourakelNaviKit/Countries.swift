import Foundation

public struct Countries: Sendable {
    private struct Poly: Sendable {
        let cc: String
        let rings: [[SIMD2<Double>]]
        let min: SIMD2<Double>
        let max: SIMD2<Double>
    }

    private struct File: Decodable { let countries: [String: [[[[Double]]]]] }

    private let polys: [Poly]

    public init(data: Data) throws {
        var out: [Poly] = []
        for (cc, ps) in try JSONDecoder().decode(File.self, from: data).countries {
            for p in ps {
                let rings = p.map { $0.compactMap { $0.count >= 2 ? SIMD2($0[0], $0[1]) : nil } }
                guard let ext = rings.first, let first = ext.first else { continue }
                var lo = first, hi = first
                for q in ext { lo = pointwiseMin(lo, q); hi = pointwiseMax(hi, q) }
                out.append(Poly(cc: cc, rings: rings, min: lo, max: hi))
            }
        }
        polys = out
    }

    private static func inside(_ r: [SIMD2<Double>], _ x: Double, _ y: Double) -> Bool {
        var c = false
        var j = r.count - 1
        for i in r.indices {
            let a = r[i], b = r[j]
            if (a.y > y) != (b.y > y), x < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x { c.toggle() }
            j = i
        }
        return c
    }

    public func at(lat: Double, lon: Double) -> String? {
        polys.first { p in
            lon >= p.min.x && lon <= p.max.x && lat >= p.min.y && lat <= p.max.y && Self.inside(p.rings[0], lon, lat)
                && !p.rings.dropFirst().contains { Self.inside($0, lon, lat) }
        }?.cc
    }
}

public struct CountryTracker: Sendable {
    public private(set) var current: String?
    private var candidate: String?

    public init() {}

    @discardableResult
    public mutating func update(_ cc: String?) -> String? {
        if cc == current { candidate = nil; return current }
        if current == nil { current = cc; return current }
        if cc != nil, cc == candidate { current = cc; candidate = nil } else { candidate = cc }
        return current
    }
}
