import AVFoundation
import SwiftUI

@main
struct NovaPlayerApp: App {
    @StateObject private var store = AppStore()

    init() {
        // Ton auch bei stummgeschaltetem Klingelton, wie bei jeder Video-App
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}
