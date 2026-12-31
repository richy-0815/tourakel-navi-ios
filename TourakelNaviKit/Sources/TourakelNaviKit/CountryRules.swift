import Foundation

public struct RuleContext: Sendable {
    let heavy: Bool
    let trailer: Bool
    let monthDay: String

    public init(heavy: Bool, trailer: Bool, date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) {
        self.heavy = heavy
        self.trailer = trailer
        let c = calendar.dateComponents([.month, .day], from: date)
        monthDay = String(format: "%02ld-%02ld", c.month ?? 1, c.day ?? 1)
    }
}

public struct CountryRules: Decodable, Sendable {
    struct Rule: Decodable, Sendable {
        let s: String?
        let heavy: Bool?
        let trailer: Bool?
        let pet: Bool?
        let period: [String]?
        let relevant: [String]?
    }

    struct Sheet: Decodable, Sendable {
        let name: String
        let rules: [Rule]
    }

    let countries: [String: Sheet]

    public static func parse(_ data: Data) throws -> CountryRules {
        let r = try JSONDecoder().decode(CountryRules.self, from: data)
        guard !r.countries.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return r
    }

    public func name(_ cc: String) -> String? { countries[cc]?.name }

    public func entryHint(_ cc: String, _ ctx: RuleContext) -> String? {
        var out: [String] = []
        for r in countries[cc]?.rules ?? [] where Self.applies(r, ctx) {
            if let s = r.s, !out.contains(s) { out.append(s) }
        }
        return out.isEmpty ? nil : out.joined(separator: " · ")
    }

    private static func applies(_ r: Rule, _ ctx: RuleContext) -> Bool {
        (r.heavy == nil || r.heavy == ctx.heavy) && (r.trailer != true || ctx.trailer) && r.pet != true
            && inRange(ctx.monthDay, r.period) && inRange(ctx.monthDay, r.relevant)
    }

    static func inRange(_ t: String, _ r: [String]?) -> Bool {
        guard let r, r.count == 2 else { return true }
        return r[0] <= r[1] ? t >= r[0] && t <= r[1] : t >= r[0] || t <= r[1]
    }

    public static func flag(_ cc: String) -> String {
        String(String.UnicodeScalarView(cc.uppercased().unicodeScalars.compactMap { Unicode.Scalar(0x1F1E6 + $0.value - 65) }))
    }
}
