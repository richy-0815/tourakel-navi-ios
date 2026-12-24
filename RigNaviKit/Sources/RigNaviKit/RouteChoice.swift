import Foundation

public enum RouteSource: Equatable, Sendable { case package, server }

public enum RouteChoice {
    public static let msgOutside = "Außerhalb des Reisegebiets – folge der Route zurück"
    public static let msgOutsideStart = "Außerhalb des Reisegebiets und ohne Netz – hier ist keine Route möglich"
    public static let msgNoRoute = "Keine Route im Reisegebiet gefunden – die bisherige Route bleibt"
    public static let msgNoServer = "Server nicht erreichbar – ohne Reisepaket geht offline keine neue Route"

    public static func source(active: Bool, inside: Bool) -> RouteSource { active && inside ? .package : .server }

    public static func failureMessage(hasPackage: Bool, navigating: Bool) -> String {
        !hasPackage ? msgNoServer : navigating ? msgOutside : msgOutsideStart
    }
}
