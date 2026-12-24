import Foundation

public enum OfflineStyle {
    public static func write(dir: URL, dark: Bool) throws -> URL {
        let stil = dir.appendingPathComponent("stil")
        let name = dark && FileManager.default.fileExists(atPath: stil.appendingPathComponent("dunkel.json").path) ? "dunkel" : "hell"
        let src = try String(contentsOf: stil.appendingPathComponent("\(name).json"), encoding: .utf8)
        let out = stil.appendingPathComponent("aktiv-\(name).json")
        try src.replacingOccurrences(of: "{KARTE}", with: "file://" + dir.appendingPathComponent("karte.pmtiles").path)
            .replacingOccurrences(of: "{STIL}", with: "file://" + stil.path)
            .write(to: out, atomically: true, encoding: .utf8)
        return out
    }
}
