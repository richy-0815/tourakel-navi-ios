import FerrostarCoreFFI
import Foundation

enum RouteMerge {
    static func merge(_ parts: [Route]) -> Route {
        guard let first = parts.first else { preconditionFailure("RouteMerge ohne Teilrouten") }
        if parts.count == 1 { return first }
        var geometry = first.geometry
        var waypoints = first.waypoints
        for p in parts.dropFirst() {
            geometry += p.geometry.dropFirst()
            waypoints += p.waypoints.dropFirst()
        }
        let corners = parts.flatMap { [$0.bbox.sw, $0.bbox.ne] }
        let bbox = BoundingBox(
            sw: GeographicCoordinate(lat: corners.map(\.lat).min() ?? 0, lng: corners.map(\.lng).min() ?? 0),
            ne: GeographicCoordinate(lat: corners.map(\.lat).max() ?? 0, lng: corners.map(\.lng).max() ?? 0))
        return Route(geometry: geometry, bbox: bbox, distance: parts.reduce(0) { $0 + $1.distance },
                     waypoints: waypoints, steps: parts.flatMap(\.steps))
    }
}
