import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var adding = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Playlists") {
                    ForEach(store.playlists) { p in
                        Button {
                            if store.activeId != p.id { store.activate(p.id) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.name).foregroundColor(.white)
                                    Text(p.summary).font(.caption).foregroundColor(Theme.muted).lineLimit(1)
                                }
                                Spacer()
                                if store.active?.id == p.id {
                                    Image(systemName: "checkmark.circle.fill").foregroundColor(Theme.accent)
                                }
                            }
                        }
                    }
                    .onDelete { offsets in
                        for id in offsets.map({ store.playlists[$0].id }) { store.remove(id) }
                    }
                    Button {
                        adding = true
                    } label: {
                        Label("Playlist hinzufügen", systemImage: "plus")
                    }
                }

                Section("Aktuelle Playlist") {
                    row("Live-Sender", count(.live))
                    row("Filme", count(.movie))
                    row("Serien", count(.series))
                    if let account = store.account {
                        if let status = account.status { row("Konto", status) }
                        row("Gültig bis", account.expires.map { dayText($0) } ?? "unbegrenzt")
                    }
                    Button("Listen neu vom Anbieter laden") { store.reload(force: true) }
                }

                Section {
                    Picker("Live-Format (Xtream)", selection: $store.liveFormat) {
                        Text("MPEG-TS").tag("ts")
                        Text("HLS").tag("m3u8")
                    }
                } header: {
                    Text("Wiedergabe")
                } footer: {
                    Text("Wenn Sender nicht starten oder stocken, das andere Format probieren.")
                }

                Section {
                    row("Version", Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")
                } footer: {
                    Text("Nova Player ist ein reiner Player und enthält keine Inhalte.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $adding) {
                AddPlaylistView()
            }
        }
    }

    private func count(_ type: ContentType) -> String {
        if let c = store.catalogs[type] { return String(c.items.count) }
        if store.errors[type] != nil { return "Fehler" }
        return "lädt …"
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundColor(Theme.muted)
        }
    }
}
