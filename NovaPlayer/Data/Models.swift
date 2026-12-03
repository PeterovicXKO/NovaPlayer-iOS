import Foundation

enum ContentType: String, Codable, CaseIterable, Hashable {
    case live, movie, series

    var label: String {
        switch self {
        case .live: return "Live TV"
        case .movie: return "Filme"
        case .series: return "Serien"
        }
    }
}

struct Playlist: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case m3u, xtream }

    var id: String = UUID().uuidString
    var name: String
    var type: Kind
    var url: String = ""
    var server: String = ""
    var username: String = ""
    var password: String = ""

    var isXtream: Bool { type == .xtream }

    /// Kurzbeschreibung ohne Passwort
    var summary: String {
        if isXtream { return "Xtream Codes · \(server) · \(username)" }
        return "M3U · " + (url.components(separatedBy: "?").first ?? url)
    }

    /// get.php?username=…&password=… Links werden als Xtream erkannt (Kategorien, EPG, Serien).
    static func from(urlString raw: String, name: String) -> Playlist {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        if !lower.hasPrefix("http://") && !lower.hasPrefix("https://") { text = "http://" + text }
        let cleanName = name.trimmingCharacters(in: .whitespaces)
        if let c = URLComponents(string: text), c.path.hasSuffix("get.php"),
           let user = c.queryItems?.first(where: { $0.name == "username" })?.value, !user.isEmpty,
           let pass = c.queryItems?.first(where: { $0.name == "password" })?.value, !pass.isEmpty,
           let scheme = c.scheme, let host = c.host {
            let port = c.port.map { ":\($0)" } ?? ""
            return Playlist(name: cleanName.isEmpty ? host : cleanName, type: .xtream,
                            server: "\(scheme)://\(host)\(port)", username: user, password: pass)
        }
        return Playlist(name: cleanName.isEmpty ? "Meine Playlist" : cleanName, type: .m3u, url: text)
    }

    static func xtream(server: String, username: String, password: String, name: String) -> Playlist {
        let s = server.trimmingCharacters(in: .whitespacesAndNewlines)
        let host = URLComponents(string: XtreamAPI.normalize(s))?.host
        let cleanName = name.trimmingCharacters(in: .whitespaces)
        return Playlist(name: cleanName.isEmpty ? (host ?? "Xtream") : cleanName, type: .xtream, server: s,
                        username: username.trimmingCharacters(in: .whitespaces),
                        password: password.trimmingCharacters(in: .whitespaces))
    }
}

struct Category: Codable, Identifiable, Hashable {
    let id: String
    let name: String
}

/// Ein Eintrag im Katalog. Bei Xtream ist `url` leer und wird erst beim Abspielen gebaut.
struct StreamItem: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let logo: String?
    let url: String?
    let categoryId: String
    let type: ContentType
    var epgId: String? = nil
    var rating: String? = nil
    var year: String? = nil
    var ext: String? = nil

    var key: String { type.rawValue + "|" + id }
}

struct Catalog: Codable {
    var categories: [Category]
    var items: [StreamItem]
    var savedAt: Date
}

struct PlayItem: Hashable {
    let key: String
    let title: String
    let url: URL
    let logo: String?
    let live: Bool
    let streamId: String?
}

struct Episode: Identifiable, Hashable {
    let id: String
    let title: String
    let season: Int
    let number: Int
    let url: String
    let plot: String?
    let image: String?
    let duration: String?

    var key: String { "EP|" + id }
}

struct SeriesInfo {
    var plot: String?
    var genre: String?
    var cast: String?
    var rating: String?
    var year: String?
    var backdrop: String?
    var seasons: [Int: [Episode]]
}

struct VodInfo {
    var plot: String?
    var genre: String?
    var cast: String?
    var director: String?
    var rating: String?
    var duration: String?
    var year: String?
    var backdrop: String?
}

struct EpgEntry: Identifiable {
    let id = UUID()
    let title: String
    let start: Date
    let end: Date
}

struct AccountInfo {
    var status: String?
    var expires: Date?
    var maxConnections: String?
}

struct AppError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Eine laufende Wiedergabe: eine Liste zum Durchschalten und der Startpunkt.
struct PlayerSession: Identifiable {
    let id = UUID()
    let count: Int
    let startIndex: Int
    let resume: Bool
    let provider: (Int) -> PlayItem?
}

enum Filter {
    static let all = "__all"
    static let favorites = "__fav"
    static let resume = "__resume"
}

extension URL {
    /// Wie URL(string:), verzeiht aber Leerzeichen und Sonderzeichen in Playlist-Adressen.
    init?(lenient string: String) {
        let s = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if let u = URL(string: s), u.scheme != nil {
            self = u
            return
        }
        var allowed = CharacterSet.urlQueryAllowed
        allowed.insert(charactersIn: "#%")
        guard let enc = s.addingPercentEncoding(withAllowedCharacters: allowed), let u = URL(string: enc), u.scheme != nil else {
            return nil
        }
        self = u
    }
}

extension String {
    /// Gleichbleibende Prüfsumme (FNV-1a) – Swifts hashValue ändert sich bei jedem Start.
    var stableHash: String {
        var h: UInt64 = 0xcbf29ce484222325
        for b in utf8 {
            h ^= UInt64(b)
            h = h &* 0x100000001b3
        }
        return String(h, radix: 16)
    }
}
