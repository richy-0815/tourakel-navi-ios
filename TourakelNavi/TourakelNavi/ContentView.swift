import CoreLocation
import FerrostarCore
import FerrostarCoreFFI
import FerrostarMapLibreUI
import FerrostarSwiftUI
import MapLibre
import MapLibreSwiftDSL
import MapLibreSwiftUI
import TourakelNaviKit
import SwiftUI

struct ContentView: View {
    @StateObject private var model = NaviModel()
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var packages = PackageCenter.shared
    @Environment(\.colorScheme) private var colorScheme

    @State private var showSearch = false
    @State private var showSettings = false
    @State private var poiTab: PoiSheet.Tab?
    @State private var showTrips = false

    private var styleURL: URL {
        let dark = settings.nightMode == "dunkel" || (settings.nightMode == "auto" && colorScheme == .dark)
        if let offline = packages.styleURL(dark: dark) { return offline }
        return URL(string: dark ? "https://tiles.openfreemap.org/styles/dark"
            : "https://tiles.openfreemap.org/styles/liberty")!
    }

    var body: some View {
        DynamicallyOrientingNavigationView(
            styleURL: styleURL,
            camera: $model.camera,
            navigationState: model.navState,
            isMuted: model.muted,
            onTapMute: { model.toggleMute() },
            onTapExit: { model.stop() },
            makeMapContent: {
                for (index, route) in (model.phase == .preview ? model.routes : []).enumerated() {
                    RouteStyleLayer(
                        polyline: MLNPolylineFeature(coordinates: route.geometry.map(\.clLocationCoordinate2D)),
                        identifier: "preview-route-\(index)",
                        style: index == 0 ? ActiveRouteStyle() : TravelledRouteStyle()
                    )
                }
                if model.phase == .preview || model.phase == .navigating {
                    CircleStyleLayer(identifier: "route-fuel-dots", source: ShapeSource(identifier: "route-fuel") {
                        model.extras.fuel.map { MLNPointFeature(coordinate: $0.coordinate) as MLNShape }
                    })
                    .radius(5).color(.systemOrange).strokeWidth(1.5).strokeColor(.white)
                    CircleStyleLayer(identifier: "route-camp-dots", source: ShapeSource(identifier: "route-camps") {
                        model.extras.camps.filter { $0.fits != "no" }.map { MLNPointFeature(coordinate: $0.coordinate) as MLNShape }
                    })
                    .radius(6).color(UIColor(red: 0.09, green: 0.38, blue: 0.31, alpha: 1)).strokeWidth(1.5).strokeColor(.white)
                }
                if !model.via.isEmpty {
                    CircleStyleLayer(identifier: "via-pins", source: ShapeSource(identifier: "via") {
                        model.via.map { MLNPointFeature(coordinate: $0.coordinate) as MLNShape }
                    })
                    .radius(7).color(.white).strokeWidth(3).strokeColor(.systemRed)
                }
                if let dest = model.destination {
                    let source = ShapeSource(identifier: "destination") {
                        MLNPointFeature(coordinate: dest.coordinate)
                    }
                    CircleStyleLayer(identifier: "destination-pin", source: source)
                        .radius(9)
                        .color(.systemRed)
                        .strokeWidth(2)
                        .strokeColor(.white)
                }
            }
        )
        .unsafeMapViewControllerModifier { controller in
            controller.mapView.showsUserLocation = !model.simulate || model.phase == .navigating
        }
        .navigationViewInnerGrid(
            topCenter: {
                if let error = model.error {
                    NavigationUIBanner(severity: .error) { Text(error) }
                        .onTapGesture { model.error = nil }
                } else if model.phase == .loading {
                    NavigationUIBanner(severity: .loading) { Text("Route wird berechnet …") }
                } else if model.phase == .navigating, let b = model.border.banner {
                    VStack(spacing: 4) {
                        Text(b.title).font(.headline)
                        Text(b.text).font(.subheadline).multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                    .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
                    .onTapGesture { model.border.banner = nil }
                }
            },
            midLeading: {
                if model.phase == .navigating {
                    DriveExtrasCard(fuel: model.nextFuel, kind: model.extras.fuelKind, camp: model.nextCamp, doneKm: model.doneKm,
                                    stay: model.stayResult, stayHere: model.stayHere, wayNext: model.wayNext,
                                    onFuel: { poiTab = .fuel }, onCamps: { poiTab = .camps }, onWay: { poiTab = .way })
                }
            }
        )
        .overlay(alignment: .top) {
            if model.phase != .navigating {
                topBar.padding(.horizontal, 16).padding(.top, 8)
            }
        }
        .overlay(alignment: .bottom) {
            if model.phase == .preview, let route = model.routes.first {
                PreviewCard(route: route, destination: model.destination, via: model.via, vehicle: settings.vehicle, extras: model.extras,
                            onStart: { model.start() }, onCancel: { model.stop() }, onPois: { poiTab = $0 })
                    .padding(16)
                    .frame(maxWidth: 560)
            }
        }
        .sheet(isPresented: $showSearch) {
            SearchSheet { place in
                showSearch = false
                model.choose(place)
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(simulate: $model.simulate)
        }
        .sheet(isPresented: $showTrips) {
            TripsSheet { dest, via, tripId in
                showTrips = false
                if model.phase == .navigating { model.stop() }
                model.choose(dest, via: via, tripId: tripId)
            }
        }
        .sheet(item: $poiTab) { tab in
            PoiSheet(extras: model.extras, vehicle: settings.vehicle, doneKm: model.doneKm, secPerKm: model.secPerKm, way: model.way,
                     onGo: { place, kind in
                         poiTab = nil
                         if kind == .via {
                             model.addStop(place)
                         } else {
                             if model.phase == .navigating { model.stop() }
                             model.choose(place)
                         }
                     }, tab: tab)
        }
        .onAppear {
            if !settings.ready { showSettings = true }
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button { showSearch = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundColor(Look.green).font(.headline)
                    Text(model.destination?.short ?? "Wohin?")
                        .foregroundColor(model.destination == nil ? .secondary : .primary)
                        .lineLimit(1)
                    Spacer()
                    if model.destination != nil {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                            .onTapGesture { model.stop() }
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 14)
                .frame(maxWidth: 520)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().stroke(Look.green.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)

            if let source = model.routeSource, model.phase == .preview || model.phase == .navigating {
                Text(source == .package ? "📦 Paket" : "☁️ Server")
                    .font(.caption.bold())
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
            }

            if model.simulate {
                Label("Simulation", systemImage: "play.circle.fill")
                    .font(.caption.bold())
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(Color.orange.opacity(0.9), in: Capsule())
                    .foregroundColor(.white)
            }

            RoundIcon(systemName: "suitcase.fill") { showTrips = true }
            RoundIcon(systemName: "location.fill") { model.recenter() }
            RoundIcon(systemName: "gearshape.fill") { showSettings = true }
        }
    }
}

struct PreviewCard: View {
    let route: Route
    let destination: Place?
    let via: [Place]
    let vehicle: Vehicle
    @ObservedObject var extras: RouteExtras
    let onStart: () -> Void
    let onCancel: () -> Void
    let onPois: (PoiSheet.Tab) -> Void

    @State private var collapsed = false

    private var arrival: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "HH:mm"
        return f.string(from: Date().addingTimeInterval(route.totalDuration))
    }

    private var fuelText: String {
        if extras.loading { return "Tankstellen …" }
        let n = extras.fuel.count
        let low = extras.fuel.prefix(40).compactMap(\.price?.eur).min()
        return "\(n) Tankstellen" + (low.map { " · ab \(Format.euro($0))" } ?? "")
    }

    private var campText: String {
        if extras.loading { return "Plätze …" }
        let ok = extras.camps.filter { $0.fits != "no" }.count
        return "\(ok) passende Plätze"
    }

    private var stops: [Place] { via + (destination.map { [$0] } ?? []) }

    private var motorwayText: String {
        let avoid = stops.map { $0.legMode.map { $0 == "noway" } ?? vehicle.avoidMotorway }
        if Set(avoid).count > 1 { return " · Autobahn je Abschnitt" }
        return (avoid.first ?? vehicle.avoidMotorway) ? " · ohne Autobahn" : ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Capsule().fill(Color.secondary.opacity(0.35)).frame(width: 40, height: 5)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(.spring()) { collapsed.toggle() } }
            if collapsed {
                HStack(spacing: 12) {
                    Text("\(Format.duration(route.totalDuration)) · \(Format.distance(route.distance))")
                        .font(.headline)
                    Spacer()
                    Button(action: onStart) { Label("Los", systemImage: "location.north.line.fill").font(.headline) }
                        .buttonStyle(.borderedProminent).tint(Look.green)
                }
            } else {
                HStack(spacing: 12) {
                    IconBadge(systemName: "mappin.and.ellipse")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(destination?.short ?? "Ziel").font(.title2.bold()).lineLimit(1)
                        Text((via.isEmpty ? "" : "über \(via.map(\.short).joined(separator: ", ")) · ")
                             + vehicle.summary() + motorwayText)
                            .font(.footnote).foregroundColor(.secondary).lineLimit(1)
                        if let line = LegSetting.preferLine(stops.map { ($0.short, $0.prefer) }) {
                            Text(line).font(.footnote).foregroundColor(.secondary).lineLimit(2)
                        }
                    }
                    Spacer()
                    if let destination {
                        Link(destination: MapLinks.google(destination.coordinate)) {
                            Image(systemName: "map").font(.headline).foregroundColor(Look.green)
                                .frame(width: 36, height: 36).background(Look.greenSoft, in: Circle())
                        }
                        .accessibilityLabel("Ziel in Google Maps öffnen")
                    }
                    Button(action: onCancel) {
                        Image(systemName: "xmark").font(.headline).foregroundColor(.secondary)
                            .frame(width: 36, height: 36).background(Color.secondary.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: 22) {
                    StatView(value: arrival, label: "Ankunft", accent: true)
                    StatView(value: Format.duration(route.totalDuration), label: "Fahrzeit")
                    StatView(value: Format.distance(route.distance), label: "Strecke")
                }
                HStack(spacing: 10) {
                    ExtrasChip(systemName: "fuelpump.fill", text: fuelText) { onPois(.fuel) }
                    ExtrasChip(systemName: "box.truck.fill", text: campText) { onPois(.camps) }
                }
                Button(action: onStart) {
                    Label("Losfahren", systemImage: "location.north.line.fill")
                        .font(.title3.bold())
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .tint(Look.green)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 4)
    }
}

extension PoiSheet.Tab: Identifiable {
    var id: String { rawValue }
}

struct ExtrasChip: View {
    let systemName: String
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemName)
                Text(text).lineLimit(1)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundColor(Look.green)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Look.greenSoft, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct FuelPriceText: View {
    let price: FuelPrice?

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(price.map(Format.price) ?? "–").font(.subheadline.monospacedDigit())
            if let product = price?.product { Text(product).font(.caption2).foregroundColor(.orange).lineLimit(1) }
        }
    }
}

struct DriveExtrasCard: View {
    let fuel: [FuelStop]
    let kind: FuelKind?
    let camp: CampStop?
    let doneKm: Double
    var stay: StayResult? = nil
    var stayHere: (StayStop, Date)? = nil
    var wayNext: [WayPoi] = []
    let onFuel: () -> Void
    let onCamps: () -> Void
    var onWay: () -> Void = {}

    private static let hm: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let (s, at) = stayHere {
                Label("⏱ Aufenthalt \(s.name) · weiter um \(Self.hm.string(from: at.addingTimeInterval(Double(s.stayMin) * 60)))",
                      systemImage: "clock").font(.subheadline.bold())
            } else if let n = stay?.next {
                Label("\(n.stop.name) an \(Self.hm.string(from: n.arrive))" + (n.stop.stayMin > 0 ? " · weiter \(Self.hm.string(from: n.leave))" : ""),
                      systemImage: "mappin.circle").font(.subheadline.bold()).lineLimit(1)
            }
            if let r = stay, r.extraS >= 60 {
                Text("Ankunft mit Aufenthalten und Pausen: \(Self.hm.string(from: r.arrival))").font(.caption).foregroundColor(.secondary)
            }
            if stay != nil && (!fuel.isEmpty || camp != nil || !wayNext.isEmpty) { Divider() }
            if !fuel.isEmpty {
                Button(action: onFuel) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(kind.map { $0 == .diesel ? "Tankstellen" : "Tankstellen · \($0.label)" } ?? "Tankstellen", systemImage: "fuelpump.fill").font(.caption.bold()).foregroundColor(Look.green)
                        ForEach(fuel) { f in
                            HStack(spacing: 6) {
                                Text(Format.distance(max(0, f.km - doneKm) * 1000)).font(.subheadline.monospacedDigit().bold())
                                    .frame(minWidth: 58, alignment: .leading)
                                Text(f.brand.isEmpty ? f.name : f.brand).font(.subheadline).lineLimit(1)
                                Spacer(minLength: 4)
                                FuelPriceText(price: f.price)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            if !wayNext.isEmpty {
                Divider()
                Button(action: onWay) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("Unterwegs", systemImage: "safari").font(.caption.bold()).foregroundColor(Look.green)
                        ForEach(wayNext) { p in
                            HStack(spacing: 6) {
                                Text(Format.distance(max(0, p.km - doneKm) * 1000)).font(.subheadline.monospacedDigit().bold())
                                    .frame(minWidth: 58, alignment: .leading)
                                Text("\(WayList.icon(p)) \(p.title)").font(.subheadline).lineLimit(1)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            if let camp {
                Divider()
                Button(action: onCamps) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("Nächster Platz", systemImage: "box.truck.fill").font(.caption.bold()).foregroundColor(Look.green)
                        HStack(spacing: 6) {
                            Text(Format.distance(max(0, camp.km - doneKm) * 1000)).font(.subheadline.monospacedDigit().bold())
                            Text(camp.name).font(.subheadline).lineLimit(1)
                            FitBadge(fits: camp.fits)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(width: 290, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
        .opacity(fuel.isEmpty && camp == nil && stay?.next == nil && stayHere == nil && wayNext.isEmpty
                 && (stay?.extraS ?? 0) < 60 ? 0 : 1)
    }
}
