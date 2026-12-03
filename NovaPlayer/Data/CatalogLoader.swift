import Foundation

/// Lädt Kataloge vom Anbieter und hält sie auf dem Gerät vor, damit die Listen beim nächsten Start sofort da sind.
enum CatalogLoader {
    static let maxAge: TimeInterval = 12 * 60 * 60

    private static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("catalog", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func file(_ playlistId: String, _ type: ContentType) -> URL {
        directory.appendingPathComponent("\(playlistId)_\(type.rawValue).json")
    }

    static func readCache(_ url: URL) -> Catalog? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Catalog.self, from: data)
    }

    static func writeCache(_ catalog: Catalog, to url: URL) {
        guard let data = try? JSONEncoder().encode(catalog) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func forget(_ playlistId: String) {
        for type in ContentType.allCases { try? FileManager.default.removeItem(at: file(playlistId, type)) }
    }

    /// - Returns: bei Xtream nur die angefragte Art, bei M3U alle drei (eine Datei enthält alles).
    static func load(playlist p: Playlist, type: ContentType, force: Bool) async throws -> [ContentType: Catalog] {
        let cacheFile = file(p.id, type)
        var stale: Catalog?
        if !force, let cached = readCache(cacheFile) {
            if Date().timeIntervalSince(cached.savedAt) < maxAge { return [type: cached] }
            stale = cached
        }
        do {
            if p.isXtream {
                let api = XtreamAPI(p)
                // nacheinander: viele Anbieter erlauben nur eine Verbindung gleichzeitig
                let categories = try await api.categories(type)
                let items = try await api.streams(type)
                let catalog = Catalog(categories: categories, items: items, savedAt: Date())
                writeCache(catalog, to: cacheFile)
                return [type: catalog]
            }
            let parsed = M3UParser.parse(try await Net.text(p.url))
            if parsed.total == 0 { throw AppError("In der Playlist wurden keine Einträge gefunden") }
            var out: [ContentType: Catalog] = [:]
            for t in ContentType.allCases {
                let catalog = Catalog(categories: parsed.categories[t] ?? [], items: parsed.items[t] ?? [], savedAt: Date())
                writeCache(catalog, to: file(p.id, t))
                out[t] = catalog
            }
            return out
        } catch {
            // Anbieter nicht erreichbar: lieber die letzte bekannte Liste zeigen
            if let old = stale ?? readCache(cacheFile) { return [type: old] }
            throw error
        }
    }
}

enum PlayItemFactory {
    static func make(_ item: StreamItem, playlist: Playlist?, liveFormat: String) -> PlayItem? {
        var address = item.url
        if address == nil, let p = playlist, p.isXtream {
            let api = XtreamAPI(p)
            switch item.type {
            case .live: address = api.liveURL(id: item.id, format: liveFormat)
            case .movie: address = api.movieURL(id: item.id, ext: item.ext)
            case .series: address = nil
            }
        }
        guard let address, let url = URL(lenient: address) else { return nil }
        return PlayItem(key: item.key, title: item.name, url: url, logo: item.logo, live: item.type == .live,
                        streamId: (playlist?.isXtream ?? false) ? item.id : nil)
    }
}
