import FerrostarCore
import FerrostarCoreFFI
import Foundation
import TourakelNaviKit

final class ServerRouteProvider: CustomRouteProvider {
    private let adapter: RouteAdapter

    private(set) var lastLezNote: String?

    init() {
        let endpoint = AppSettings.server.appendingPathComponent("api/nav/route").absoluteString
        do {
            let provider = try WellKnownRouteProvider
                .valhalla(endpointUrl: endpoint, profile: "auto")
                .withJsonOptions(options: ["units": "kilometers", "language": "de-DE"])
            adapter = try RouteAdapter.fromWellKnownRouteProvider(wellKnownRouteProvider: provider)
        } catch {
            fatalError("Valhalla-Adapter nicht erzeugbar: \(error)")
        }
    }

    func getRoutes(userLocation: UserLocation, waypoints: [Waypoint]) async throws -> [Route] {
        try await getRoutes(userLocation: userLocation, waypoints: waypoints,
                            leg: LegSetting(avoid: AppSettings.snapshot().0.avoidMotorway))
    }

    func getRoutes(userLocation: UserLocation, waypoints: [Waypoint], leg: LegSetting) async throws -> [Route] {
        let request = try adapter.generateRequest(userLocation: userLocation, waypoints: waypoints)
        guard case let .httpPost(_, headers, body) = request else {
            throw ApiError(message: "Unerwartete Routen-Anfrage")
        }

        var (vehicle, login) = AppSettings.snapshot()
        vehicle.avoidMotorway = leg.avoid
        let base = AppSettings.server.appendingPathComponent("api/nav/route").absoluteString
        guard let full = URL(string: base + "?" + vehicle.query(short: leg.short)) else {
            throw ApiError(message: "Ungültige Server-Adresse")
        }

        var req = URLRequest(url: full)
        req.httpMethod = "POST"
        req.httpBody = body
        req.timeoutInterval = 60
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        if req.value(forHTTPHeaderField: "Content-Type") == nil {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        Api.authorize(&req, login: login)

        let (data, resp) = try await URLSession.shared.data(for: req)
        let http = resp as? HTTPURLResponse
        let code = http?.statusCode ?? 0
        if code == 401 { throw ApiError(message: "Login fehlt oder falsch – in den Einstellungen eintragen.") }
        guard (200 ..< 300).contains(code) else { throw ApiError(message: Self.explain(data, code: code)) }

        if let note = http?.value(forHTTPHeaderField: "X-RA-LEZ-Note") {
            lastLezNote = note.removingPercentEncoding ?? note
        }

        let routes = try adapter.parseResponse(response: RouteJson.withRoadRefs(data))
        guard !routes.isEmpty else { throw ApiError(message: "Keine Route gefunden") }
        return routes
    }

    static func explain(_ data: Data, code: Int) -> String {
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if let msg = obj?["ra_message"] as? String, !msg.isEmpty { return msg }
        if let msg = obj?["detail"] as? String, !msg.isEmpty { return msg }
        if let ec = obj?["error_code"] as? Int, [170, 171, 442, 443].contains(ec) {
            return "Keine Route gefunden. Liegt das Ziel an einer Straße im Planungsgebiet? Sonst das Ziel etwas verschieben."
        }
        if code >= 502 { return "Server gerade nicht erreichbar (Update?) – bitte gleich nochmal." }
        return "Routenplaner meldet Fehler \(code)."
    }
}
