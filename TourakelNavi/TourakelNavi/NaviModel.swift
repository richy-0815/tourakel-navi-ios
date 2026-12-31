import Combine
import CoreLocation
import FerrostarCore
import FerrostarCoreFFI
import FerrostarMapLibreUI
import Foundation
import MapLibre
import MapLibreSwiftUI
import TourakelNaviKit
import UIKit

@MainActor
final class NaviModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case loading
        case preview
        case navigating
    }

    @Published var phase: Phase = .idle
    @Published var destination: Place?
    @Published var via: [Place] = []
    @Published var routes: [Route] = []
    @Published var camera: MapViewCamera = .trackUserLocation(zoom: 13)
    @Published var navState: NavigationState?
    @Published var error: String?
    @Published var simulate = false {
        didSet { location.setSimulating(simulate) }
    }

    @Published private(set) var muted = false
    @Published private(set) var routeSource: RouteSource?

    private var tripId: String?
    private var tripPause = "auto"
    private var wayAll: [WayPoi] = []
    @Published private(set) var way: [WayPoi] = []
    @Published private(set) var stayPlan: StayPlan?
    @Published private(set) var stayHere: (StayStop, Date)?
    private var lastRemaining: Int?

    let location = LocationSource()
    let extras = RouteExtras()
    let border = BorderHint()
    private var extrasRoute: (km: Double, secPerKm: Double) = (0, 60)
    private var lastPriceCheck = Date.distantPast
    let core: FerrostarCore
    private let routeProvider = RouteSwitch(store: PackageCenter.shared.store, server: ServerRouteProvider())
    private var bag = Set<AnyCancellable>()

    init() {
        let config = SwiftNavigationControllerConfig(
            waypointAdvance: .waypointWithinRange(100.0),
            stepAdvanceCondition: stepAdvanceDistanceEntryAndExit(
                distanceToEndOfStep: 30,
                distanceAfterEndOfStep: 5,
                minimumHorizontalAccuracy: 32
            ),
            arrivalStepAdvanceCondition: stepAdvanceDistanceToEndOfStep(distance: 10, minimumHorizontalAccuracy: 32),
            routeDeviationTracking: .staticThreshold(minimumHorizontalAccuracy: 15, maxAcceptableDeviation: 60),
            snappedLocationCourseFiltering: .snapToRoute
        )
        core = FerrostarCore(
            customRouteProvider: routeProvider,
            locationProvider: location,
            navigationControllerConfig: config,
            spokenInstructionObserver: SpokenInstructionObserver(synthesizer: GermanSpeech(), isMuted: false)
        )

        routeProvider.onResult = { [weak self] source, message in
            DispatchQueue.main.async {
                guard let self else { return }
                if let source { self.routeSource = source }
                if let message { self.error = message }
            }
        }
        core.$state.receive(on: DispatchQueue.main).sink { [weak self] in
            self?.navState = $0
            self?.refreshPricesWhileDriving()
            self?.trackStay()
            self?.trackBorder()
        }.store(in: &bag)
        extras.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &bag)
        border.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &bag)
        border.load()
        core.spokenInstructionObserver.$isMuted.receive(on: DispatchQueue.main).sink { [weak self] in self?.muted = $0 }
            .store(in: &bag)

        location.startUpdating()
        #if DEBUG
        SelfTest.runIfRequested(routeProvider)
        SelfTest.runExtras()
        #endif
    }

    var here: CLLocationCoordinate2D? { location.lastLocation?.coordinates.clLocationCoordinate2D }

    func choose(_ place: Place, via: [Place] = [], tripId: String? = nil) {
        destination = place
        self.via = via
        self.tripId = tripId
        wayAll = []
        way = []
        tripPause = "auto"
        Task {
            if let tripId {
                let (pois, pause) = await Api.tripWay(tripId)
                wayAll = pois
                tripPause = pause
            }
            await loadRoutes()
        }
    }

    func loadRoutes() async {
        guard let destination else { return }
        guard let start = location.lastLocation else {
            error = "Noch kein Standort – GPS freigeben oder Simulation einschalten."
            return
        }
        error = nil
        phase = .loading
        routeProvider.legModes.set((via + [destination]).map { LegModes.Leg(mode: $0.legMode, prefer: $0.prefer) })
        do {
            let found = try await core.getRoutes(
                initialLocation: start,
                waypoints: (via + [destination]).map {
                    Waypoint(coordinate: GeographicCoordinate(cl: $0.coordinate), kind: .break)
                }
            )
            routes = found
            phase = .preview
            if let first = found.first {
                showOverview(first)
                extrasRoute = (first.distance / 1000, first.totalDuration / max(0.1, first.distance / 1000))
                extras.load(route: first, vehicle: AppSettings.shared.vehicle)
                way = WayList.onRoute(wayAll, line: RouteLine(first.geometry.map(\.clLocationCoordinate2D)))
            }
        } catch {
            self.error = error.localizedDescription
            phase = .idle
        }
    }

    func addStop(_ place: Place) {
        guard let destination, let route = routes.first else {
            choose(place)
            return
        }
        let wasNavigating = phase == .navigating
        var stops = via
        if wasNavigating, let remaining = navState?.remainingWaypoints {
            stops = stops.filter { v in
                remaining.contains { w in
                    CLLocation(latitude: w.coordinate.lat, longitude: w.coordinate.lng)
                        .distance(from: CLLocation(latitude: v.coordinate.latitude, longitude: v.coordinate.longitude)) < 150
                }
            }
        }
        let geom = route.geometry
        func along(_ c: CLLocationCoordinate2D) -> Int {
            var best = 0, bestD = Double.greatestFiniteMagnitude
            for (i, g) in geom.enumerated() {
                let d = (g.lat - c.latitude) * (g.lat - c.latitude) + (g.lng - c.longitude) * (g.lng - c.longitude)
                if d < bestD { bestD = d; best = i }
            }
            return best
        }
        let at = along(place.coordinate)
        let pos = stops.firstIndex { along($0.coordinate) > at } ?? stops.count
        stops.insert(place, at: pos)
        if wasNavigating {
            core.stopNavigation()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        self.via = stops
        self.destination = destination
        Task {
            await loadRoutes()
            if wasNavigating && phase == .preview { start() }
        }
    }

    func start() {
        guard let route = routes.first else { return }
        do {
            try location.prepare(route: route)
            try core.startNavigation(route: route)
            stayPlan = StayPlan(stops: via.map { StayStop(name: $0.short, lat: $0.coordinate.latitude, lon: $0.coordinate.longitude, stayMin: $0.stay) },
                                pause: tripId == nil ? nil : tripPause, stageKm: nil)
            stayHere = nil
            lastRemaining = nil
            camera = .automotiveNavigation()
            phase = .navigating
            routeProvider.navigating = true
            UIApplication.shared.isIdleTimerDisabled = true
        } catch {
            self.error = error.localizedDescription
        }
    }

    func stop() {
        core.stopNavigation()
        routeProvider.navigating = false
        routeSource = nil
        extras.clear()
        routes = []
        destination = nil
        via = []
        tripId = nil
        wayAll = []
        way = []
        stayPlan = nil
        stayHere = nil
        phase = .idle
        camera = .trackUserLocation(zoom: 13)
        UIApplication.shared.isIdleTimerDisabled = false
    }

    var doneKm: Double {
        guard phase == .navigating, let rest = navState?.currentProgress?.distanceRemaining else { return 0 }
        return max(0, extrasRoute.km - rest / 1000)
    }

    var secPerKm: Double { extrasRoute.secPerKm }

    var wayNext: [WayPoi] {
        ["sight", "food"].compactMap { g in way.first { $0.group == g && $0.km >= doneKm - 0.3 } }
    }

    private var openVia: [StayStop] {
        guard let plan = stayPlan else { return [] }
        guard let n = navState?.remainingWaypoints?.count else { return plan.stops }
        return Array(plan.stops.suffix(max(0, n - 1)))
    }

    var stayResult: StayResult? {
        guard phase == .navigating, let plan = stayPlan, let p = navState?.currentProgress else { return nil }
        let restKm = p.distanceRemaining / 1000
        let line = RouteLine(routes.first?.geometry.map(\.clLocationCoordinate2D) ?? [])
        let total = line.lengthKm
        let done = max(0, total - restKm)
        let mean = restKm > 0 ? p.durationRemaining / restKm : 0
        let open = openVia.map { v -> (StayStop, Double?) in
            (v, line.km(of: .init(latitude: v.lat, longitude: v.lon), maxOffM: 300, fromKm: done).map { ($0 - done) * mean })
        }
        let left = stayHere.map { max(0, $0.1.addingTimeInterval(Double($0.0.stayMin) * 60).timeIntervalSinceNow) } ?? 0
        return StayEta.compute(now: Date(), plan: StayPlan(stops: plan.stops, pause: plan.pause, stageKm: plan.stageKm ?? extrasRoute.km),
                               open: open, restDriveS: p.durationRemaining, restKm: restKm, totalKm: total, stayLeftS: left)
    }

    private func trackStay() {
        guard phase == .navigating, let plan = stayPlan else { return }
        let n = navState?.remainingWaypoints?.count
        if let prev = lastRemaining, let n, n < prev, let passed = plan.stops[safe: plan.stops.count - (prev - 1)] {
            stayHere = passed.stayMin > 0 ? (passed, Date()) : nil
        }
        lastRemaining = n
        if let (s, at) = stayHere {
            let over = Date() > at.addingTimeInterval(Double(s.stayMin) * 60)
            let away = here.map { RouteLine.dist($0, .init(latitude: s.lat, longitude: s.lon)) > 300 } ?? false
            if over || away { stayHere = nil }
        }
    }

    private func trackBorder() {
        guard phase == .navigating, let here else { return }
        let v = AppSettings.shared.vehicle
        border.update(here, heavy: v.weight > 3.5, trailer: v.trailer)
    }

    var nextFuel: [FuelStop] { Array(extras.fuel.filter { $0.km >= doneKm - 0.3 }.prefix(3)) }
    var nextCamp: CampStop? { extras.camps.first { $0.km >= doneKm - 0.3 && $0.fits != "no" } }

    private func refreshPricesWhileDriving() {
        guard phase == .navigating, Date().timeIntervalSince(lastPriceCheck) > 120 else { return }
        lastPriceCheck = Date()
        let km = doneKm
        Task { await extras.refreshPrices(aheadOf: km) }
    }

    func toggleMute() { core.spokenInstructionObserver.toggleMute() }

    func recenter() { camera = .trackUserLocation(zoom: 13) }

    private func showOverview(_ route: Route) {
        let box = MLNCoordinateBounds(
            sw: route.bbox.sw.clLocationCoordinate2D,
            ne: route.bbox.ne.clLocationCoordinate2D
        )
        camera = .boundingBox(box, edgePadding: UIEdgeInsets(top: 120, left: 80, bottom: 260, right: 80))
    }
}

extension Route {
    var totalDuration: Double { steps.reduce(0) { $0 + $1.duration } }
}

enum Format {
    static func distance(_ meters: Double) -> String {
        meters >= 10000
            ? String(format: "%.0f km", meters / 1000)
            : meters >= 1000 ? String(format: "%.1f km", locale: Locale(identifier: "de_DE"), meters / 1000)
            : String(format: "%.0f m", meters)
    }

    static func duration(_ seconds: Double) -> String {
        let m = Int(seconds / 60)
        return m >= 60 ? "\(m / 60) h \(m % 60) min" : "\(m) min"
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
