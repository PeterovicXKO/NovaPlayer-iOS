import SwiftUI

/// Detailseite für Filme (Infos, Abspielen, Fortsetzen) und Serien (Staffeln, Episoden).
struct DetailView: View {
    @EnvironmentObject private var store: AppStore
    let item: StreamItem

    @State private var plot: String?
    @State private var meta: [String] = []
    @State private var cast: String?
    @State private var backdrop: String?
    @State private var seasons: [Int: [Episode]] = [:]
    @State private var season = 0
    @State private var loading = false
    @State private var problem: String?

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    buttons
                    if let plot, !plot.isEmpty {
                        Text(plot)
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.9))
                    }
                    if let cast, !cast.isEmpty {
                        Text(cast)
                            .font(.footnote)
                            .foregroundColor(Theme.muted)
                    }
                    if loading { ProgressView().tint(Theme.accent) }
                    if let problem {
                        Text(problem).font(.footnote).foregroundColor(.red.opacity(0.9))
                    }
                    if item.type == .series { episodes }
                }
                .padding(16)
            }
        }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.bg.opacity(0.92), for: .navigationBar)
        .task { await load() }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            Color.clear
                .frame(width: 120, height: 180)
                .overlay(RemoteImage(url: item.logo, placeholder: "film"))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 8) {
                Text(item.name)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(meta, id: \.self) { line in
                    Text(line)
                        .font(.subheadline)
                        .foregroundColor(Theme.accent)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var buttons: some View {
        let position = store.position(for: item.key)
        let favorite = store.favorites.contains(item.key)
        return VStack(spacing: 10) {
            if item.type == .movie {
                if position > 0 {
                    Button("Fortsetzen bei \(formatTime(position))") { store.play(items: [item], selected: item, resume: true) }
                        .buttonStyle(PrimaryButtonStyle())
                    Button("Von vorn abspielen") { store.play(items: [item], selected: item, resume: false) }
                        .buttonStyle(SecondaryButtonStyle())
                } else {
                    Button("Abspielen") { store.play(items: [item], selected: item, resume: false) }
                        .buttonStyle(PrimaryButtonStyle())
                }
            }
            Button {
                store.toggleFavorite(item.key)
            } label: {
                Label(favorite ? "Favorit entfernen" : "Als Favorit merken", systemImage: favorite ? "star.fill" : "star")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }

    @ViewBuilder
    private var episodes: some View {
        let keys = seasons.keys.sorted()
        if !keys.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(keys, id: \.self) { s in
                        Button("Staffel \(s)") { season = s }
                            .font(.subheadline.weight(season == s ? .semibold : .regular))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(season == s ? Theme.accent.opacity(0.35) : Color.white.opacity(0.09))
                            .clipShape(Capsule())
                    }
                }
            }
            let list = seasons[season] ?? []
            VStack(spacing: 8) {
                ForEach(Array(list.enumerated()), id: \.element.id) { index, episode in
                    Button {
                        store.play(episodes: list, index: index, seriesName: item.name, logo: item.logo)
                    } label: {
                        EpisodeRow(episode: episode, position: store.position(for: episode.key))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @MainActor
    private func load() async {
        meta = [item.year, item.rating.map { "★ " + $0 }].compactMap { $0 }
        guard let playlist = store.active, playlist.isXtream else { return }
        let api = XtreamAPI(playlist)
        loading = true
        defer { loading = false }
        do {
            if item.type == .series {
                let info = try await api.seriesInfo(id: item.id)
                plot = info.plot
                cast = info.cast.map { "Mit: " + $0 }
                backdrop = info.backdrop
                meta = [info.year ?? item.year, (info.rating ?? item.rating).map { "★ " + $0 }, info.genre].compactMap { $0 }
                seasons = info.seasons
                season = info.seasons.keys.sorted().first ?? 0
                if info.seasons.isEmpty { problem = "Keine Episoden gefunden." }
            } else {
                let info = try await api.vodInfo(id: item.id)
                plot = info.plot
                let people = [info.director.map { "Regie: " + $0 }, info.cast.map { "Mit: " + $0 }].compactMap { $0 }
                cast = people.isEmpty ? nil : people.joined(separator: "\n")
                backdrop = info.backdrop
                meta = [info.year ?? item.year, (info.rating ?? item.rating).map { "★ " + $0 }, info.duration, info.genre].compactMap { $0 }
            }
        } catch {
            if item.type == .series { problem = "Serie konnte nicht geladen werden: \(error.localizedDescription)" }
        }
    }
}

struct EpisodeRow: View {
    let episode: Episode
    let position: Double

    var body: some View {
        HStack(spacing: 12) {
            Color.clear
                .frame(width: 110, height: 62)
                .overlay(RemoteImage(url: episode.image, placeholder: "play.rectangle"))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text("\(episode.number). \(episode.title)")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(detail)
                    .font(.caption)
                    .foregroundColor(Theme.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
    }

    private var detail: String {
        var parts: [String] = []
        if let d = episode.duration { parts.append(d) }
        if position > 0 { parts.append("weiter bei \(formatTime(position))") }
        if let p = episode.plot, !p.isEmpty { parts.append(p) }
        return parts.joined(separator: " · ")
    }
}
