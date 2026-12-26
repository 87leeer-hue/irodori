import SwiftUI
import AVFoundation

@main
struct IrodoriApp: App {
    init() {
        AudioSessionController.activatePlayback()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

enum AudioSessionController {
    /// .playback ignores the Ring/Silent switch, so bundled official MP3s still play.
    static func activatePlayback() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            NSLog("Irodori audio session failed: \(error.localizedDescription)")
        }
    }
}
