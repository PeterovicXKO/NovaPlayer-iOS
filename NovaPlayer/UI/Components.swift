import SwiftUI

/// Bild aus dem Netz mit Platzhalter (Senderlogo, Poster).
struct RemoteImage: View {
    let url: String?
    var contentMode: ContentMode = .fill
    var placeholder: String = "tv"

    var body: some View {
        if let url, let u = URL(lenient: url) {
            AsyncImage(url: u) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: contentMode)
                default:
                    fallback
                }
            }
        } else {
            fallback
        }
    }

    private var fallback: some View {
        ZStack {
            Color.white.opacity(0.06)
            Image(systemName: placeholder)
                .font(.title3)
                .foregroundColor(.white.opacity(0.25))
        }
    }
}

/// Waagerechte Leiste mit „Alle“, „Favoriten“ und den Kategorien des Anbieters.
struct CategoryBar: View {
    let categories: [Category]
    @Binding var selection: String
    var showResume = false

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 8) {
                chip(Filter.all, "Alle")
                chip(Filter.favorites, "★ Favoriten")
                if showResume { chip(Filter.resume, "▶ Weiterschauen") }
                ForEach(categories) { c in
                    chip(c.id, c.name)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .frame(height: 50)
    }

    private func chip(_ id: String, _ title: String) -> some View {
        let selected = selection == id
        return Button {
            selection = id
        } label: {
            Text(title)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundColor(.white)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    Group {
                        if selected { Theme.gradient } else { Color.white.opacity(0.09) }
                    }
                )
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Ladeanzeige oder Fehlermeldung für eine Rubrik.
struct LoadingOrError: View {
    @EnvironmentObject private var store: AppStore
    let type: ContentType

    var body: some View {
        VStack(spacing: 14) {
            if let message = store.errors[type] {
                Image(systemName: "wifi.exclamationmark")
                    .font(.largeTitle)
                    .foregroundColor(Theme.muted)
                Text("Laden fehlgeschlagen")
                    .font(.headline)
                Text(message)
                    .font(.subheadline)
                    .foregroundColor(Theme.muted)
                    .multilineTextAlignment(.center)
                Button("Erneut versuchen") { store.reload(force: true) }
                    .buttonStyle(SecondaryButtonStyle())
            } else {
                ProgressView()
                    .tint(Theme.accent)
                    .scaleEffect(1.3)
                Text("\(type.label) wird geladen …")
                    .font(.subheadline)
                    .foregroundColor(Theme.muted)
            }
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct EmptyState: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundColor(Theme.muted)
            .multilineTextAlignment(.center)
            .padding(30)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

enum BrowseFilter {
    /// Wendet Kategorie und Suche an. Die Suche geht immer über alle Kategorien.
    static func apply(_ items: [StreamItem], category: String, search: String, favorites: Set<String>, resume: Set<String>) -> [StreamItem] {
        let q = search.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty { return items.filter { $0.name.localizedCaseInsensitiveContains(q) } }
        switch category {
        case Filter.all: return items
        case Filter.favorites: return favorites.isEmpty ? [] : items.filter { favorites.contains($0.key) }
        case Filter.resume: return resume.isEmpty ? [] : items.filter { resume.contains($0.key) }
        default: return items.filter { $0.categoryId == category }
        }
    }
}
