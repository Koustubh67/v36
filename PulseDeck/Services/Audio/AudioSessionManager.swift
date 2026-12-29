import AVFoundation

enum AudioSessionManager {
    /// Playback category so mixes keep running with the silent switch on and in the background.
    static func configure() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setPreferredIOBufferDuration(0.010)
        } catch {
            AppLog.audio.error("Audio session configuration failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    static func activate() throws {
        try AVAudioSession.sharedInstance().setActive(true)
    }
}
