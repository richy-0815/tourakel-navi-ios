import CoreLocation
import Foundation
import TourakelNaviKit

@MainActor
final class BorderHint: ObservableObject {
    struct Banner: Equatable { let title: String; let text: String }

    @Published var banner: Banner?

    private var countries: Countries?
    private var rules: CountryRules?
    private var tracker = CountryTracker()
    private var hinted = Set<String>()
    private var lastCheck = Date.distantPast
    private var hide: Task<Void, Never>?

    private nonisolated static var saved: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("countryrules.json")
    }

    private nonisolated static func bundled(_ name: String) -> Data? {
        Bundle.main.url(forResource: name, withExtension: "json").flatMap { try? Data(contentsOf: $0) }
    }

    func load() {
        Task {
            let (c, r) = await Task.detached { () -> (Countries?, CountryRules?) in
                (Self.bundled("countries").flatMap { try? Countries(data: $0) },
                 (try? Data(contentsOf: Self.saved)).flatMap { try? CountryRules.parse($0) }
                     ?? Self.bundled("countryrules").flatMap { try? CountryRules.parse($0) })
            }.value
            countries = c
            rules = r
            await refresh()
        }
    }

    private func refresh() async {
        guard AppSettings.shared.ready,
              let (data, resp) = try? await URLSession.shared.data(for: Api.request("api/countryrules")),
              (resp as? HTTPURLResponse)?.statusCode == 200, let fresh = try? CountryRules.parse(data) else { return }
        rules = fresh
        try? FileManager.default.createDirectory(at: Self.saved.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.saved, options: .atomic)
    }

    func update(_ at: CLLocationCoordinate2D, heavy: Bool, trailer: Bool) {
        guard let countries, Date().timeIntervalSince(lastCheck) >= 10 else { return }
        lastCheck = Date()
        let before = tracker.current
        guard let cc = tracker.update(countries.at(lat: at.latitude, lon: at.longitude)), let before, cc != before,
              hinted.insert(cc).inserted, let rules,
              let text = rules.entryHint(cc, RuleContext(heavy: heavy, trailer: trailer, date: Date())) else { return }
        show(Banner(title: "\(CountryRules.flag(cc)) \(rules.name(cc) ?? cc)", text: text))
    }

    private func show(_ b: Banner) {
        banner = b
        hide?.cancel()
        hide = Task {
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            if !Task.isCancelled { banner = nil }
        }
    }
}
