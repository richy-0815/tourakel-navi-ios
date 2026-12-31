import SwiftUI

struct SearchSheet: View {
    let onPick: (Place) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [Place] = []
    @State private var searching = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                if let error {
                    Text(error).foregroundColor(.red)
                }
                ForEach(results) { place in
                    Button {
                        onPick(place)
                    } label: {
                        HStack(spacing: 12) {
                            IconBadge(systemName: "mappin", size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(place.short).font(.headline)
                                Text(place.name).font(.caption).foregroundColor(.secondary).lineLimit(2)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }
            .overlay {
                if searching { ProgressView() }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ort, Adresse, Stellplatz …")
            .onSubmit(of: .search) { Task { await search() } }
            .task(id: query) {
                try? await Task.sleep(nanoseconds: 450_000_000)
                if !Task.isCancelled { await search() }
            }
            .navigationTitle("Ziel suchen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen") { dismiss() }
                }
            }
        }
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { return }
        searching = true
        error = nil
        defer { searching = false }
        do {
            results = try await Api.geocode(q)
            if results.isEmpty { error = "Nichts gefunden." }
        } catch {
            if let places = PackageCenter.shared.places {
                results = places.search(q).map {
                    Place(name: $0.name + " · aus dem Reisepaket", coordinate: .init(latitude: $0.lat, longitude: $0.lon))
                }
                self.error = results.isEmpty ? "Ohne Netz – im Reisepaket nichts gefunden." : "Ohne Netz – Treffer aus dem Reisepaket."
            } else {
                self.error = error.localizedDescription
            }
        }
    }
}
