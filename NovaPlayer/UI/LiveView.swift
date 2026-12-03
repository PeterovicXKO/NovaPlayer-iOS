import SwiftUI

struct LiveView: View {
    @EnvironmentObject private var store: AppStore
    @State private var category = Filter.all
    @State private var search = ""

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                content
            }
            .navigationTitle("Live TV")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.bg.opacity(0.92), for: .navigationBar)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Sender suchen")
        }
    }

    @ViewBuilder
    private var content: some View {
        if let catalog = store.catalogs[.live] {
            let items = BrowseFilter.apply(catalog.items, category: category, search: search,
                                           favorites: store.favorites, resume: [])
            VStack(spacing: 0) {
                CategoryBar(categories: catalog.categories, selection: $category)
                if items.isEmpty {
                    EmptyState(text: category == Filter.favorites && search.isEmpty
                               ? "Noch keine Favoriten.\nWische einen Sender nach links, um ihn zu merken."
                               : "Keine Sender gefunden")
                } else {
                    channelList(items)
                }
            }
        } else {
            LoadingOrError(type: .live)
        }
    }

    private func channelList(_ items: [StreamItem]) -> some View {
        List(items) { item in
            Button {
                store.play(items: items, selected: item)
            } label: {
                ChannelRow(item: item, isFavorite: store.favorites.contains(item.key))
            }
            .buttonStyle(.plain)
            .listRowBackground(Color.white.opacity(0.04))
            .listRowSeparatorTint(Theme.line)
            .swipeActions(edge: .trailing) {
                Button {
                    store.toggleFavorite(item.key)
                } label: {
                    Label("Favorit", systemImage: store.favorites.contains(item.key) ? "star.slash" : "star.fill")
                }
                .tint(Theme.gold)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
    }
}

struct ChannelRow: View {
    let item: StreamItem
    let isFavorite: Bool

    var body: some View {
        HStack(spacing: 12) {
            RemoteImage(url: item.logo, contentMode: .fit)
                .frame(width: 58, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(item.name)
                .font(.body)
                .lineLimit(1)
            Spacer(minLength: 4)
            if isFavorite {
                Image(systemName: "star.fill")
                    .font(.footnote)
                    .foregroundColor(Theme.gold)
            }
            Image(systemName: "play.circle.fill")
                .font(.title3)
                .foregroundStyle(Theme.accent)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}
