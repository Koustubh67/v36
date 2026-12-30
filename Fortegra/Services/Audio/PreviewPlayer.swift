import AVFoundation
import Observation

/// "Listen first": plays a song straight from its stream (or imported file) without
/// touching the decks, so people can hear it before deciding to mix it.
/// Starting a preview pauses the decks; loading a song or pressing play on a deck stops it.
@MainActor
@Observable
final class PreviewPlayer {
    private(set) var track: Track?
    private(set) var isPlaying = false
    private(set) var isBuffering = false
    /// 0…1 through the song.
    private(set) var progress: Double = 0

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private let catalog: MusicCatalogProviding
    @ObservationIgnored private let localLibrary: LocalMusicLibrary
    @ObservationIgnored private let mixer: MixerEngine
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var fadeInPending = false
    @ObservationIgnored private var fadeTask: Task<Void, Never>?

    init(catalog: MusicCatalogProviding, localLibrary: LocalMusicLibrary, mixer: MixerEngine) {
        self.catalog = catalog
        self.localLibrary = localLibrary
        self.mixer = mixer
        player.automaticallyWaitsToMinimizeStalling = true
        // Lives as long as the app (owned by AppContainer); observers capture weakly.
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated { self?.updateProgress(time) }
        }
        statusObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let status = player.timeControlStatus
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.statusChanged(status) }
            }
        }
    }

    func isPreviewing(_ track: Track) -> Bool { self.track?.id == track.id }

    /// Tap on a song: start it, or pause/resume if it's already the preview.
    func toggle(_ track: Track) {
        if isPreviewing(track) {
            isPlaying ? pause() : resume()
        } else {
            start(track)
        }
    }

    func pause() {
        fadeTask?.cancel()
        player.pause()
        player.volume = 1
        fadeInPending = false
        isPlaying = false
    }

    func resume() {
        guard track != nil else { return }
        pauseDecks()
        if progress >= 0.999 { player.seek(to: .zero) }
        player.play()
        isPlaying = true
    }

    func stop() {
        guard track != nil else { return }
        fadeTask?.cancel()
        fadeInPending = false
        player.volume = 1
        player.pause()
        player.replaceCurrentItem(with: nil)
        removeEndObserver()
        track = nil
        isPlaying = false
        isBuffering = false
        progress = 0
    }

    // MARK: Private

    private func start(_ track: Track) {
        let url = track.source == .local ? localLibrary.fileURL(for: track) : catalog.streamURL(for: track)
        guard let url else { return }
        pauseDecks()
        removeEndObserver()
        // Silence the previous song right now. Swapping items alone lets AVPlayer keep
        // playing the old song until the new one has buffered (1–3 s on a stream).
        fadeTask?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        player.volume = 0
        fadeInPending = true
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isPlaying = false
                self?.progress = 1
            }
        }
        self.track = track
        progress = 0
        try? AudioSessionManager.activate()
        player.play()
        isPlaying = true
    }

    private func statusChanged(_ status: AVPlayer.TimeControlStatus) {
        isBuffering = status == .waitingToPlayAtSpecifiedRate
        // Fade the new song in the moment its sound actually starts.
        guard status == .playing, fadeInPending else { return }
        fadeInPending = false
        fadeTask?.cancel()
        fadeTask = Task { [weak self] in
            for step in 1...15 {
                try? await Task.sleep(nanoseconds: 20_000_000)
                guard let self, !Task.isCancelled else { return }
                self.player.volume = Float(step) / 15
            }
        }
    }

    /// One thing at a time: a preview over a playing mix would be a mess.
    private func pauseDecks() {
        mixer.pauseDecksSmoothly()
    }

    private func updateProgress(_ time: CMTime) {
        guard track != nil else { return }
        // Safety net: never leave a playing preview silent if the status change was missed.
        if fadeInPending, player.timeControlStatus == .playing { statusChanged(.playing) }
        let itemDuration = player.currentItem?.duration.seconds ?? .nan
        let total = itemDuration.isFinite && itemDuration > 0 ? itemDuration : (track?.duration ?? 0)
        guard total > 0, time.seconds.isFinite else { return }
        progress = min(max(time.seconds / total, 0), 1)
    }

    private func removeEndObserver() {
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
    }
}
