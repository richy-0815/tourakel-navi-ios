import Foundation

enum RouteJson {
    static func withRoadRefs(_ data: Data) -> Data {
        guard var root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let routes = root["routes"] as? [[String: Any]]
        else { return data }

        root["routes"] = routes.map { route -> [String: Any] in
            var r = route
            let legs = (r["legs"] as? [[String: Any]]) ?? []
            r["legs"] = legs.map { leg -> [String: Any] in
                var l = leg
                let steps = (l["steps"] as? [[String: Any]]) ?? []
                l["steps"] = steps.map(fixStep)
                return l
            }
            return r
        }
        return (try? JSONSerialization.data(withJSONObject: root)) ?? data
    }

    static func fixStep(_ step: [String: Any]) -> [String: Any] {
        let name = (step["name"] as? String) ?? ""
        let ref = (step["ref"] as? String) ?? ""
        let intersections = (step["intersections"] as? [[String: Any]]) ?? []
        let motorway = intersections.contains { ($0["classes"] as? [String])?.contains("motorway") ?? false }

        let out: String
        if !ref.isEmpty, !name.isEmpty, !name.contains(ref) {
            out = "\(ref) · \(name)"
        } else if !ref.isEmpty, name.isEmpty {
            out = ref
        } else if name.isEmpty, motorway {
            out = "Autobahn"
        } else {
            out = name
        }
        guard out != name else { return step }
        var s = step
        s["name"] = out
        return s
    }
}
