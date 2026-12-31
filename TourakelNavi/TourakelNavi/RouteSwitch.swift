import FerrostarCore
import FerrostarCoreFFI
import Foundation
import TourakelNaviKit

final class RouteSwitch: CustomRouteProvider, @unchecked Sendable {
    private let store: PackageStore
    private let server: ServerRouteProvider
    private let adapter: RouteAdapter
    private let lock = NSLock()
    private var router: OfflineRouter?
    private var _navigating = false

    var onResult: (@Sendable (RouteSource?, String?) -> Void)?

    var navigating: Bool {
        get { lock.withLock { _navigating } }
        set { lock.withLock { _navigating = newValue } }
    }

    var lezNote: String? { server.lastLezNote }

    let legModes = LegModes()

    init(store: PackageStore, server: ServerRouteProvider) {
        self.store = store
        self.server = server
        do {
            let provider = try WellKnownRouteProvider
                .valhalla(endpointUrl: "http://paket.invalid/route", profile: "auto")
                .withJsonOptions(options: ["units": "kilometers", "language": "de-DE"])
            adapter = try RouteAdapter.fromWellKnownRouteProvider(wellKnownRouteProvider: provider)
        } catch {
            fatalError("Valhalla-Adapter nicht erzeugbar: \(error)")
        }
    }

    func getRoutes(userLocation: UserLocation, waypoints: [Waypoint]) async throws -> [Route] {
        let groups = legModes.groups(waypoints, avoidDefault: AppSettings.snapshot().0.avoidMotorway)
        guard groups.count > 1 else {
            return try await routeGroup(userLocation, waypoints, groups.first?.0 ?? LegSetting(avoid: false))
        }
        var start = userLocation
        var parts: [Route] = []
        for (leg, wps) in groups {
            guard let r = try await routeGroup(start, wps, leg).first, let last = wps.last else {
                return try fail(RouteChoice.msgNoRoute)
            }
            parts.append(r)
            start = UserLocation(coordinates: last.coordinate, horizontalAccuracy: 5, courseOverGround: nil,
                                 timestamp: Date(), speed: nil)
        }
        NSLog("Route aus %d Abschnitten zusammengesetzt", parts.count)
        return [RouteMerge.merge(parts)]
    }

    private func routeGroup(_ userLocation: UserLocation, _ waypoints: [Waypoint], _ leg: LegSetting) async throws -> [Route] {
        let pkg = store.active()
        let c = userLocation.coordinates
        let inside = pkg.map { Corridor(ring: $0.manifest.polygon, holes: $0.manifest.holes).contains(lat: c.lat, lon: c.lng) } ?? false
        if let pkg, RouteChoice.source(active: true, inside: inside) == .package {
            do {
                return ok(try await offline(pkg, userLocation, waypoints, leg), .package)
            } catch is CancellationError where Task.isCancelled {
                throw CancellationError()
            } catch {
                NSLog("Paket-Route fehlgeschlagen: %@", String(describing: error))
                if !NetworkState.shared.isOnline { return try fail(RouteChoice.msgNoRoute) }
            }
        }
        do {
            return ok(try await server.getRoutes(userLocation: userLocation, waypoints: waypoints, leg: leg), .server)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if NetworkState.shared.isOnline {
                onResult?(nil, error.localizedDescription)
                throw error
            }
            return try fail(RouteChoice.failureMessage(hasPackage: pkg != nil, navigating: navigating))
        }
    }

    private func offline(_ pkg: ActivePackage, _ loc: UserLocation, _ wps: [Waypoint], _ leg: LegSetting) async throws -> [Route] {
        guard case let .httpPost(_, _, body) = try adapter.generateRequest(userLocation: loc, waypoints: wps) else {
            throw ApiError(message: "Unerwartete Routen-Anfrage")
        }
        let r = routerFor(pkg)
        var veh = AppSettings.snapshot().0.costing
        veh.avoidMotorway = leg.avoid
        let raw = try await r.route(try VehicleCosting.offlineBody(ferrostarBody: body, vehicle: veh, short: leg.short))
        let routes = try adapter.parseResponse(response: RouteJson.withRoadRefs(raw))
        guard !routes.isEmpty else { throw ApiError(message: RouteChoice.msgNoRoute) }
        return routes
    }

    private func routerFor(_ pkg: ActivePackage) -> OfflineRouter {
        lock.withLock {
            if let r = router, r.pkg == pkg, !r.broken { return r }
            router?.close()
            let r = OfflineRouter(pkg: pkg)
            router = r
            return r
        }
    }

    private func ok(_ r: [Route], _ s: RouteSource) -> [Route] {
        onResult?(s, nil)
        return r
    }

    private func fail(_ msg: String) throws -> [Route] {
        onResult?(nil, msg)
        throw ApiError(message: msg)
    }
}
