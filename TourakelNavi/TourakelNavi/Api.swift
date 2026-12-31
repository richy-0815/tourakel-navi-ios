import CoreLocation
import Foundation

struct Place: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let coordinate: CLLocationCoordinate2D
    var stay: Int = 0
    var legMode: String?
    var prefer: String?

    var short: String {
        name.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? name
    }

    static func == (a: Place, b: Place) -> Bool { a.id == b.id }
}

struct ApiError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

enum Api {
    static func authorize(_ request: inout URLRequest, login: Login) {
        guard login.complete else { return }
        let token = Data("\(login.user.trimmingCharacters(in: .whitespaces)):\(login.password)".utf8).base64EncodedString()
        request.setValue("Basic \(token)", forHTTPHeaderField: "Authorization")
    }

    static func geocode(_ query: String) async throws -> [Place] {
        var comps = URLComponents(url: AppSettings.server.appendingPathComponent("api/geocode"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "q", value: query.trimmingCharacters(in: .whitespaces))]
        var req = URLRequest(url: comps.url!)
        req.timeoutInterval = 30
        authorize(&req, login: AppSettings.snapshot().1)

        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw ApiError(message: "Login fehlt oder falsch – in den Einstellungen eintragen.") }
        guard (200 ..< 300).contains(code) else { throw ApiError(message: "Ortssuche gerade nicht erreichbar (\(code)).") }

        guard let arr = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return arr.compactMap { o in
            guard let name = o["name"] as? String,
                  let lat = (o["lat"] as? NSNumber)?.doubleValue ?? Double(o["lat"] as? String ?? ""),
                  let lon = (o["lon"] as? NSNumber)?.doubleValue ?? Double(o["lon"] as? String ?? "")
            else { return nil }
            let inArea = (o["in_area"] as? Bool) ?? true
            return Place(name: name + (inArea ? "" : " · außerhalb des Planungsgebiets"),
                         coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon))
        }
    }

    static func request(_ path: String, query: [URLQueryItem] = [], method: String = "GET", timeout: TimeInterval = 30) -> URLRequest {
        var comps = URLComponents(url: AppSettings.server.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        req.timeoutInterval = timeout
        authorize(&req, login: AppSettings.snapshot().1)
        return req
    }

    static func send(_ req: URLRequest) async throws -> [String: Any] {
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if code == 401 { throw ApiError(message: "Login fehlt oder falsch – in den Einstellungen eintragen.") }
        guard (200 ..< 300).contains(code) else {
            throw ApiError(message: (obj?["detail"] as? String) ?? (code >= 502 ? "Server gerade nicht erreichbar." : "Fehler \(code)"))
        }
        return obj ?? [:]
    }

    static func postJSON(_ path: String, _ body: [String: Any], timeout: TimeInterval = 30) async throws -> [String: Any] {
        var req = request(path, method: "POST", timeout: timeout)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(req)
    }

    static func refreshFuel() async {
        let login = AppSettings.snapshot().1
        guard login.complete, let me = try? await send(request("api/me", timeout: 8)),
              let s = me["settings"] as? [String: Any], let fuel = s["lez_fuel"] as? String else { return }
        AppSettings.saveFuel(fuel, octane: s["octane"] as? String, user: login.user)
    }

    static func reviews(for camp: CampStop) async throws -> (all: [Review], mine: Review?) {
        let req = request("api/reviews", query: [URLQueryItem(name: "key", value: camp.id),
                                                 URLQueryItem(name: "lat", value: String(camp.lat)),
                                                 URLQueryItem(name: "lon", value: String(camp.lon))])
        let obj = try await send(req)
        let all = (obj["reviews"] as? [[String: Any]] ?? []).map(Review.init)
        return (all, (obj["mine"] as? [String: Any]).map(Review.init))
    }

    static func saveReview(camp: CampStop, stars: Int, night: String, price: String, fit: String?, text: String,
                           vehicle: Vehicle) async throws {
        var body: [String: Any] = ["key": camp.id, "name": camp.name, "lat": camp.lat, "lon": camp.lon, "stars": stars,
                                   "night": night, "price": price, "text": text,
                                   "veh": ["length": vehicle.length, "height": vehicle.height, "weight": vehicle.weight]]
        if let fit { body["fit"] = fit }
        _ = try await postJSON("api/reviews", body)
    }

    static func deleteReview(camp: CampStop) async throws {
        _ = try await send(request("api/reviews", query: [URLQueryItem(name: "key", value: camp.id)], method: "DELETE"))
    }
}
