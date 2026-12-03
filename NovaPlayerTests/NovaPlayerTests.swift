import XCTest
@testable import NovaPlayer

final class M3UParserTests: XCTestCase {

    func testAttributesNamesAndGroups() {
        let text = "\u{FEFF}#EXTM3U\n" +
            "#EXTINF:-1 tvg-id=\"ard.de\" tvg-name=\"Das Erste\" tvg-logo=\"http://logo/ard.png\" group-title=\"Deutschland\",Das Erste HD\n" +
            "http://host/live/u/p/1.ts\n" +
            "#EXTINF:-1 tvg-logo=\"\" group-title=\"News, Doku\",Welt, der Sender\n" +
            "http://host/live/u/p/2.ts\n" +
            "#EXTINF:-1,Ohne Attribute\n" +
            "http://host/stream/3\n"
        let r = M3UParser.parse(text)
        let live = r.items[.live] ?? []
        XCTAssertEqual(live.count, 3)
        XCTAssertEqual(live[0].name, "Das Erste HD")
        XCTAssertEqual(live[0].logo, "http://logo/ard.png")
        XCTAssertEqual(live[0].categoryId, "Deutschland")
        XCTAssertEqual(live[0].epgId, "ard.de")
        XCTAssertEqual(live[1].name, "Welt, der Sender")
        XCTAssertEqual(live[1].categoryId, "News, Doku")
        XCTAssertNil(live[1].logo)
        XCTAssertEqual(live[2].name, "Ohne Attribute")
        XCTAssertEqual(live[2].categoryId, M3UParser.noGroup)
        XCTAssertEqual((r.categories[.live] ?? []).map { $0.name }, ["Deutschland", "News, Doku", M3UParser.noGroup])
    }

    func testMoviesAndSeriesAreSortedByURL() {
        let text = "#EXTM3U\r\n" +
            "#EXTINF:-1 group-title=\"Action\",Ein Film\r\n" +
            "http://host/movie/u/p/10.mkv\r\n" +
            "#EXTINF:-1 group-title=\"Drama\",Serie S01 E01\r\n" +
            "http://host/series/u/p/20.mp4\r\n" +
            "#EXTINF:-1,Datei\r\n" +
            "http://cdn/video/film.mp4?token=abc.def\r\n" +
            "#EXTGRP:Sport\r\n" +
            "#EXTINF:-1,Sender\r\n" +
            "http://host/play/live.m3u8\r\n"
        let r = M3UParser.parse(text)
        XCTAssertEqual(r.items[.movie]?.count, 2)
        XCTAssertEqual(r.items[.series]?.count, 1)
        XCTAssertEqual(r.items[.live]?.count, 1)
        XCTAssertEqual(r.total, 4)
        XCTAssertEqual(r.items[.movie]?.first?.name, "Ein Film")
    }

    func testFallbackNamesAndDuplicateAddresses() {
        let text = "#EXTINF:-1 tvg-name=\"Nur tvg-name\" group-title=\"A\",\n" +
            "http://host/a\n" +
            "http://host/pfad/ohne-extinf.ts\n" +
            "#EXTINF:-1,Doppelt\n" +
            "http://host/a\n"
        let live = M3UParser.parse(text).items[.live] ?? []
        XCTAssertEqual(live.count, 3)
        XCTAssertEqual(live[0].name, "Nur tvg-name")
        XCTAssertEqual(live[1].name, "ohne-extinf.ts")
        XCTAssertEqual(Set(live.map { $0.id }).count, 3, "jede Zeile braucht eine eigene Kennung")
    }

    func testLargePlaylist() {
        var text = "#EXTM3U\n"
        for i in 0..<30_000 {
            text += "#EXTINF:-1 tvg-id=\"id\(i)\" tvg-logo=\"http://l/\(i).png\" group-title=\"Gruppe \(i % 50)\",Sender \(i)\n"
            text += "http://host/live/u/p/\(i).ts\n"
        }
        let start = Date()
        let r = M3UParser.parse(text)
        let seconds = Date().timeIntervalSince(start)
        XCTAssertEqual(r.items[.live]?.count, 30_000)
        XCTAssertEqual(r.categories[.live]?.count, 50)
        XCTAssertLessThan(seconds, 20, "Parsen dauerte \(seconds) s")
    }
}

final class PlaylistTests: XCTestCase {

    func testGetPhpLinkBecomesXtream() {
        let p = Playlist.from(urlString: " anbieter.example:8080/get.php?username=max&password=geheim&type=m3u_plus ", name: "")
        XCTAssertTrue(p.isXtream)
        XCTAssertEqual(p.server, "http://anbieter.example:8080")
        XCTAssertEqual(p.username, "max")
        XCTAssertEqual(p.password, "geheim")
        XCTAssertEqual(p.name, "anbieter.example")
    }

    func testPlainLinkStaysM3U() {
        let p = Playlist.from(urlString: "https://listen.example/sport.m3u?token=abc", name: "Sport")
        XCTAssertFalse(p.isXtream)
        XCTAssertEqual(p.url, "https://listen.example/sport.m3u?token=abc")
        XCTAssertEqual(p.summary, "M3U · https://listen.example/sport.m3u")
    }

    func testStreamAddresses() {
        let api = XtreamAPI(server: "anbieter.example:8080/", user: "max", pass: "ge heim")
        XCTAssertEqual(api.liveURL(id: "7", format: "ts"), "http://anbieter.example:8080/live/max/ge%20heim/7.ts")
        XCTAssertEqual(api.movieURL(id: "9", ext: nil), "http://anbieter.example:8080/movie/max/ge%20heim/9.mp4")
        let item = StreamItem(id: "7", name: "Sender", logo: nil, url: nil, categoryId: "1", type: .live)
        let p = Playlist(name: "x", type: .xtream, server: "http://a.example", username: "u", password: "p")
        XCTAssertEqual(PlayItemFactory.make(item, playlist: p, liveFormat: "m3u8")?.url.absoluteString, "http://a.example/live/u/p/7.m3u8")
        XCTAssertNotNil(URL(lenient: "http://host/pfad mit leerzeichen/datei.ts"))
    }

    func testStableHashAndFilter() {
        XCTAssertEqual("http://a".stableHash, "http://a".stableHash)
        XCTAssertNotEqual("http://a".stableHash, "http://b".stableHash)
        let items = [
            StreamItem(id: "1", name: "Das Erste", logo: nil, url: nil, categoryId: "a", type: .live),
            StreamItem(id: "2", name: "ZDF", logo: nil, url: nil, categoryId: "b", type: .live),
        ]
        XCTAssertEqual(BrowseFilter.apply(items, category: "b", search: "", favorites: [], resume: []).map { $0.id }, ["2"])
        XCTAssertEqual(BrowseFilter.apply(items, category: "b", search: "erste", favorites: [], resume: []).map { $0.id }, ["1"])
        XCTAssertEqual(BrowseFilter.apply(items, category: Filter.favorites, search: "", favorites: ["live|2"], resume: []).map { $0.id }, ["2"])
    }
}
