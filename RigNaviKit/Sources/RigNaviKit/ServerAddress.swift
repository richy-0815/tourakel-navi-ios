import Foundation

public enum ServerAddress {
    public static let none = URL(string: "https://rignavi-server.invalid")!

    public static func normalize(_ input: String) -> String? {
        let t = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return "" }
        guard t.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              var c = URLComponents(string: t.contains("://") ? t : "https://" + t),
              c.scheme?.lowercased() == "https", let host = c.host, !host.isEmpty,
              c.user == nil, c.password == nil, c.query == nil, c.fragment == nil
        else { return nil }
        c.scheme = "https"
        c.host = host.lowercased()
        while c.path.hasSuffix("/") { c.path.removeLast() }
        return c.string
    }

    public static func label(_ server: String) -> String {
        server.isEmpty ? "dein RigAnalyzer" : server.replacingOccurrences(of: "https://", with: "")
    }
}
