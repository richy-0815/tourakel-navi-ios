import SwiftUI
import TourakelNaviKit

enum GoKind { case destination, via }

struct PoiSheet: View {
    enum Tab: String, CaseIterable { case fuel = "Tankstellen", camps = "Plätze", way = "Unterwegs" }

    @ObservedObject var extras: RouteExtras
    let vehicle: Vehicle
    let doneKm: Double
    let secPerKm: Double
    var way: [WayPoi] = []
    let onGo: (Place, GoKind) -> Void

    @State var tab: Tab
    @State private var picked: FuelStop?
    @State private var onlyFitting = true
    @State private var wayCats: Set<String> = []
    @State private var pickedWay: WayPoi?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var fuelAhead: [FuelStop] { extras.fuel.filter { $0.km >= doneKm - 0.5 } }
    private var campsAhead: [CampStop] {
        extras.camps.filter { $0.km >= doneKm - 0.5 && (!onlyFitting || $0.fits != "no") }
    }

    var body: some View {
        NavigationStack {
            List {
                Picker("", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)

                if extras.loading {
                    HStack {
                        ProgressView()
                        Text("Lade Daten zur Strecke …").foregroundColor(.secondary)
                    }
                } else if let note = extras.note {
                    Text(note).foregroundColor(.secondary)
                }

                switch tab {
                case .fuel: fuelSection
                case .camps: campSection
                case .way: waySection
                }
            }
            .navigationTitle(tab == .fuel ? "Tankstellen an der Route" : tab == .camps ? "Plätze an der Route" : "Unterwegs entdecken")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } }
            }
            .refreshable { await extras.refreshPrices(aheadOf: doneKm) }
            .confirmationDialog(picked?.name ?? "Tankstelle", isPresented: Binding(get: { picked != nil },
                                                                                   set: { if !$0 { picked = nil } }),
                                titleVisibility: .visible) {
                if let f = picked {
                    Button("Tankstopp einfügen – danach weiter zum Ziel") { onGo(f.place, .via); dismiss() }
                    Button("Als neues Ziel – nur hierhin") { onGo(f.place, .destination); dismiss() }
                    Button("In Google Maps öffnen") { openURL(MapLinks.google(f.coordinate)) }
                    Button("In Apple Karten öffnen") { openURL(MapLinks.apple(f.coordinate, name: f.place.name)) }
                    Button("Abbrechen", role: .cancel) { picked = nil }
                }
            } message: {
                if let f = picked {
                    Text([f.price?.product, f.price.map(Format.price), f.hours.isEmpty ? nil : f.hours].compactMap { $0 }.joined(separator: " · "))
                }
            }
        }
    }

    @ViewBuilder private var waySection: some View {
        let shown = way.filter { $0.km >= doneKm - 0.5 && (wayCats.isEmpty || wayCats.contains($0.group)) }
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(WayList.cats, id: \.self) { c in
                        let on = wayCats.contains(c)
                        Button("\(WayList.catLabel[c] ?? c) (\(way.filter { $0.group == c }.count))") {
                            if on { wayCats.remove(c) } else { wayCats.insert(c) }
                        }
                        .buttonStyle(.bordered).tint(on ? Look.green : .secondary)
                    }
                }
            }
            .listRowBackground(Color.clear)
        }
        Section {
            if way.isEmpty {
                Text("Keine Orte – nur bei Etappen aus „Meine Reisen“ mit gespeicherter Analyse in Tourakel.").foregroundColor(.secondary)
            }
            ForEach(shown) { p in
                Button { pickedWay = p } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(WayList.icon(p)) \(p.title)").font(.headline)
                        Text([p.label == p.name || p.label.isEmpty ? nil : p.label,
                              "in \(Format.distance(max(0, p.km - doneKm) * 1000))",
                              p.off.map { "\(Int($0)) m abseits" }, p.hours.isEmpty ? nil : p.hours, p.wiki ? "Wikipedia" : nil]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        } footer: {
            Text("Sehenswertes bis 800 m, Einkehr bis 250 m, Service bis 2 km neben der Route – aus der gespeicherten Analyse in Tourakel.")
        }
        .confirmationDialog(pickedWay?.title ?? "Ort", isPresented: Binding(get: { pickedWay != nil }, set: { if !$0 { pickedWay = nil } }),
                            titleVisibility: .visible) {
            if let p = pickedWay {
                Button("Als Zwischenziel – danach weiter zum Ziel") { onGo(p.place, .via); dismiss() }
                Button("In Google Maps öffnen") { openURL(MapLinks.google(p.place.coordinate)) }
                Button("In Apple Karten öffnen") { openURL(MapLinks.apple(p.place.coordinate, name: p.title)) }
                Button("Abbrechen", role: .cancel) { pickedWay = nil }
            }
        }
    }

    @ViewBuilder private var fuelSection: some View {
        let list = fuelAhead
        let cheapest = list.prefix(30).compactMap(\.price?.eur).min()
        Section {
            ForEach(list) { f in
                Button { picked = f } label: {
                    FuelRow(fuel: f, distKm: f.km - doneKm, arrival: Date().addingTimeInterval(max(0, f.km - doneKm) * secPerKm),
                            cheapest: cheapest != nil && f.price?.eur == cheapest, priced: extras.fuelKind != nil)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Tankstelle antippen: als Tankstopp in die Route nehmen oder direkt hinfahren.")
                Text("Tankstellen höchstens 500 m neben der Route.")
                if let kind = extras.fuelKind {
                    Text("Preise für \(kind.label), für die nächsten 40, alle 10 Minuten neu – zum Aktualisieren nach unten ziehen.")
                } else {
                    Text("Für Gas und Elektro gibt es keine Preise.")
                }
                if let src = extras.priceSource { Text("Preise: \(src)") }
            }
        }
    }

    @ViewBuilder private var campSection: some View {
        Section {
            Toggle("Nur Plätze, in die wir passen", isOn: $onlyFitting).tint(Look.green)
        }
        Section {
            ForEach(campsAhead) { c in
                NavigationLink {
                    CampDetail(camp: c, vehicle: vehicle, extras: extras, onGo: { onGo($0, $1); dismiss() })
                } label: {
                    CampRow(camp: c, distKm: c.km - doneKm)
                }
            }
        } footer: {
            Text("Stell- und Campingplätze bis 3 km neben der Route (OpenStreetMap, Bewertungen von euch). „Prüfen“ heißt: Maße am Platz unbekannt.")
        }
    }
}

struct FuelRow: View {
    let fuel: FuelStop
    let distKm: Double
    let arrival: Date
    let cheapest: Bool
    var priced = true

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(systemName: "fuelpump.fill", size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(fuel.name).font(.headline).lineLimit(1)
                HStack(spacing: 6) {
                    Text("in \(Format.distance(max(0, distKm) * 1000)) · ca. \(Format.clock(arrival))")
                    if fuel.truck { Text("· Lkw") }
                    if fuel.offM > 150 { Text("· \(Int(fuel.offM)) m abseits") }
                }
                .font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let p = fuel.price {
                    if let eur = p.eur {
                        Text(Format.euro(eur)).font(.headline.monospacedDigit()).foregroundColor(cheapest ? Look.green : .primary)
                    } else {
                        Text("ausverkauft").font(.caption).foregroundColor(.secondary)
                    }
                    if let product = p.product {
                        Text(product).font(.caption2).foregroundColor(.orange).multilineTextAlignment(.trailing)
                    }
                    if p.open == false { Text("geschlossen").font(.caption2).foregroundColor(Look.danger) }
                    else if cheapest { Text("günstigste").font(.caption2).foregroundColor(Look.green) }
                } else if priced {
                    Text("kein Preis").font(.caption).foregroundColor(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct FitBadge: View {
    let fits: String
    private var t: String { fits == "ok" ? "passt" : fits == "no" ? "zu klein" : "prüfen" }
    private var c: Color { fits == "ok" ? Look.green : fits == "no" ? Look.danger : .orange }
    var body: some View {
        Text(t).font(.caption2.bold()).padding(.horizontal, 7).padding(.vertical, 3)
            .background(c.opacity(0.15), in: Capsule()).foregroundColor(c)
    }
}

struct CampRow: View {
    let camp: CampStop
    let distKm: Double

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(systemName: camp.kind == "camp_site" ? "tent.fill" : "box.truck.fill", size: 38)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(camp.name).font(.headline).lineLimit(1)
                    FitBadge(fits: camp.fits)
                }
                Text("in \(Format.distance(max(0, distKm) * 1000)) · \(String(format: "%.1f", locale: Locale(identifier: "de_DE"), camp.offKm)) km abseits"
                     + (camp.num("maxheight").map { " · max. \(Format.meters($0))" } ?? ""))
                    .font(.caption).foregroundColor(.secondary)
                if let r = camp.review {
                    Text(Stars.text(r.avg) + " \(r.n) Bewertung\(r.n == 1 ? "" : "en")").font(.caption).foregroundColor(Look.star)
                }
            }
            Spacer()
            HStack(spacing: 4) {
                if camp.bool("dump") == true { Image(systemName: "arrow.down.to.line") }
                if camp.bool("water") == true { Image(systemName: "drop.fill") }
                if camp.bool("power") == true { Image(systemName: "bolt.fill") }
            }
            .font(.caption).foregroundColor(.secondary)
        }
        .padding(.vertical, 2)
    }
}

enum Stars {
    static func text(_ v: Double) -> String {
        let n = min(5, max(0, Int(v.rounded())))
        return String(repeating: "★", count: n) + String(repeating: "☆", count: 5 - n)
    }
}

struct CampDetail: View {
    let camp: CampStop
    let vehicle: Vehicle
    @ObservedObject var extras: RouteExtras
    let onGo: (Place, GoKind) -> Void

    @State private var reviews: [Review] = []
    @State private var mine: Review?
    @State private var loadError: String?
    @State private var writing = false

    var body: some View {
        List {
            Section {
                HStack {
                    FitBadge(fits: camp.fits)
                    Text(fitText).font(.footnote).foregroundColor(.secondary)
                }
                Button { onGo(camp.place, .destination) } label: {
                    Label("Hierhin navigieren (neues Ziel)", systemImage: "location.north.line.fill").font(.headline)
                }
                .tint(Look.green)
                Button { onGo(camp.place, .via) } label: {
                    Label("Als Zwischenziel einfügen", systemImage: "plus.circle")
                }
                .tint(Look.green)
                Link(destination: MapLinks.google(camp.coordinate)) {
                    Label("In Google Maps öffnen", systemImage: "map")
                }
                Link(destination: MapLinks.apple(camp.coordinate, name: camp.name)) {
                    Label("In Apple Karten öffnen", systemImage: "map.circle")
                }
            }
            Section("Angaben (OpenStreetMap)") {
                ForEach(facts, id: \.0) { item in
                    HStack {
                        Text(item.0).foregroundColor(.secondary)
                        Spacer()
                        Text(item.1).multilineTextAlignment(.trailing)
                    }
                }
                if let d = camp.text("description") { Text(d).font(.footnote) }
                if let w = camp.text("website"), let url = URL(string: w.hasPrefix("http") ? w : "https://" + w) {
                    Link(destination: url) { Label("Webseite", systemImage: "safari") }
                }
                if let p = camp.text("phone"), let url = URL(string: "tel:" + p.filter { "+0123456789".contains($0) }) {
                    Link(destination: url) { Label(p, systemImage: "phone") }
                }
            }
            Section {
                if let loadError { Text(loadError).foregroundColor(.secondary) }
                if reviews.isEmpty && loadError == nil { Text("Noch keine Bewertung.").foregroundColor(.secondary) }
                ForEach(reviews) { r in ReviewRow(review: r) }
                Button { writing = true } label: {
                    Label(mine == nil ? "Platz bewerten" : "Eigene Bewertung ändern", systemImage: "star.bubble")
                }
            } header: {
                Text("Bewertungen von euch")
            }
        }
        .navigationTitle(camp.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .sheet(isPresented: $writing) {
            ReviewForm(camp: camp, vehicle: vehicle, existing: mine) {
                writing = false
                Task { await load(); extras.reloadReviews() }
            }
        }
    }

    private var fitText: String {
        switch camp.fits {
        case "ok": return "Länge und Gewicht laut Karte passend für \(vehicle.summary())"
        case "no": return "Laut Karte zu klein oder zu leicht zugelassen für euer Fahrzeug"
        default: return "Maße am Platz unbekannt – vorher prüfen"
        }
    }

    private var facts: [(String, String)] {
        var out: [(String, String)] = []
        out.append(("Art", camp.kind == "camp_site" ? "Campingplatz" : "Wohnmobil-Stellplatz"))
        if let v = camp.num("maxlength") { out.append(("max. Länge", Format.meters(v))) }
        if let v = camp.num("maxweight") { out.append(("max. Gewicht", String(format: "%.1f t", locale: Locale(identifier: "de_DE"), v))) }
        if let v = camp.num("maxheight") { out.append(("max. Höhe", Format.meters(v))) }
        let yn: [(String, String)] = [("dump", "Entsorgung"), ("water", "Wasser"), ("power", "Strom"), ("shower", "Duschen"),
                                     ("toilets", "Toiletten"), ("wifi", "WLAN"), ("laundry", "Waschmaschine"), ("fee", "Gebühr")]
        for (k, label) in yn {
            if let b = camp.bool(k) { out.append((label, b ? "ja" : "nein")) }
        }
        if let v = camp.text("charge") { out.append(("Preis", v)) }
        if let v = camp.text("capacity") { out.append(("Plätze", v)) }
        if let v = camp.text("hours") { out.append(("Öffnungszeiten", v)) }
        if let v = camp.text("dog") { out.append(("Hunde", v == "no" ? "nein" : v == "leashed" ? "an der Leine" : "ja")) }
        if let v = camp.text("surface") { out.append(("Untergrund", v)) }
        if let v = camp.text("operator") { out.append(("Betreiber", v)) }
        if let v = camp.text("check_date") { out.append(("Geprüft", v)) }
        return out
    }

    private func load() async {
        do {
            let r = try await Api.reviews(for: camp)
            reviews = r.all
            mine = r.mine
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }
}

struct ReviewRow: View {
    let review: Review
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(Stars.text(Double(review.stars))).foregroundColor(Look.star)
                Text(review.user).font(.subheadline.bold())
                Spacer()
                if let n = review.night { Text(n).font(.caption).foregroundColor(.secondary) }
            }
            if let f = review.fit, let t = Review.fitText[f] { Text("Fahrzeug \(t)").font(.caption).foregroundColor(.secondary) }
            if let p = review.price { Text(String(format: "%.0f € pro Nacht", p)).font(.caption).foregroundColor(.secondary) }
            if !review.text.isEmpty { Text(review.text).font(.footnote) }
        }
        .padding(.vertical, 2)
    }
}

struct ReviewForm: View {
    let camp: CampStop
    let vehicle: Vehicle
    let existing: Review?
    let onDone: () -> Void

    @State private var stars = 4
    @State private var night = Date()
    @State private var price = ""
    @State private var fit = "ok"
    @State private var text = ""
    @State private var error: String?
    @State private var saving = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Sterne") {
                    HStack(spacing: 10) {
                        ForEach(1 ... 5, id: \.self) { i in
                            Image(systemName: i <= stars ? "star.fill" : "star").font(.title2).foregroundColor(Look.star)
                                .onTapGesture { stars = i }
                        }
                    }
                }
                Section("Aufenthalt") {
                    DatePicker("Nacht", selection: $night, displayedComponents: .date)
                        .environment(\.locale, Locale(identifier: "de_DE"))
                    TextField("Preis pro Nacht (€)", text: $price).keyboardType(.decimalPad)
                    Picker("Fahrzeug", selection: $fit) {
                        Text("passte gut").tag("ok")
                        Text("wurde eng").tag("eng")
                        Text("passte nicht").tag("nein")
                    }
                }
                Section("Was andere wissen sollten") {
                    TextEditor(text: $text).frame(minHeight: 110)
                }
                if let error { Text(error).foregroundColor(Look.danger) }
                if existing != nil {
                    Button("Eigene Bewertung löschen", role: .destructive) {
                        Task {
                            try? await Api.deleteReview(camp: camp)
                            onDone()
                        }
                    }
                }
            }
            .navigationTitle(camp.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { Task { await save() } }.disabled(saving)
                }
            }
            .onAppear {
                if let e = existing {
                    stars = e.stars; text = e.text; fit = e.fit ?? "ok"
                    if let p = e.price { price = String(format: "%.0f", p) }
                    if let n = e.night, let d = Self.day.date(from: n) { night = d }
                }
            }
        }
    }

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            try await Api.saveReview(camp: camp, stars: stars, night: Self.day.string(from: night),
                                     price: price.replacingOccurrences(of: ",", with: "."), fit: fit, text: text,
                                     vehicle: vehicle)
            onDone()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
