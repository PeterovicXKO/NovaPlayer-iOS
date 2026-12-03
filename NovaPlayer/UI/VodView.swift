import SwiftUI

/// Filme oder Serien als Poster-Raster.
struct VodView: View {
    @EnvironmentObject private var store: AppStore
    let type: ContentType
    @State private var category = Filter.all
    @State private var search = ""

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 12)]

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                content
            }
            .navigationTitle(type.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.bg.opacity(0.92), for: .navigationBar)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: type == .movie ? "Filme suchen" : "Serien suchen")
            .navigationDestination(for: StreamItem.self) { item in
                DetailView(item: item)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let catalog = store.catalogs[type] {
            let items = BrowseFilter.apply(catalog.items, category: category, search: search,
                                           favorites: store.favorites, resume: store.resumeKeys)
            VStack(spacing: 0) {
                CategoryBar(categories: catalog.categories, selection: $category, showResume: type == .movie)
                if items.isEmpty {
                    EmptyState(text: category == Filter.favorites && search.isEmpty
                               ? "Noch keine Favoriten.\nAuf der Detailseite kannst du Titel merken."
                               : "Nichts gefunden")
                } else {
                    grid(items)
                }
            }
        } else {
            LoadingOrError(type: type)
        }
    }

    private func grid(_ items: [StreamItem]) -> some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(items) { item in
                    if item.type == .series && item.url != nil {
                        // Serien-Einträge aus M3U-Listen sind direkt abspielbare Episoden
                        Button {
                            store.play(items: [item], selected: item)
                        } label: {
                            PosterCard(item: item, isFavorite: store.favorites.contains(item.key))
                        }
                        .buttonStyle(.plain)
                    } else {
                        NavigationLink(value: item) {
                            PosterCard(item: item, isFavorite: store.favorites.contains(item.key))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .scrollDismissesKeyboard(.immediately)
    }
}

struct PosterCard: View {
    let item: StreamItem
    let isFavorite: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .aspectRatio(2.0 / 3.0, contentMode: .fit)
                .overlay(RemoteImage(url: item.logo, placeholder: "film"))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(alignment: .topTrailing) { ratingBadge }
                .overlay(alignment: .topLeading) {
                    if isFavorite {
                        Image(systemName: "star.fill")
                            .font(.caption)
                            .foregroundColor(Theme.gold)
                            .padding(6)
                    }
                }
            Text(item.name)
                .font(.caption)
                .foregroundColor(.white)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
        }
    }

    @ViewBuilder
    private var ratingBadge: some View {
        if let text = item.rating, let value = Double(text), value > 0 {
            Text("★ " + String(format: "%.1f", value))
                .font(.caption2.weight(.semibold))
                .foregroundColor(Theme.gold)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.black.opacity(0.7))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .padding(5)
        }
    }
}
