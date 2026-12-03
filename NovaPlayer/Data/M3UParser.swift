import Foundation

/// Zeilenweiser M3U-Parser. Liest auch Listen mit zehntausenden Einträgen zügig.
enum M3UParser {
    static let noGroup = "Ohne Kategorie"
    private static let vodExtensions: Set<String> = ["mp4", "mkv", "avi", "mov", "m4v", "webm", "wmv", "flv", "mpg", "mpeg"]

    struct Result {
        var categories: [ContentType: [Category]] = [:]
        var items: [ContentType: [StreamItem]] = [:]
        var total: Int { items.values.reduce(0) { $0 + $1.count } }
    }

    static func parse(_ text: String) -> Result {
        var result = Result()
        var seenGroups: [ContentType: Set<String>] = [:]
        var seenIds: [ContentType: Set<String>] = [:]
        var name: String?
        var logo: String?
        var group: String?
        var tvgId: String?

        text.enumerateLines { raw, _ in
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.unicodeScalars.first == "\u{FEFF}" {
                var scalars = line.unicodeScalars
                scalars.removeFirst()
                line = String(scalars).trimmingCharacters(in: .whitespaces)
            }
            if line.isEmpty { return }

            if line.hasPrefix("#") {
                let head = line.prefix(8).uppercased()
                if head.hasPrefix("#EXTINF") {
                    logo = attribute(line, "tvg-logo")
                    group = attribute(line, "group-title")
                    tvgId = attribute(line, "tvg-id")
                    var title = ""
                    let rest = line[attributesEnd(line)...]
                    if let comma = rest.firstIndex(of: ",") {
                        title = String(rest[rest.index(after: comma)...]).trimmingCharacters(in: .whitespaces)
                    }
                    if title.isEmpty { title = attribute(line, "tvg-name") ?? "" }
                    name = title.isEmpty ? nil : title
                } else if head.hasPrefix("#EXTGRP:") {
                    let g = String(line.dropFirst(8)).trimmingCharacters(in: .whitespaces)
                    if !g.isEmpty { group = g }
                }
                return
            }

            // alles andere ist eine Stream-Adresse
            let url = line
            let type = classify(url)
            let g = group ?? noGroup
            if seenGroups[type, default: []].insert(g).inserted {
                result.categories[type, default: []].append(Category(id: g, name: g))
            }
            let fallback = url.components(separatedBy: "?").first?.components(separatedBy: "/").last ?? url
            var id = url.stableHash
            if !seenIds[type, default: []].insert(id).inserted {
                // dieselbe Adresse mehrfach in der Liste: trotzdem eindeutige Kennung vergeben
                id += "-" + String(result.items[type]?.count ?? 0)
                seenIds[type, default: []].insert(id)
            }
            result.items[type, default: []].append(
                StreamItem(id: id, name: name ?? fallback, logo: logo, url: url, categoryId: g, type: type, epgId: tvgId)
            )
            name = nil
            logo = nil
            group = nil
            tvgId = nil
        }
        return result
    }

    /// Wert eines Attributs wie tvg-logo="…" oder nil.
    static func attribute(_ line: String, _ key: String) -> String? {
        var range = line.startIndex..<line.endIndex
        while let r = line.range(of: key + "=\"", options: .caseInsensitive, range: range) {
            let startsCleanly: Bool
            if r.lowerBound == line.startIndex {
                startsCleanly = true
            } else {
                let before = line[line.index(before: r.lowerBound)]
                startsCleanly = before == " " || before == "\t"
            }
            if startsCleanly {
                guard let close = line[r.upperBound...].firstIndex(of: "\"") else { return nil }
                let value = String(line[r.upperBound..<close]).trimmingCharacters(in: .whitespaces)
                return value.isEmpty ? nil : value
            }
            range = r.upperBound..<line.endIndex
        }
        return nil
    }

    /// Position hinter dem letzten key="value"-Attribut; dahinter folgt ", Titel".
    static func attributesEnd(_ line: String) -> String.Index {
        var position = line.startIndex
        var end = line.startIndex
        while let r = line.range(of: "=\"", range: position..<line.endIndex) {
            guard let close = line[r.upperBound...].firstIndex(of: "\"") else { break }
            end = line.index(after: close)
            position = end
        }
        return end
    }

    static func classify(_ url: String) -> ContentType {
        let path = (url.components(separatedBy: "?").first ?? url).lowercased()
        if path.contains("/movie/") { return .movie }
        if path.contains("/series/") { return .series }
        if let dot = path.lastIndex(of: "."), vodExtensions.contains(String(path[path.index(after: dot)...])) { return .movie }
        return .live
    }
}
