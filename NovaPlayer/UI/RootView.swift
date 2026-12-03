import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @State private var tab: String

    init() {
        // automatischer Test kann einen Reiter vorgeben
        let wanted = UserDefaults.standard.string(forKey: "screen") ?? ""
        _tab = State(initialValue: ["live", "movies", "series", "settings"].contains(wanted) ? wanted : "live")
    }

    var body: some View {
        Group {
            if store.playlists.isEmpty {
                WelcomeView()
            } else {
                tabs
            }
        }
        .fullScreenCover(item: $store.session) { session in
            PlayerScreen(session: session)
                .environmentObject(store)
        }
        .sheet(item: $store.testDetail) { item in
            NavigationStack {
                DetailView(item: item)
            }
            .environmentObject(store)
            .preferredColorScheme(.dark)
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            LiveView()
                .tabItem { Label("Live TV", systemImage: "tv") }
                .tag("live")
            VodView(type: .movie)
                .tabItem { Label("Filme", systemImage: "film") }
                .tag("movies")
            VodView(type: .series)
                .tabItem { Label("Serien", systemImage: "rectangle.stack") }
                .tag("series")
            SettingsView()
                .tabItem { Label("Einstellungen", systemImage: "gearshape") }
                .tag("settings")
        }
    }
}

/// Erster Start: noch keine Playlist vorhanden.
struct WelcomeView: View {
    @State private var adding = false

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 18) {
                Spacer()
                ZStack {
                    Circle().fill(Theme.gradient).frame(width: 96, height: 96)
                    Image(systemName: "play.fill").font(.system(size: 38)).foregroundColor(.white).offset(x: 3)
                }
                Text("Nova Player")
                    .font(.largeTitle.weight(.semibold))
                Text("Spielt deine eigenen Playlists ab:\nM3U-Link oder Xtream Codes.")
                    .font(.subheadline)
                    .foregroundColor(Theme.muted)
                    .multilineTextAlignment(.center)
                Spacer()
                Button("Playlist hinzufügen") { adding = true }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.horizontal, 28)
                    .padding(.bottom, 36)
            }
        }
        .sheet(isPresented: $adding) {
            AddPlaylistView()
        }
    }
}
