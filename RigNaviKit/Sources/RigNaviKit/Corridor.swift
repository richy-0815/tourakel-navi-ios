import Foundation

public struct Corridor: Sendable {
    let ring: [[Double]]
    let holes: [[[Double]]]

    public init(ring: [[Double]], holes: [[[Double]]] = []) {
        self.ring = ring
        self.holes = holes
    }

    public func contains(lat: Double, lon: Double) -> Bool {
        Self.inRing(ring, lat, lon) && !holes.contains { Self.inRing($0, lat, lon) }
    }

    private static func inRing(_ ring: [[Double]], _ lat: Double, _ lon: Double) -> Bool {
        guard ring.count >= 4 else { return false }
        var inside = false
        var j = ring.count - 1
        for i in ring.indices {
            let (xi, yi, xj, yj) = (ring[i][0], ring[i][1], ring[j][0], ring[j][1])
            if (yi > lat) != (yj > lat), lon < (xj - xi) * (lat - yi) / (yj - yi) + xi { inside.toggle() }
            j = i
        }
        return inside
    }
}
