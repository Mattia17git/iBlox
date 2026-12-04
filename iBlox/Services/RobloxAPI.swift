import Foundation

enum RobloxAPIError: LocalizedError {
    case http(Int, String)
    case notFound(String)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .http(let code, let msg):
            var hint = ""
            switch code {
            case 401: hint = ". Invalid or expired API key, or IP restriction. Use 0.0.0.0/0 as the allowed IP."
            case 403: hint = ". The key does not have universe-places:write for this experience."
            case 404: hint = ". Wrong Universe ID or Place ID."
            case 409: hint = ". Conflict: someone else is editing the place (Team Create?)."
            case 413: hint = ". The place file is too large."
            case 429: hint = ". Too many requests, try again shortly."
            default: break
            }
            return "HTTP \(code): \(msg)\(hint)"
        case .notFound(let what): return "\(what) not found."
        case .badResponse: return "Invalid server response."
        }
    }
}

struct RemoteGame: Identifiable, Hashable {
    let id: Int64
    let name: String
    let rootPlaceId: Int64
    let updated: Date?
    let visits: Int
    var iconURL: URL?
}

struct ResolvedExperience: Equatable {
    let universeId: Int64
    let placeId: Int64
    let name: String?
    let iconURL: URL?
}

struct APIKeyInfo {
    let name: String
    let enabled: Bool
    let expired: Bool
    let scopes: [String]
    let universeIds: [String]
    var canPublish: Bool { scopes.contains { $0.contains("universe-places") || $0.contains("universe.place") } }
}

enum RobloxAPI {
    static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 60
        cfg.timeoutIntervalForResource = 300
        cfg.httpAdditionalHeaders = ["User-Agent": "iBlox/1.0 (iOS)"]
        return URLSession(configuration: cfg)
    }()

    static func publishPlace(apiKey: String, universeId: Int64, placeId: Int64, rbxlx: Data, publish: Bool) async throws -> Int {
        var comps = URLComponents(string: "https://apis.roblox.com/universes/v1/\(universeId)/places/\(placeId)/versions")!
        comps.queryItems = [URLQueryItem(name: "versionType", value: publish ? "Published" : "Saved")]
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "POST"
        req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        req.setValue("application/xml", forHTTPHeaderField: "Content-Type")
        req.httpBody = rbxlx
        let json = try await sendJSON(req)
        guard let version = json["versionNumber"] as? Int else { throw RobloxAPIError.badResponse }
        return version
    }

    static func introspect(apiKey: String) async throws -> APIKeyInfo {
        var req = URLRequest(url: URL(string: "https://apis.roblox.com/api-keys/v1/introspect")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["apiKey": apiKey])
        let json = try await sendJSON(req)
        var scopes: [String] = []
        var universes: [String] = []
        if let arr = json["scopes"] as? [[String: Any]] {
            for s in arr {
                let name = (s["name"] as? String) ?? (s["scopeType"] as? String) ?? "?"
                let ops = (s["operations"] as? [String]) ?? []
                scopes.append(ops.isEmpty ? name : ops.map { "\(name):\($0)" }.joined(separator: ", "))
                if let ids = s["universeIds"] as? [Any] { universes += ids.map { "\($0)" } }
            }
        }
        return APIKeyInfo(name: (json["name"] as? String) ?? "API key",
                          enabled: (json["enabled"] as? Bool) ?? true,
                          expired: (json["expired"] as? Bool) ?? false,
                          scopes: scopes,
                          universeIds: universes)
    }

    static func universeId(forPlace placeId: Int64) async throws -> Int64 {
        let req = URLRequest(url: URL(string: "https://apis.roblox.com/universes/v1/places/\(placeId)/universe")!)
        let json = try await sendJSON(req)
        if let u = json["universeId"] as? Int64 { return u }
        if let u = json["universeId"] as? Int { return Int64(u) }
        throw RobloxAPIError.notFound("Universe")
    }

    struct RobloxUser { let id: Int64; let name: String; let displayName: String }

    static func user(named username: String) async throws -> RobloxUser {
        var req = URLRequest(url: URL(string: "https://users.roblox.com/v1/usernames/users")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["usernames": [username], "excludeBannedUsers": false])
        let json = try await sendJSON(req)
        guard let first = (json["data"] as? [[String: Any]])?.first, let id = int64(first["id"]) else {
            throw RobloxAPIError.notFound("User \"\(username)\"")
        }
        return RobloxUser(id: id, name: (first["name"] as? String) ?? username,
                          displayName: (first["displayName"] as? String) ?? username)
    }

    static func headshotURL(userId: Int64) async throws -> URL? {
        let url = URL(string: "https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds=\(userId)&size=150x150&format=Png&isCircular=false")!
        let json = try await sendJSON(URLRequest(url: url))
        let s = ((json["data"] as? [[String: Any]])?.first?["imageUrl"] as? String)
        return s.flatMap(URL.init(string:))
    }

    static func games(ofUser userId: Int64) async throws -> [RemoteGame] {
        let url = URL(string: "https://games.roblox.com/v2/users/\(userId)/games?accessFilter=2&limit=50&sortOrder=Desc")!
        let json = try await sendJSON(URLRequest(url: url))
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var games: [RemoteGame] = (json["data"] as? [[String: Any]] ?? []).compactMap { g in
            guard let id = int64(g["id"]) else { return nil }
            let root = int64((g["rootPlace"] as? [String: Any])?["id"]) ?? 0
            let updated = (g["updated"] as? String).flatMap { iso.date(from: $0) }
            return RemoteGame(id: id, name: (g["name"] as? String) ?? "Experience", rootPlaceId: root,
                              updated: updated, visits: (g["placeVisits"] as? Int) ?? 0, iconURL: nil)
        }
        let icons = (try? await gameIcons(universeIds: games.map(\.id))) ?? [:]
        for i in games.indices { games[i].iconURL = icons[games[i].id] }
        return games
    }

    static func gameIcons(universeIds: [Int64]) async throws -> [Int64: URL] {
        guard !universeIds.isEmpty else { return [:] }
        let ids = universeIds.map { String($0) }.joined(separator: ",")
        let url = URL(string: "https://thumbnails.roblox.com/v1/games/icons?universeIds=\(ids)&returnPolicy=PlaceHolder&size=512x512&format=Png&isCircular=false")!
        let json = try await sendJSON(URLRequest(url: url))
        var out: [Int64: URL] = [:]
        for d in json["data"] as? [[String: Any]] ?? [] {
            if let id = int64(d["targetId"]), let s = d["imageUrl"] as? String, let u = URL(string: s) { out[id] = u }
        }
        return out
    }

    static func gameName(universeId: Int64) async -> String? {
        guard let url = URL(string: "https://games.roblox.com/v1/games?universeIds=\(universeId)"),
              let json = try? await sendJSON(URLRequest(url: url)) else { return nil }
        return (json["data"] as? [[String: Any]])?.first?["name"] as? String
    }

    static func looksLikeExperienceReference(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.allSatisfy(\.isNumber) && t.count >= 5 { return true }
        return t.contains("roblox.com") && (t.contains("/games/") || t.contains("/experiences/") || t.contains("/places/"))
    }

    private static func firstNumber(after marker: String, in text: String) -> Int64? {
        guard let r = text.range(of: marker) else { return nil }
        let digits = text[r.upperBound...].prefix { $0.isNumber }
        return Int64(digits)
    }

    static func resolveExperience(from text: String) async throws -> ResolvedExperience {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var placeId: Int64?
        var universeId: Int64?
        if t.allSatisfy(\.isNumber) {
            placeId = Int64(t)
        } else {
            placeId = firstNumber(after: "/places/", in: t)
                ?? firstNumber(after: "/games/", in: t)
                ?? firstNumber(after: "placeId=", in: t)
            universeId = firstNumber(after: "/experiences/", in: t)
        }
        if universeId == nil, let p = placeId {
            universeId = try await self.universeId(forPlace: p)
        }
        guard let universe = universeId else { throw RobloxAPIError.notFound("Experience") }

        var name: String?
        if let url = URL(string: "https://games.roblox.com/v1/games?universeIds=\(universe)"),
           let json = try? await sendJSON(URLRequest(url: url)),
           let first = (json["data"] as? [[String: Any]])?.first {
            name = first["name"] as? String
            if placeId == nil { placeId = int64(first["rootPlaceId"]) }
        }
        guard let place = placeId else {
            throw RobloxAPIError.http(404, "Couldn't find the start place of this experience. Paste its Place ID instead")
        }
        let icon = (try? await gameIcons(universeIds: [universe]))?[universe]
        return ResolvedExperience(universeId: universe, placeId: place, name: name, iconURL: icon)
    }

    private static func int64(_ v: Any?) -> Int64? {
        if let i = v as? Int64 { return i }
        if let i = v as? Int { return Int64(i) }
        if let n = v as? NSNumber { return n.int64Value }
        if let s = v as? String { return Int64(s) }
        return nil
    }

    private static func sendJSON(_ req: URLRequest) async throws -> [String: Any] {
        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard (200..<300).contains(code) else {
            var msg = obj?["message"] as? String
                ?? (obj?["errors"] as? [[String: Any]])?.first?["message"] as? String
                ?? String(decoding: data.prefix(300), as: UTF8.self)
            if msg.isEmpty { msg = HTTPURLResponse.localizedString(forStatusCode: code) }
            throw RobloxAPIError.http(code, msg)
        }
        guard let json = obj else { throw RobloxAPIError.badResponse }
        return json
    }
}
