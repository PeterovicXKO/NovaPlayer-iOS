import Foundation
import SwiftUI

/// Zentraler Zustand der App: Playlists, Kataloge, Favoriten, Wiedergabepositionen.
@MainActor
final class AppStore: ObservableObject {
    @Published private(set) var playlists: [Playlist] = []
    @Published private(set) var activeId: String?
    @Published private(set) var catalogs: [ContentType: Catalog] = [:]
    @Published private(set) var loading: Set<ContentType> = []
    @Published private(set) var errors: [ContentType: String] = [:]
    @Published private(set) var favorites: Set<String> = []
    @Published private(set) var resumeKeys: Set<String> = []
    @Published private(set) var account: AccountInfo?
    @Published var session: PlayerSession?
    @Published var liveFormat: String {
        didSet { UserDefaults.standard.set(liveFormat, forKey: "liveFormat") }
    }

    /// Nur für den automatischen Test: Bildschirm, der direkt nach dem Start geöffnet wird.
    let testScreen: String?
    @Published var testDetail: StreamItem?

    private var loadTask: Task<Void, Never>?
    private var positions: [String: Double] = [:]

    init() {
        let d = UserDefaults.standard
        liveFormat = d.string(forKey: "liveFormat") ?? "ts"
        testScreen = d.string(forKey: "screen")
        if let data = d.data(forKey: "playlists"), let list = try? JSONDecoder().decode([Playlist].self, from: data) {
            playlists = list
        }
        activeId = d.string(forKey: "active")
        positions = d.dictionary(forKey: "positions") as? [String: Double] ?? [:]

        // automatischer Test: Demo-Anbieter eintragen
        if let demo = d.string(forKey: "demoServer") {
            let p = Playlist(id: "demo", name: "Test Xtream", type: .xtream, server: demo, username: "test", password: "test")
            playlists = [p]
            activeId = p.id
        } else if let demo = d.string(forKey: "demoM3U") {
            let p = Playlist(id: "demo-m3u", name: "Test M3U", type: .m3u, url: demo)
            playlists = [p]
            activeId = p.id
        }
        if active == nil { activeId = playlists.first?.id }
        loadPerPlaylistState()
        reload(force: false)
    }

    var active: Playlist? { playlists.first { $0.id == activeId } ?? playlists.first }

    // MARK: - Playlists

    private func persistPlaylists() {
        let d = UserDefaults.standard
        if let data = try? JSONEncoder().encode(playlists) { d.set(data, forKey: "playlists") }
        d.set(activeId, forKey: "active")
    }

    func add(_ p: Playlist) {
        playlists.removeAll { $0.id == p.id }
        playlists.append(p)
        activate(p.id)
    }

    func remove(_ id: String) {
        playlists.removeAll { $0.id == id }
        UserDefaults.standard.removeObject(forKey: "fav_" + id)
        positions = positions.filter { !$0.key.hasPrefix(id + "#") }
        UserDefaults.standard.set(positions, forKey: "positions")
        CatalogLoader.forget(id)
        if activeId == id || active == nil {
            activate(playlists.first?.id)
        } else {
            persistPlaylists()
        }
    }

    func activate(_ id: String?) {
        activeId = id
        persistPlaylists()
        loadPerPlaylistState()
        reload(force: false)
    }

    private func loadPerPlaylistState() {
        let pid = active?.id ?? ""
        favorites = Set(UserDefaults.standard.stringArray(forKey: "fav_" + pid) ?? [])
        refreshResumeKeys()
    }

    // MARK: - Kataloge

    /// Lädt Live, Filme und Serien nacheinander. `force` holt frische Daten vom Anbieter.
    func reload(force: Bool) {
        loadTask?.cancel()
        catalogs = [:]
        errors = [:]
        loading = []
        account = nil
        guard let p = active else {
            writeStatus()
            return
        }
        loadTask = Task { [weak self] in
            for type in ContentType.allCases {
                if Task.isCancelled { return }
                // bei M3U liefert der erste Abruf bereits alle drei Arten
                await self?.load(type, playlist: p, force: force)
            }
            if Task.isCancelled { return }
            if p.isXtream, let info = try? await XtreamAPI(p).account() {
                if !Task.isCancelled { self?.account = info }
            }
            self?.writeStatus()
            self?.openTestScreen()
        }
    }

    private func load(_ type: ContentType, playlist p: Playlist, force: Bool) async {
        if catalogs[type] != nil { return }
        loading.insert(type)
        do {
            let result = try await CatalogLoader.load(playlist: p, type: type, force: force)
            if Task.isCancelled || active?.id != p.id { return }
            for (t, catalog) in result { catalogs[t] = catalog }
        } catch {
            if Task.isCancelled || active?.id != p.id { return }
            errors[type] = error.localizedDescription
        }
        loading.remove(type)
    }

    // MARK: - Favoriten und Fortsetzen

    func toggleFavorite(_ key: String) {
        if favorites.contains(key) { favorites.remove(key) } else { favorites.insert(key) }
        UserDefaults.standard.set(Array(favorites), forKey: "fav_" + (active?.id ?? ""))
    }

    private func positionKey(_ key: String) -> String { (active?.id ?? "") + "#" + key }

    func position(for key: String) -> Double { positions[positionKey(key)] ?? 0 }

    /// Merkt sich die Stelle, außer ganz am Anfang oder kurz vor Schluss.
    func savePosition(key: String, seconds: Double, duration: Double) {
        let k = positionKey(key)
        if duration > 0, seconds > 10, seconds < duration - 15 {
            positions[k] = seconds
        } else {
            positions.removeValue(forKey: k)
        }
        UserDefaults.standard.set(positions, forKey: "positions")
        refreshResumeKeys()
    }

    private func refreshResumeKeys() {
        let prefix = (active?.id ?? "") + "#"
        resumeKeys = Set(positions.keys.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) })
    }

    // MARK: - Wiedergabe

    func play(items: [StreamItem], selected: StreamItem, resume: Bool = true) {
        guard let index = items.firstIndex(where: { $0.id == selected.id }) else { return }
        let playlist = active
        let format = liveFormat
        session = PlayerSession(count: items.count, startIndex: index, resume: resume) { i in
            guard items.indices.contains(i) else { return nil }
            return PlayItemFactory.make(items[i], playlist: playlist, liveFormat: format)
        }
    }

    func play(episodes: [Episode], index: Int, seriesName: String, logo: String?) {
        guard episodes.indices.contains(index) else { return }
        session = PlayerSession(count: episodes.count, startIndex: index, resume: true) { i in
            guard episodes.indices.contains(i), let url = URL(lenient: episodes[i].url) else { return nil }
            let e = episodes[i]
            return PlayItem(key: e.key, title: "\(seriesName) – S\(e.season) E\(e.number)  \(e.title)", url: url,
                            logo: e.image ?? logo, live: false, streamId: nil)
        }
    }

    // MARK: - Hilfen für den automatischen Test

    private(set) var playerStatus: [String: Any] = [:]

    func reportPlayer(_ info: [String: Any]) {
        playerStatus = info
        writeStatus()
    }

    /// Schreibt den Zustand in eine Datei, die das Testskript ausliest.
    func writeStatus() {
        guard UserDefaults.standard.string(forKey: "demoServer") != nil || UserDefaults.standard.string(forKey: "demoM3U") != nil else { return }
        var status: [String: Any] = [
            "live": catalogs[.live]?.items.count ?? -1,
            "movie": catalogs[.movie]?.items.count ?? -1,
            "series": catalogs[.series]?.items.count ?? -1,
            "errors": errors.map { "\($0.key.rawValue): \($0.value)" },
            "account": account?.status ?? "",
            "resume": resumeKeys.count,
        ]
        status["player"] = playerStatus
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        if let data = try? JSONSerialization.data(withJSONObject: status, options: [.prettyPrinted]) {
            try? data.write(to: docs.appendingPathComponent("status.json"), options: .atomic)
        }
    }

    private func openTestScreen() {
        guard let screen = testScreen else { return }
        switch screen {
        case "player":
            if let items = catalogs[.live]?.items, items.count > 1 { play(items: items, selected: items[1]) }
        case "movieplayer":
            if let items = catalogs[.movie]?.items, let first = items.first { play(items: [first], selected: first) }
        case "detail":
            testDetail = catalogs[.movie]?.items.first
        case "seriesdetail":
            testDetail = catalogs[.series]?.items.first
        default:
            break
        }
    }
}
