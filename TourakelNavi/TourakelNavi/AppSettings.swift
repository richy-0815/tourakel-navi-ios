import Foundation
import TourakelNaviKit
import Security

struct Vehicle: Codable, Equatable {
    var height = 3.0
    var width = 2.3
    var length = 7.0
    var weight = 3.5
    var axle = 2.0
    var trailer = false
    var vmax = 110
    var avoidMotorway = false
    var tempo100 = false
    var avoidToll = false
    var avoidFerry = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Vehicle()
        height = try c.decodeIfPresent(Double.self, forKey: .height) ?? d.height
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? d.width
        length = try c.decodeIfPresent(Double.self, forKey: .length) ?? d.length
        weight = try c.decodeIfPresent(Double.self, forKey: .weight) ?? d.weight
        axle = try c.decodeIfPresent(Double.self, forKey: .axle) ?? d.axle
        trailer = try c.decodeIfPresent(Bool.self, forKey: .trailer) ?? d.trailer
        vmax = try c.decodeIfPresent(Int.self, forKey: .vmax) ?? d.vmax
        avoidMotorway = try c.decodeIfPresent(Bool.self, forKey: .avoidMotorway) ?? d.avoidMotorway
        tempo100 = try c.decodeIfPresent(Bool.self, forKey: .tempo100) ?? d.tempo100
        avoidToll = try c.decodeIfPresent(Bool.self, forKey: .avoidToll) ?? d.avoidToll
        avoidFerry = try c.decodeIfPresent(Bool.self, forKey: .avoidFerry) ?? d.avoidFerry
    }

    func query(short: Bool = false) -> String {
        String(
            format: "h=%.2f&w=%.2f&l=%.2f&t=%.2f&ax=%.2f&vmax=%ld&trailer=%ld&nomw=%ld",
            locale: Locale(identifier: "en_US_POSIX"),
            height, width, length, weight, axle, vmax, trailer ? 1 : 0, avoidMotorway ? 1 : 0
        ) + (avoidToll ? "&notoll=1" : "") + (avoidFerry ? "&noferry=1" : "") + (short ? "&pref=short" : "")
    }

    func summary() -> String {
        String(
            format: "%.2f m hoch · %.2f m breit · %.2f m lang · %.1f t%@",
            locale: Locale(identifier: "de_DE"),
            height, width, length, weight, trailer ? " · Gespann" : ""
        )
    }
}

struct Login: Equatable {
    var user = ""
    var password = ""
    var complete: Bool {
        !user.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    nonisolated static var defaultServer: String {
        ServerAddress.normalize(info("TourakelServer")) ?? ""
    }

    nonisolated private static func info(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
    }

    nonisolated private static var savedServer: String {
        guard let s = UserDefaults.standard.string(forKey: "server") else { return defaultServer }
        return ServerAddress.migrate(s, old: info("TourakelOldServer"), new: defaultServer)
    }

    nonisolated static var server: URL {
        let s = savedServer
        return s.isEmpty ? ServerAddress.none : URL(string: s) ?? ServerAddress.none
    }

    private let defaults = UserDefaults.standard

    nonisolated private static func fuelKey(_ user: String) -> String { "fuel." + user.trimmingCharacters(in: .whitespaces) }

    nonisolated private static var savedFuel: [String: String] {
        let user = UserDefaults.standard.string(forKey: "user") ?? ""
        return UserDefaults.standard.dictionary(forKey: fuelKey(user)) as? [String: String] ?? [:]
    }

    nonisolated static var fuel: String { savedFuel["fuel"] ?? "diesel" }
    nonisolated static var fuelKind: FuelKind? { FuelKind.of(fuel: savedFuel["fuel"], octane: savedFuel["octane"]) }
    nonisolated static var fuelLabel: String {
        fuelKind?.label ?? (fuel == "gas" ? "Gas" : "Elektro")
    }

    nonisolated static func saveFuel(_ fuel: String, octane: String?, user: String) {
        UserDefaults.standard.set(["fuel": fuel, "octane": octane ?? "e5"], forKey: fuelKey(user))
    }

    @Published var vehicle: Vehicle {
        didSet { if let data = try? JSONEncoder().encode(vehicle) { defaults.set(data, forKey: "vehicle") } }
    }

    @Published var serverAddress: String {
        didSet { defaults.set(serverAddress, forKey: "server") }
    }

    var ready: Bool { !serverAddress.isEmpty && login.complete }

    @Published var login: Login {
        didSet {
            defaults.set(login.user.trimmingCharacters(in: .whitespaces), forKey: "user")
            Keychain.set(login.password, for: "password")
        }
    }

    @Published var nightMode: String {
        didSet { defaults.set(nightMode, forKey: "night") }
    }

    private init() {
        if let data = defaults.data(forKey: "vehicle"), let v = try? JSONDecoder().decode(Vehicle.self, from: data) {
            vehicle = v
        } else {
            vehicle = Vehicle()
        }
        serverAddress = Self.savedServer
        login = Login(user: defaults.string(forKey: "user") ?? "", password: Keychain.get("password") ?? "")
        nightMode = defaults.string(forKey: "night") ?? "auto"
        vehicle.avoidMotorway = false
        if let data = try? JSONEncoder().encode(vehicle) { defaults.set(data, forKey: "vehicle") }
    }

    nonisolated static func snapshot() -> (Vehicle, Login) {
        let d = UserDefaults.standard
        var v = Vehicle()
        if let data = d.data(forKey: "vehicle"), let dec = try? JSONDecoder().decode(Vehicle.self, from: data) { v = dec }
        return (v, Login(user: d.string(forKey: "user") ?? "", password: Keychain.get("password") ?? ""))
    }
}

enum Keychain {
    private static let service = "de.petrick.rignavi"

    static func set(_ value: String, for key: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

extension Vehicle {
    var costing: CostingVehicle {
        CostingVehicle(height: height, width: width, length: length, weight: weight, axle: axle, vmax: vmax, trailer: trailer,
                   avoidMotorway: avoidMotorway, avoidToll: avoidToll, avoidFerry: avoidFerry)
    }
}
