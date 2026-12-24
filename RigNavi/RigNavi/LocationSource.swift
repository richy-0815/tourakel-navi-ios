import CoreLocation
import FerrostarCore
import FerrostarCoreFFI
import Foundation

final class LocationSource: LocationProviding {
    static let initial = CLLocation(latitude: 52.5163, longitude: 13.3777)

    private let device = CoreLocationProvider(activityType: .automotiveNavigation, allowBackgroundLocationUpdates: true)
    private let simulated: SimulatedLocationProvider

    private(set) var simulating = false

    init() {
        simulated = SimulatedLocationProvider(location: Self.initial)
        simulated.warpFactor = 2
    }

    private var current: LocationProviding { simulating ? simulated : device }

    var delegate: LocationManagingDelegate? {
        get { current.delegate }
        set { current.delegate = newValue }
    }

    var authorizationStatus: CLAuthorizationStatus { current.authorizationStatus }
    var lastLocation: UserLocation? { current.lastLocation }
    var lastHeading: Heading? { current.lastHeading }

    func startUpdating() { current.startUpdating() }
    func stopUpdating() { current.stopUpdating() }

    var authorized: Bool {
        device.authorizationStatus == .authorizedWhenInUse || device.authorizationStatus == .authorizedAlways
    }

    func setSimulating(_ on: Bool) {
        guard on != simulating else { return }
        let d = current.delegate
        current.stopUpdating()
        if on, let here = device.lastLocation {
            simulated.lastLocation = here
        }
        simulating = on
        current.delegate = d
        current.startUpdating()
    }

    func prepare(route: Route) throws {
        guard simulating, let first = route.geometry.first else { return }
        simulated.lastLocation = UserLocation(clCoordinateLocation2D: first.clLocationCoordinate2D)
        try simulated.setSimulatedRoute(route, resampleDistance: 5)
    }
}
