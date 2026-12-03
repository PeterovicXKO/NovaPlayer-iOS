import SwiftUI

/// Playlist eintragen: M3U-Link oder Xtream-Zugangsdaten.
struct AddPlaylistView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode = "m3u"
    @State private var name = ""
    @State private var url = ""
    @State private var server = ""
    @State private var username = ""
    @State private var password = ""
    @State private var working = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Art", selection: $mode) {
                        Text("M3U-Link").tag("m3u")
                        Text("Xtream Codes").tag("xtream")
                    }
                    .pickerStyle(.segmented)
                }
                Section("Name (optional)") {
                    TextField("z. B. Wohnzimmer", text: $name)
                }
                if mode == "m3u" {
                    Section("Playlist-Adresse") {
                        TextField("http://anbieter.example/liste.m3u", text: $url, axis: .vertical)
                            .lineLimit(1...4)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Aus Zwischenablage einfügen") {
                            if let text = UIPasteboard.general.string { url = text.trimmingCharacters(in: .whitespacesAndNewlines) }
                        }
                    }
                } else {
                    Section("Zugangsdaten") {
                        TextField("Server, z. B. http://anbieter.example:8080", text: $server)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Benutzername", text: $username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Passwort", text: $password)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }
                if let problem {
                    Section {
                        Text(problem).foregroundColor(.red)
                    }
                }
            }
            .navigationTitle("Playlist hinzufügen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if working {
                        ProgressView()
                    } else {
                        Button("Speichern") { Task { await save() } }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    @MainActor
    private func save() async {
        problem = nil
        let playlist: Playlist
        if mode == "xtream" {
            guard !server.trimmingCharacters(in: .whitespaces).isEmpty, !username.isEmpty, !password.isEmpty else {
                problem = "Bitte Server, Benutzername und Passwort ausfüllen."
                return
            }
            playlist = Playlist.xtream(server: server, username: username, password: password, name: name)
        } else {
            guard !url.trimmingCharacters(in: .whitespaces).isEmpty else {
                problem = "Bitte eine Playlist-Adresse eingeben."
                return
            }
            playlist = Playlist.from(urlString: url, name: name)
        }
        if playlist.isXtream {
            working = true
            defer { working = false }
            do {
                _ = try await XtreamAPI(playlist).account()
            } catch {
                problem = "Login fehlgeschlagen: \(error.localizedDescription)"
                return
            }
        }
        store.add(playlist)
        dismiss()
    }
}
