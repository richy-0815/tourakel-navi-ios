import CoreLocation
import TourakelNaviKit
import SwiftUI

struct TripSummary: Identifiable, Equatable {
    let id: String
    let name: String
    let updated: String
    let stages: Int
    let stops: Int
    let from: String
    let to: String
    let note: String
    let tour: Bool
    let pkgState: String
    let pkgBuilt: String?
    let pkgSize: Int64
    let pkgMsg: String

    init(_ o: [String: Any]) {
        id = o["id"] as? String ?? ""
        name = o["name"] as? String ?? "Reise"
        updated = o["updated"] as? String ?? ""
        stages = (o["stages"] as? NSNumber)?.intValue ?? 1
        stops = (o["stops"] as? NSNumber)?.intValue ?? 2
        from = o["from"] as? String ?? ""
        to = o["to"] as? String ?? ""
        note = o["note"] as? String ?? ""
        tour = o["tour"] as? Bool ?? false
        let p = o["package"] as? [String: Any] ?? [:]
        pkgState = p["state"] as? String ?? "none"
        pkgBuilt = p["built"] as? String
        pkgSize = (p["size"] as? NSNumber)?.int64Value ?? 0
        pkgMsg = p["msg"] as? String ?? ""
    }

    var day: String {
        let p = updated.prefix(10).split(separator: "-")
        return p.count == 3 ? "\(p[2]).\(p[1]).\(p[0])" : ""
    }
}

struct TripStop: Identifiable, Equatable {
    let id: Int
    let name: String
    let lat: Double
    let lon: Double
    let stop: Bool
    var stay: Int = 0
    var mode: String?
    var prefer: String?

    var place: Place {
        Place(name: name, coordinate: .init(latitude: lat, longitude: lon), stay: stay, legMode: mode, prefer: prefer)
    }
    var short: String { name.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? name }
}

struct TripStage: Identifiable {
    let id: Int
    let start: TripStop
    let via: [TripStop]
    let end: TripStop

    static func split(_ stops: [TripStop]) -> [TripStage] {
        guard stops.count >= 2 else { return [] }
        var out: [TripStage] = []
        var startIdx = 0
        for i in 1 ..< stops.count where stops[i].stop || i == stops.count - 1 {
            out.append(TripStage(id: out.count + 1, start: stops[startIdx],
                                 via: Array(stops[(startIdx + 1) ..< i]), end: stops[i]))
            startIdx = i
        }
        return out
    }
}

extension Api {
    static func trips() async throws -> [TripSummary] {
        let (data, resp) = try await URLSession.shared.data(for: request("api/trips"))
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw ApiError(message: "Login fehlt oder falsch – in den Einstellungen eintragen.") }
        guard (200 ..< 300).contains(code) else { throw ApiError(message: "Reisen gerade nicht abrufbar (\(code)).") }
        let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] ?? []
        return arr.map(TripSummary.init).sorted { $0.updated > $1.updated }
    }

    static func tripStops(_ id: String) async throws -> [TripStop] {
        let obj = try await send(request("api/trips/\(id)"))
        let trip = obj["trip"] as? [String: Any] ?? [:]
        let raw = (trip["stops"] as? [[String: Any]] ?? []).filter {
            ($0["lat"] as? NSNumber) != nil && ($0["lon"] as? NSNumber) != nil
        }
        let prefers = TripLegs.prefers(raw.map {
            TripLegs.Point(halt: ($0["stop"] as? Bool ?? false) || (($0["stay"] as? NSNumber)?.intValue ?? 0) > 0,
                           prefer: $0["prefer"] as? String)
        }, trip: trip["prefer"] as? String)
        let tripMode = trip["mode"] as? String
        return raw.enumerated().map { i, s in
            TripStop(id: i, name: s["name"] as? String ?? "Punkt \(i + 1)", lat: (s["lat"] as! NSNumber).doubleValue,
                     lon: (s["lon"] as! NSNumber).doubleValue, stop: s["stop"] as? Bool ?? false,
                     stay: (s["stay"] as? NSNumber)?.intValue ?? 0,
                     mode: (s["mode"] as? String) ?? tripMode, prefer: prefers[i])
        }
    }
}

struct PackageBadge: View {
    let trip: TripSummary
    @ObservedObject var center = PackageCenter.shared

    var body: some View {
        if let p = center.progress[trip.id] {
            Text("📦 lädt \(Int(p * 100)) %").font(.caption.bold()).foregroundColor(Look.green)
        } else if let local = center.local(trip.id) {
            Text((center.isActive(trip.id) ? "📦 aktiv" : "📦 geladen")
                 + (PackageStore.isOutdated(local: local, serverBuilt: trip.pkgBuilt) ? " · veraltet" : (center.isActive(trip.id) ? " ✓" : "")))
                .font(.caption.bold()).foregroundColor(Look.green)
        } else if trip.pkgState == "ready" {
            Text("📦 Paket bereit (\(PackageSection.gb(trip.pkgSize)))").font(.caption).foregroundColor(.secondary)
        }
    }
}

struct PackageSection: View {
    let trip: TripSummary
    @ObservedObject var center = PackageCenter.shared
    @ObservedObject var network = NetworkState.shared
    @State private var askCellular = false
    @State private var askDelete = false

    static func gb(_ bytes: Int64) -> String {
        String(format: "%.1f GB", locale: Locale(identifier: "de_DE"), Double(bytes) / 1e9)
    }

    var body: some View {
        Section {
            let local = center.local(trip.id)
            if let p = center.progress[trip.id] {
                ProgressView(value: p) { Text("Lädt … \(Int(p * 100)) %") }
                Button("Abbrechen", role: .cancel) { center.cancel(trip.id) }
            } else if let local, !center.isActive(trip.id) {
                Label("Geladen, aber nicht aktiv – aktiv ist das Paket einer anderen Reise", systemImage: "shippingbox")
                Button { center.activate(trip.id) } label: {
                    Label("Dieses Paket aktiv schalten", systemImage: "checkmark.circle.fill").font(.headline)
                }
                .tint(Look.green)
                if PackageStore.isOutdated(local: local, serverBuilt: trip.pkgBuilt) { loadButton("Aktualisieren") }
                Button("Vom iPad löschen", role: .destructive) { askDelete = true }
            } else if let local {
                Label(PackageStore.isOutdated(local: local, serverBuilt: trip.pkgBuilt)
                      ? "Aktiv – auf dem Server gibt es einen neueren Stand" : "Aktiv ✓ – diese Reise fährt auch ohne Netz",
                      systemImage: "shippingbox.fill").foregroundColor(Look.green)
                if PackageStore.isOutdated(local: local, serverBuilt: trip.pkgBuilt) { loadButton("Aktualisieren") }
                Button("Vom iPad löschen", role: .destructive) { askDelete = true }
            } else {
                switch trip.pkgState {
                case "ready": loadButton("Aufs iPad laden (\(Self.gb(trip.pkgSize)))")
                case "queued", "building": Text("Wird auf dem Server gebaut …").foregroundColor(.secondary)
                case "error": Text(trip.pkgMsg.isEmpty ? "Paketbau auf dem Server fehlgeschlagen." : trip.pkgMsg).foregroundColor(Look.danger)
                default: Text("Noch kein Paket – in Tourakel „Ans Navi schicken“.").foregroundColor(.secondary)
                }
            }
            if let e = center.errors[trip.id] { Text(e).foregroundColor(Look.danger).font(.footnote) }
        } header: {
            Text("Reisepaket fürs iPad")
        } footer: {
            Text("Mit Paket rechnet das iPad im Reisegebiet selbst und zeigt die Karte auch ohne Netz. Lädt nur, solange Tourakel Navi offen ist – ein Abbruch setzt beim nächsten Mal fort.")
        }
        .confirmationDialog("Über Mobilfunk laden? (\(Self.gb(trip.pkgSize)))", isPresented: $askCellular, titleVisibility: .visible) {
            Button("Ja, über Mobilfunk") { center.load(trip.id, allowCellular: true) }
            Button("Abbrechen", role: .cancel) {}
        }
        .confirmationDialog("Reisepaket vom iPad löschen?", isPresented: $askDelete, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) { center.remove(trip.id) }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Die Reise bleibt, nur das Paket auf dem iPad wird gelöscht.")
        }
    }

    private func loadButton(_ title: String) -> some View {
        Button {
            if network.cellular { askCellular = true } else { center.load(trip.id, allowCellular: false) }
        } label: {
            Label(title, systemImage: "arrow.down.circle.fill").font(.headline)
        }
        .tint(Look.green)
    }
}

struct TripsSheet: View {
    let onDrive: (_ destination: Place, _ via: [Place], _ tripId: String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var trips: [TripSummary] = []
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                if let error { Text(error).foregroundColor(Look.danger) }
                if !loading && trips.isEmpty && error == nil {
                    Text("Noch keine Reisen. In Tourakel eine Route planen und „Tour speichern“ oder „Ans Navi schicken“ – dann erscheint sie hier.")
                        .foregroundColor(.secondary)
                }
                ForEach(trips) { t in
                    NavigationLink {
                        TripDetail(trip: t, onDrive: { d, v, id in onDrive(d, v, id); dismiss() })
                    } label: {
                        HStack(spacing: 12) {
                            IconBadge(systemName: t.tour ? "map.fill" : "suitcase.fill", size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.name).font(.headline).lineLimit(1)
                                Text("\(t.from) → \(t.to)").font(.subheadline).foregroundColor(.secondary).lineLimit(1)
                                Text("\(t.stages) Etappe\(t.stages == 1 ? "" : "n") · \(t.stops) Ziele · \(t.day)")
                                    .font(.caption).foregroundColor(.secondary)
                                PackageBadge(trip: t)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .overlay { if loading { ProgressView() } }
            .refreshable { await load() }
            .task { await load() }
            .navigationTitle("Meine Reisen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } }
            }
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            trips = try await Api.trips()
            error = nil
        } catch {
            if let offline = PackageCenter.shared.offlineTrip() {
                trips = [offline]
                self.error = "Ohne Netz – nur die Reise aus dem Reisepaket."
            } else {
                self.error = error.localizedDescription
            }
        }
    }
}

struct TripDetail: View {
    let trip: TripSummary
    let onDrive: (_ destination: Place, _ via: [Place], _ tripId: String) -> Void

    @State private var stages: [TripStage] = []
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        List {
            if !trip.note.isEmpty {
                Section { Text(trip.note).font(.footnote) }
            }
            if let error { Text(error).foregroundColor(Look.danger) }
            if !trip.tour || trip.pkgState != "none" { PackageSection(trip: trip) }
            ForEach(stages) { s in
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(s.start.short, systemImage: "circle").font(.subheadline).foregroundColor(.secondary)
                        ForEach(s.via) { v in
                            Label(v.stay > 0 ? "\(v.short) · ⏱ \(Format.duration(Double(v.stay) * 60))" : v.short,
                                  systemImage: "smallcircle.filled.circle").font(.subheadline)
                        }
                        Label(s.end.short, systemImage: s.end.stop ? "moon.fill" : "flag.checkered").font(.subheadline.bold())
                    }
                    .padding(.vertical, 4)
                    Button {
                        onDrive(s.end.place, s.via.map(\.place), trip.id)
                    } label: {
                        Label(s.via.isEmpty ? "Etappe fahren" : "Etappe fahren (\(s.via.count) Zwischenziel\(s.via.count == 1 ? "" : "e"))",
                              systemImage: "location.north.line.fill")
                            .font(.headline)
                    }
                    .tint(Look.green)
                } header: {
                    Text("Etappe \(s.id): \(s.start.short) → \(s.end.short)")
                } footer: {
                    if s.id == 1 { Text("Die Route startet immer an eurem aktuellen Standort und fährt die Zwischenziele der Reihe nach an.") }
                }
            }
        }
        .overlay { if loading { ProgressView() } }
        .navigationTitle(trip.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                stages = TripStage.split(try await Api.tripStops(trip.id))
                if stages.isEmpty { error = "Reise ohne Ziele." }
            } catch {
                let offline = PackageCenter.shared.offlineStages(trip.id)
                if offline.isEmpty { self.error = error.localizedDescription } else { stages = offline }
            }
            loading = false
        }
    }
}
