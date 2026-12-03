import MobileVLCKit
import SwiftUI
import UIKit

/// Vollbild-Player. Tippen blendet die Bedienung ein und aus.
struct PlayerScreen: View {
    let session: PlayerSession
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm = PlayerViewModel()
    @State private var controlsVisible = true
    @State private var hideTask: Task<Void, Never>?
    @State private var scrubbing = false
    @State private var scrubValue = 0.0
    /// Nur für den automatischen Test: Bedienung bleibt eingeblendet.
    private let keepControls = UserDefaults.standard.bool(forKey: "keepControls")

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VLCVideoView(player: vm.player)
                .ignoresSafeArea()
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { toggleControls() }
            if vm.buffering && vm.message == nil {
                ProgressView().tint(.white).scaleEffect(1.4)
            }
            if let message = vm.message {
                Text(message)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .padding(16)
                    .background(Color.black.opacity(0.75))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(30)
            }
            if controlsVisible { controls }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            vm.start(session: session, store: store)
            scheduleHide()
        }
        .onDisappear { vm.stop() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            vm.persist()
        }
    }

    private var controls: some View {
        VStack(spacing: 0) {
            topBar
            Spacer()
            centerButtons
            Spacer()
            if !vm.live { bottomBar }
        }
        .background(
            LinearGradient(colors: [.black.opacity(0.75), .clear, .clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        )
        .transition(.opacity)
    }

    private var topBar: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .padding(10)
                    .background(Color.white.opacity(0.15))
                    .clipShape(Circle())
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(vm.title)
                    .font(.headline)
                    .lineLimit(1)
                if !vm.epg.isEmpty {
                    Text(vm.epg)
                        .font(.footnote)
                        .foregroundColor(.white.opacity(0.85))
                        .lineLimit(2)
                }
            }
            Spacer()
            trackMenu
        }
        .foregroundColor(.white)
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }

    private var trackMenu: some View {
        Menu {
            if !vm.audioTracks.isEmpty {
                Section("Audiospur") {
                    ForEach(vm.audioTracks) { t in
                        Button {
                            vm.selectAudio(t.id)
                        } label: {
                            Label(t.name, systemImage: t.id == vm.currentAudio ? "checkmark" : "speaker.wave.2")
                        }
                    }
                }
            }
            if !vm.subtitleTracks.isEmpty {
                Section("Untertitel") {
                    ForEach(vm.subtitleTracks) { t in
                        Button {
                            vm.selectSubtitle(t.id)
                        } label: {
                            Label(t.name, systemImage: t.id == vm.currentSubtitle ? "checkmark" : "captions.bubble")
                        }
                    }
                }
            }
            if vm.audioTracks.isEmpty && vm.subtitleTracks.isEmpty {
                Text("Keine weiteren Spuren")
            }
        } label: {
            Image(systemName: "captions.bubble")
                .font(.headline)
                .padding(10)
                .background(Color.white.opacity(0.15))
                .clipShape(Circle())
        }
        .simultaneousGesture(TapGesture().onEnded { scheduleHide() })
    }

    private var centerButtons: some View {
        HStack(spacing: 44) {
            if vm.live {
                roundButton("chevron.backward", size: 26) { vm.step(-1); scheduleHide() }
                    .opacity(session.count > 1 ? 1 : 0.3)
            } else {
                roundButton("gobackward.10", size: 26) { vm.seek(by: -10); scheduleHide() }
            }
            roundButton(vm.playing ? "pause.fill" : "play.fill", size: 34) { vm.togglePlay(); scheduleHide() }
            if vm.live {
                roundButton("chevron.forward", size: 26) { vm.step(1); scheduleHide() }
                    .opacity(session.count > 1 ? 1 : 0.3)
            } else {
                roundButton("goforward.10", size: 26) { vm.seek(by: 10); scheduleHide() }
            }
        }
        .foregroundColor(.white)
    }

    private func roundButton(_ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: size + 34, height: size + 34)
                .background(Color.black.opacity(0.35))
                .clipShape(Circle())
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 4) {
            Slider(
                value: Binding(get: { scrubbing ? scrubValue : vm.position }, set: { scrubValue = $0 }),
                in: 0...max(vm.duration, 1),
                onEditingChanged: { editing in
                    if editing {
                        scrubValue = vm.position
                        scrubbing = true
                        hideTask?.cancel()
                    } else {
                        vm.seek(to: scrubValue)
                        scrubbing = false
                        scheduleHide()
                    }
                }
            )
            .tint(Theme.accent)
            HStack {
                Text(formatTime(scrubbing ? scrubValue : vm.position))
                Spacer()
                Text(formatTime(vm.duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundColor(.white.opacity(0.85))
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 14)
    }

    private func toggleControls() {
        withAnimation(.easeInOut(duration: 0.2)) { controlsVisible.toggle() }
        if controlsVisible { scheduleHide() }
    }

    private func scheduleHide() {
        hideTask?.cancel()
        if keepControls { return }
        hideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            if Task.isCancelled || scrubbing { return }
            withAnimation(.easeInOut(duration: 0.3)) { controlsVisible = false }
        }
    }
}

/// Fläche, in die VLC das Bild zeichnet.
struct VLCVideoView: UIViewRepresentable {
    let player: VLCMediaPlayer

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        player.drawable = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct TrackOption: Identifiable, Hashable {
    let id: Int32
    let name: String
}

@MainActor
final class PlayerViewModel: NSObject, ObservableObject, VLCMediaPlayerDelegate {
    let player = VLCMediaPlayer()

    @Published var title = ""
    @Published var epg = ""
    @Published var live = false
    @Published var playing = false
    @Published var buffering = true
    @Published var position = 0.0
    @Published var duration = 0.0
    @Published var message: String?
    @Published var audioTracks: [TrackOption] = []
    @Published var subtitleTracks: [TrackOption] = []
    @Published var currentAudio: Int32 = -1
    @Published var currentSubtitle: Int32 = -1

    private var session: PlayerSession?
    private weak var store: AppStore?
    private var index = 0
    private var current: PlayItem?
    private var pendingResume = 0.0
    private var everPlayed = false
    private var retries = 0
    private var readyCount = 0
    private var lastStatusWrite = 0.0
    private var lastProgressSave = 0.0
    private var epgTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var stopped = false

    func start(session: PlayerSession, store: AppStore) {
        self.session = session
        self.store = store
        player.delegate = self
        play(index: session.startIndex, resume: session.resume)
    }

    func stop() {
        stopped = true
        retryTask?.cancel()
        epgTask?.cancel()
        saveProgress()
        player.delegate = nil
        // stop() kann kurz blockieren – nicht im Oberflächen-Thread ausführen
        let p = player
        DispatchQueue.global(qos: .userInitiated).async { p.stop() }
    }

    private func play(index newIndex: Int, resume: Bool) {
        guard let session, let item = session.provider(newIndex) else {
            message = "Für diesen Eintrag gibt es keine Stream-Adresse."
            buffering = false
            return
        }
        saveProgress()
        retryTask?.cancel()
        index = newIndex
        current = item
        title = item.title
        live = item.live
        epg = ""
        message = nil
        buffering = true
        playing = false
        position = 0
        duration = 0
        everPlayed = false
        retries = 0
        audioTracks = []
        subtitleTracks = []
        pendingResume = (!item.live && resume) ? (store?.position(for: item.key) ?? 0) : 0
        open(item)
        loadEpg(item)
        report()
    }

    private func open(_ item: PlayItem) {
        let media = VLCMedia(url: item.url)
        media.addOption(":network-caching=1500")
        media.addOption(":http-user-agent=" + Net.userAgent)
        media.addOption(":http-reconnect")
        player.media = media
        player.play()
    }

    // MARK: - Bedienung

    func togglePlay() {
        if player.isPlaying {
            player.pause()
            playing = false
        } else {
            player.play()
            playing = true
        }
    }

    func step(_ delta: Int) {
        guard let session, session.count > 1 else { return }
        let next = ((index + delta) % session.count + session.count) % session.count
        play(index: next, resume: false)
    }

    func seek(by seconds: Double) {
        guard !live else { return }
        seek(to: position + seconds)
    }

    func seek(to seconds: Double) {
        guard !live, duration > 0 else { return }
        let target = min(max(seconds, 0), max(duration - 2, 0))
        player.time = VLCTime(int: Int32(target * 1000))
        position = target
    }

    func selectAudio(_ id: Int32) {
        player.currentAudioTrackIndex = id
        currentAudio = id
    }

    func selectSubtitle(_ id: Int32) {
        player.currentVideoSubTitleIndex = id
        currentSubtitle = id
    }

    // MARK: - Rückmeldungen von VLC

    nonisolated func mediaPlayerStateChanged(_ aNotification: Notification) {
        Task { @MainActor in self.handleState() }
    }

    nonisolated func mediaPlayerTimeChanged(_ aNotification: Notification) {
        Task { @MainActor in self.handleTime() }
    }

    private func handleState() {
        if stopped { return }
        switch player.state {
        case .opening, .buffering:
            if !player.isPlaying { buffering = true }
        case .playing:
            playing = true
            buffering = false
            message = nil
        case .paused:
            playing = false
            buffering = false
        case .ended:
            ended()
        case .error:
            failed()
        case .stopped:
            playing = false
        default:
            break
        }
        report()
    }

    private func handleTime() {
        if stopped { return }
        position = Double(player.time.intValue) / 1000
        if let length = player.media?.length.intValue, length > 0 { duration = Double(length) / 1000 }
        buffering = false
        playing = true
        message = nil
        if !everPlayed {
            everPlayed = true
            retries = 0
            readyCount += 1
            if pendingResume > 0 {
                player.time = VLCTime(int: Int32(pendingResume * 1000))
                pendingResume = 0
            }
            refreshTracks()
        }
        let now = Date().timeIntervalSince1970
        if now - lastStatusWrite > 1 {
            lastStatusWrite = now
            if audioTracks.isEmpty { refreshTracks() }
            report()
        }
        // Stelle regelmäßig merken – auch wenn die App später hart beendet wird
        if now - lastProgressSave > 5 {
            lastProgressSave = now
            saveProgress()
        }
    }

    private func refreshTracks() {
        audioTracks = PlayerViewModel.tracks(names: player.audioTrackNames, ids: player.audioTrackIndexes)
            .filter { $0.id >= 0 }
        subtitleTracks = PlayerViewModel.tracks(names: player.videoSubTitlesNames, ids: player.videoSubTitlesIndexes)
        currentAudio = player.currentAudioTrackIndex
        currentSubtitle = player.currentVideoSubTitleIndex
    }

    private static func tracks(names: [Any]?, ids: [Any]?) -> [TrackOption] {
        let n = names as? [String] ?? []
        let i = ids as? [NSNumber] ?? []
        return zip(i, n).map { TrackOption(id: $0.int32Value, name: $1) }
    }

    private func ended() {
        guard let item = current else { return }
        if item.live {
            // Livestream vom Anbieter beendet -> neu verbinden
            reconnect(after: 1.0)
            return
        }
        store?.savePosition(key: item.key, seconds: 0, duration: 0)
        if let session, index < session.count - 1 {
            play(index: index + 1, resume: false)
        } else {
            playing = false
            message = "Ende"
        }
    }

    private func failed() {
        guard let item = current else { return }
        retries += 1
        if item.live && retries <= 4 {
            message = "Verbindung wird wiederhergestellt …"
            reconnect(after: 1.2 * Double(retries))
        } else {
            buffering = false
            playing = false
            message = "Der Stream kann nicht abgespielt werden."
        }
    }

    private func reconnect(after seconds: Double) {
        retryTask?.cancel()
        retryTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if Task.isCancelled || self.stopped { return }
            guard let item = self.current else { return }
            self.everPlayed = false
            self.buffering = true
            self.open(item)
        }
    }

    // MARK: - Fortschritt, Programm, Teststatus

    /// Merkt die aktuelle Stelle (z. B. wenn die App in den Hintergrund geht).
    func persist() { saveProgress() }

    private func saveProgress() {
        guard let item = current, !item.live, everPlayed, duration > 0 else { return }
        store?.savePosition(key: item.key, seconds: position, duration: duration)
    }

    private func loadEpg(_ item: PlayItem) {
        epgTask?.cancel()
        guard item.live, let sid = item.streamId, let playlist = store?.active, playlist.isXtream else { return }
        let api = XtreamAPI(playlist)
        epgTask = Task { @MainActor in
            guard let list = try? await api.shortEpg(streamId: sid, limit: 2), !Task.isCancelled else { return }
            var lines: [String] = []
            if let now = list.first { lines.append("Jetzt \(clockTime(now.start))–\(clockTime(now.end))  \(now.title)") }
            if list.count > 1 { lines.append("Danach \(clockTime(list[1].start))  \(list[1].title)") }
            self.epg = lines.joined(separator: "\n")
        }
    }

    private func report() {
        store?.reportPlayer([
            "title": title,
            "live": live,
            "playing": playing,
            "position": position,
            "duration": duration,
            "ready": readyCount,
            "index": index,
            "audioTracks": audioTracks.count,
            "subtitleTracks": subtitleTracks.count,
            "message": message ?? "",
        ])
    }
}
