import Foundation

struct XtreamAPI {
    let base: String
    let user: String
    let pass: String

    init(server: String, user: String, pass: String) {
        self.base = XtreamAPI.normalize(server)
        self.user = user
        self.pass = pass
    }

    init(_ playlist: Playlist) {
        self.init(server: playlist.server, user: playlist.username, pass: playlist.password)
    }

    static func normalize(_ server: String) -> String {
        var s = server.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        let lower = s.lowercased()
        if !lower.hasPrefix("http://") && !lower.hasPrefix("https://") { s = "http://" + s }
        return s
    }

    // MARK: - Anfragen

    private func fetch(_ action: String?, _ extra: [URLQueryItem] = []) async throws -> Any {
        guard var c = URLComponents(string: base + "/player_api.php") else { throw AppError("Die Server-Adresse ist ungültig") }
        var q = [URLQueryItem(name: "username", value: user), URLQueryItem(name: "password", value: pass)]
        if let action { q.append(URLQueryItem(name: "action", value: action)) }
        c.queryItems = q + extra
        guard let url = c.url else { throw AppError("Die Server-Adresse ist ungültig") }
        let data = try await Net.data(url)
        if data.isEmpty { return [Any]() }
        do {
            return try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch {
            throw AppError("Ungültige Serverantwort")
        }
    }

    /// Text aus einem JSON-Wert; nil für fehlend, leer oder "null".
    static func str(_ value: Any?) -> String? {
        switch value {
        case let s as String:
            let t = s.trimmingCharacters(in: .whitespaces)
            return (t.isEmpty || t == "null") ? nil : t
        case let n as NSNumber:
            return n.stringValue
        default:
            return nil
        }
    }

    /// Manche Panels liefern {"1":{…},"2":{…}} statt einer Liste.
    private static func objects(_ any: Any) -> [[String: Any]] {
        if let arr = any as? [[String: Any]] { return arr }
        if let arr = any as? [Any] { return arr.compactMap { $0 as? [String: Any] } }
        if let dict = any as? [String: Any] { return dict.values.compactMap { $0 as? [String: Any] } }
        return []
    }

    func account() async throws -> AccountInfo {
        guard let root = try await fetch(nil) as? [String: Any], let info = root["user_info"] as? [String: Any] else {
            throw AppError("Login fehlgeschlagen")
        }
        if let auth = XtreamAPI.str(info["auth"]), auth == "0" { throw AppError("Benutzername oder Passwort falsch") }
        let exp = XtreamAPI.str(info["exp_date"]).flatMap { Double($0) }.map { Date(timeIntervalSince1970: $0) }
        return AccountInfo(status: XtreamAPI.str(info["status"]), expires: exp, maxConnections: XtreamAPI.str(info["max_connections"]))
    }

    func categories(_ type: ContentType) async throws -> [Category] {
        let action: String
        switch type {
        case .live: action = "get_live_categories"
        case .movie: action = "get_vod_categories"
        case .series: action = "get_series_categories"
        }
        return XtreamAPI.objects(try await fetch(action)).map {
            Category(id: XtreamAPI.str($0["category_id"]) ?? "", name: XtreamAPI.str($0["category_name"]) ?? "Ohne Name")
        }
    }

    func streams(_ type: ContentType) async throws -> [StreamItem] {
        let action: String
        switch type {
        case .live: action = "get_live_streams"
        case .movie: action = "get_vod_streams"
        case .series: action = "get_series"
        }
        let rows = XtreamAPI.objects(try await fetch(action))
        var out: [StreamItem] = []
        out.reserveCapacity(rows.count)
        var seen = Set<String>()
        for o in rows {
            let name = XtreamAPI.str(o["name"]) ?? ""
            let cat = XtreamAPI.str(o["category_id"]) ?? ""
            switch type {
            case .live:
                guard let id = XtreamAPI.str(o["stream_id"]), seen.insert(id).inserted else { continue }
                out.append(StreamItem(id: id, name: name, logo: XtreamAPI.str(o["stream_icon"]), url: nil, categoryId: cat,
                                      type: type, epgId: XtreamAPI.str(o["epg_channel_id"])))
            case .movie:
                guard let id = XtreamAPI.str(o["stream_id"]), seen.insert(id).inserted else { continue }
                out.append(StreamItem(id: id, name: name, logo: XtreamAPI.str(o["stream_icon"]), url: nil, categoryId: cat,
                                      type: type, rating: XtreamAPI.str(o["rating"]), year: XtreamAPI.str(o["year"]),
                                      ext: XtreamAPI.str(o["container_extension"])))
            case .series:
                guard let id = XtreamAPI.str(o["series_id"]), seen.insert(id).inserted else { continue }
                let date = XtreamAPI.str(o["releaseDate"]) ?? XtreamAPI.str(o["release_date"]) ?? XtreamAPI.str(o["year"])
                out.append(StreamItem(id: id, name: name, logo: XtreamAPI.str(o["cover"]), url: nil, categoryId: cat,
                                      type: type, rating: XtreamAPI.str(o["rating"]), year: date.map { String($0.prefix(4)) }))
            }
        }
        return out
    }

    // MARK: - Adressen

    private func segment(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? s
    }

    func liveURL(id: String, format: String) -> String { "\(base)/live/\(segment(user))/\(segment(pass))/\(id).\(format)" }
    func movieURL(id: String, ext: String?) -> String { "\(base)/movie/\(segment(user))/\(segment(pass))/\(id).\(ext ?? "mp4")" }
    func episodeURL(id: String, ext: String?) -> String { "\(base)/series/\(segment(user))/\(segment(pass))/\(id).\(ext ?? "mp4")" }

    // MARK: - Details

    private static func backdrop(_ info: [String: Any]) -> String? {
        if let arr = info["backdrop_path"] as? [Any] { return str(arr.first) }
        return str(info["backdrop_path"])
    }

    func vodInfo(id: String) async throws -> VodInfo {
        let root = try await fetch("get_vod_info", [URLQueryItem(name: "vod_id", value: id)]) as? [String: Any] ?? [:]
        let info = root["info"] as? [String: Any] ?? [:]
        let date = XtreamAPI.str(info["releasedate"]) ?? XtreamAPI.str(info["release_date"])
        return VodInfo(plot: XtreamAPI.str(info["plot"]) ?? XtreamAPI.str(info["description"]),
                       genre: XtreamAPI.str(info["genre"]),
                       cast: XtreamAPI.str(info["cast"]) ?? XtreamAPI.str(info["actors"]),
                       director: XtreamAPI.str(info["director"]),
                       rating: XtreamAPI.str(info["rating"]),
                       duration: XtreamAPI.str(info["duration"]),
                       year: date.map { String($0.prefix(4)) },
                       backdrop: XtreamAPI.backdrop(info))
    }

    func seriesInfo(id: String) async throws -> SeriesInfo {
        let root = try await fetch("get_series_info", [URLQueryItem(name: "series_id", value: id)]) as? [String: Any] ?? [:]
        let info = root["info"] as? [String: Any] ?? [:]
        var seasons: [Int: [Episode]] = [:]

        func add(_ e: [String: Any], fallbackSeason: Int) {
            guard let eid = XtreamAPI.str(e["id"]) else { return }
            let season = XtreamAPI.str(e["season"]).flatMap { Int($0) } ?? fallbackSeason
            let extra = e["info"] as? [String: Any]
            let ep = Episode(id: eid,
                             title: XtreamAPI.str(e["title"]) ?? "Episode",
                             season: season,
                             number: XtreamAPI.str(e["episode_num"]).flatMap { Int($0) } ?? 0,
                             url: episodeURL(id: eid, ext: XtreamAPI.str(e["container_extension"])),
                             plot: XtreamAPI.str(extra?["plot"]),
                             image: XtreamAPI.str(extra?["movie_image"]),
                             duration: XtreamAPI.str(extra?["duration"]))
            seasons[season, default: []].append(ep)
        }

        if let dict = root["episodes"] as? [String: Any] {
            for (key, value) in dict {
                for e in XtreamAPI.objects(value) { add(e, fallbackSeason: Int(key) ?? 0) }
            }
        } else if let arr = root["episodes"] as? [Any] {
            for (i, value) in arr.enumerated() {
                if let e = value as? [String: Any] { add(e, fallbackSeason: i + 1) }
                else { for e in XtreamAPI.objects(value) { add(e, fallbackSeason: i + 1) } }
            }
        }
        for key in seasons.keys { seasons[key]?.sort { $0.number < $1.number } }

        let date = XtreamAPI.str(info["releaseDate"]) ?? XtreamAPI.str(info["release_date"])
        return SeriesInfo(plot: XtreamAPI.str(info["plot"]), genre: XtreamAPI.str(info["genre"]), cast: XtreamAPI.str(info["cast"]),
                          rating: XtreamAPI.str(info["rating"]), year: date.map { String($0.prefix(4)) },
                          backdrop: XtreamAPI.backdrop(info) ?? XtreamAPI.str(info["cover"]), seasons: seasons)
    }

    func shortEpg(streamId: String, limit: Int = 4) async throws -> [EpgEntry] {
        let root = try await fetch("get_short_epg", [URLQueryItem(name: "stream_id", value: streamId),
                                                     URLQueryItem(name: "limit", value: String(limit))]) as? [String: Any] ?? [:]
        return XtreamAPI.objects(root["epg_listings"] ?? [Any]()).compactMap { e in
            guard let start = XtreamAPI.str(e["start_timestamp"]).flatMap({ Double($0) }),
                  let end = XtreamAPI.str(e["stop_timestamp"]).flatMap({ Double($0) }) else { return nil }
            let raw = XtreamAPI.str(e["title"]) ?? ""
            let title = Data(base64Encoded: raw).flatMap { String(data: $0, encoding: .utf8) } ?? raw
            return EpgEntry(title: title, start: Date(timeIntervalSince1970: start), end: Date(timeIntervalSince1970: end))
        }
    }
}
