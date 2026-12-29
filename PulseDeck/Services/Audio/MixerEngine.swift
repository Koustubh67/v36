import AVFoundation
import Observation
import UIKit

/// Owns the shared `AVAudioEngine`: two decks + sound pads + rhythm loops → master mix →
/// peak limiter → output. Exposes the crossfader, smooth hand-offs and track loading.
@MainActor
@Observable
final class MixerEngine {
    let deckA: DeckController
    let deckB: DeckController

    /// −1 = full Deck A, +1 = full Deck B.
    private(set) var crossfader: Double = -1
    private(set) var isBlending = false
    private(set) var blendProgress: Double = 0
    private(set) var activeLoops: Set<PadLoop> = []
    private(set) var loopLevel: Double = 0.8
    private(set) var padLevel: Double = 0.85
    private(set) var engineError: String?

    @ObservationIgnored private let engine: AVAudioEngine
    @ObservationIgnored private let masterMix = AVAudioMixerNode()
    @ObservationIgnored private let limiter: AVAudioUnitEffect
    @ObservationIgnored private let loopSequencer: LoopSequencer
    @ObservationIgnored private let loopChannel = AVAudioMixerNode()
    @ObservationIgnored private let padPlayer: SoundPadPlayer
    @ObservationIgnored private let resolver: TrackResolving
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var loadTasks: [DeckID: Task<Void, Never>] = [:]
    @ObservationIgnored private var transitionTask: Task<Void, Never>?
    /// Set by `DeckLoader` to tell the user when a queued song couldn't load.
    @ObservationIgnored var onLoadFailed: ((Track, String) -> Void)?
    @ObservationIgnored private var notificationTokens: [NSObjectProtocol] = []

    init(resolver: TrackResolving) {
        self.resolver = resolver
        let engine = AVAudioEngine()
        self.engine = engine

        let hardwareRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let mixFormat = AVAudioFormat(standardFormatWithSampleRate: hardwareRate > 0 ? hardwareRate : 48_000, channels: 2)!

        let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_Effect,
            componentSubType: kAudioUnitSubType_PeakLimiter,
            componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0,
            componentFlagsMask: 0
        ))
        self.limiter = limiter
        let loopSequencer = LoopSequencer(format: mixFormat)
        self.loopSequencer = loopSequencer

        engine.attach(masterMix)
        engine.attach(limiter)
        engine.attach(loopSequencer.node)
        engine.attach(loopChannel)
        engine.connect(masterMix, to: limiter, format: mixFormat)
        engine.connect(limiter, to: engine.mainMixerNode, format: mixFormat)
        engine.connect(loopSequencer.node, to: loopChannel, format: mixFormat)
        engine.connect(loopChannel, to: masterMix, fromBus: 0, toBus: masterMix.nextAvailableInputBus, format: mixFormat)
        // Pads attach and connect themselves; everything must be wired before prepare().
        padPlayer = SoundPadPlayer(engine: engine, output: masterMix, format: mixFormat)

        deckA = DeckController(id: .a, engine: engine, output: masterMix, chainFormat: Self.streamFormat, mixFormat: mixFormat)
        deckB = DeckController(id: .b, engine: engine, output: masterMix, chainFormat: Self.streamFormat, mixFormat: mixFormat)
        engine.prepare()

        let starter: () -> Void = { [weak self] in self?.startEngineIfNeeded() }
        let rebuilder: (DeckController, AVAudioFormat) -> Void = { [weak self] deck, format in
            self?.rebuildChain(for: deck, format: format)
        }
        deckA.requestEngineStart = starter
        deckB.requestEngineStart = starter
        deckA.requestGraphRebuild = rebuilder
        deckB.requestGraphRebuild = rebuilder
        loopChannel.outputVolume = Float(loopLevel)
        padPlayer.volume = Float(padLevel)
        applyCrossfader()
        observeSystemEvents()
        startTicker()
    }

    deinit {
        ticker?.invalidate()
        notificationTokens.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // MARK: Decks

    func deck(_ id: DeckID) -> DeckController { id == .a ? deckA : deckB }

    /// The deck the crossfader currently favours.
    var liveDeck: DeckController { crossfader <= 0 ? deckA : deckB }
    var incomingDeck: DeckController { deck(liveDeck.id.other) }
    var masterBPM: Double? { liveDeck.effectiveBPM ?? incomingDeck.effectiveBPM }
    var isAnythingPlaying: Bool { deckA.isPlaying || deckB.isPlaying || !activeLoops.isEmpty }

    /// Downloads (or reuses the cached file for) `track`, loads it, then analyses its waveform.
    /// If the deck is playing, the old song keeps going until the new one is ready, then they
    /// swap with a short fade and the new song carries on playing.
    func load(_ track: Track, into id: DeckID, startAt: TimeInterval = 0, tempo: Double? = nil) {
        let target = deck(id)
        loadTasks[id]?.cancel()
        let swapWhilePlaying = target.isPlaying && target.isReady
        if swapWhilePlaying {
            target.queueUpNext(track)
        } else {
            if isBlending { cancelTransition() }
            target.beginLoading(track)
            if let tempo { target.setTempo(percent: tempo) }
        }

        loadTasks[id] = Task { [weak self, weak target] in
            guard let self, let target else { return }
            do {
                let fileURL = try await self.resolver.localFile(for: track) { [weak target] progress in
                    Task { @MainActor in
                        if swapWhilePlaying {
                            target?.updateUpNextProgress(progress)
                        } else {
                            target?.updateDownloadProgress(progress)
                        }
                    }
                }
                try Task.checkCancellation()
                if swapWhilePlaying {
                    guard target.upNext?.id == track.id else { return }
                } else {
                    guard target.track?.id == track.id else { return }
                    target.markPreparing()
                }
                let opened = try await DeckController.open(fileURL)
                try Task.checkCancellation()

                if swapWhilePlaying {
                    guard target.upNext?.id == track.id else { return }
                    let keepPlaying = target.showsPlaying
                    if keepPlaying, !target.isScratching {
                        await target.fade(to: 0, over: 0.3)
                        if Task.isCancelled {
                            // A newer song took over; the old one keeps playing.
                            target.setFadeGain(1)
                            return
                        }
                    }
                    target.beginLoading(track)
                    if let tempo { target.setTempo(percent: tempo) }
                    if keepPlaying { target.setFadeGain(0) }
                    target.finishLoading(opened, startAt: startAt)
                    self.startEngineIfNeeded()
                    if keepPlaying {
                        target.play()
                        await target.fade(to: 1, over: 0.5)
                    }
                } else {
                    guard target.track?.id == track.id else { return }
                    target.finishLoading(opened, startAt: startAt)
                    // Warm the engine now so pressing Play makes sound straight away.
                    self.startEngineIfNeeded()
                }

                let peaks = try await Task.detached(priority: .utility) {
                    try WaveformAnalyzer.analyze(url: fileURL)
                }.value
                guard !Task.isCancelled, target.track?.id == track.id else { return }
                target.setPeaks(peaks)
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                if target.upNext?.id == track.id {
                    // The old song is still playing; just drop the one that failed.
                    target.clearUpNext()
                    self.onLoadFailed?(track, error.userMessage)
                    return
                }
                guard target.track?.id == track.id else { return }
                if target.isReady {
                    AppLog.audio.error("Waveform analysis failed: \(error.localizedDescription, privacy: .public)")
                } else {
                    target.failLoading(error.userMessage)
                }
            }
        }
    }

    var loadedFileURLs: Set<URL> {
        Set([deckA.loadedFileURL, deckB.loadedFileURL].compactMap { $0 })
    }

    /// Clears both decks, loops and the crossfader (used by "Delete all my data").
    func ejectAll() {
        cancelTransition()
        loadTasks.values.forEach { $0.cancel() }
        loadTasks.removeAll()
        stopAllLoops()
        padPlayer.stopAll()
        deckA.eject()
        deckB.eject()
        setCrossfader(-1)
    }

    // MARK: Crossfader

    func setCrossfader(_ value: Double) {
        crossfader = min(max(value, -1), 1)
        applyCrossfader()
    }

    /// Constant-power curve: both decks sit at −3 dB in the centre.
    nonisolated static func crossfadeGains(for value: Double) -> (a: Double, b: Double) {
        let position = (min(max(value, -1), 1) + 1) / 2
        return (cos(position * .pi / 2), sin(position * .pi / 2))
    }

    private func applyCrossfader() {
        let gains = Self.crossfadeGains(for: crossfader)
        deckA.setCrossfadeGain(gains.a)
        deckB.setCrossfadeGain(gains.b)
    }

    // MARK: Smooth hand-off

    /// Press Play on the deck nobody can hear while the other deck is playing, and PulseDeck
    /// blends into it over about 8 beats (3–6 s), then pauses the old song. Grabbing the
    /// crossfader at any moment hands control back. Returns true if a blend started.
    @discardableResult
    func playSmoothly(_ id: DeckID) -> Bool {
        let incoming = deck(id)
        let outgoing = deck(id.other)
        let gains = Self.crossfadeGains(for: crossfader)
        let incomingGain = id == .a ? gains.a : gains.b
        guard incoming.isReady, !incoming.showsPlaying, outgoing.isPlaying, incomingGain < 0.2 else {
            incoming.play()
            return false
        }
        cancelTransition()
        transitionTask = Task { [weak self] in
            await self?.blend(from: outgoing, to: incoming)
        }
        return true
    }

    /// Stops an automatic blend where it is; both songs keep playing.
    func cancelTransition() {
        transitionTask?.cancel()
        transitionTask = nil
    }

    /// Fades both decks out quickly, then pauses them (used when a preview starts).
    func pauseDecksSmoothly() {
        cancelTransition()
        stopAllLoops()
        let playing = [deckA, deckB].filter(\.showsPlaying)
        guard !playing.isEmpty else { return }
        Task {
            for step in 1...12 {
                playing.forEach { $0.setFadeGain(1 - Double(step) / 12) }
                try? await Task.sleep(nanoseconds: 20_000_000)
            }
            playing.forEach {
                $0.pause()
                $0.setFadeGain(1)
            }
        }
    }

    private func blend(from outgoing: DeckController, to incoming: DeckController) async {
        let outgoingBPM = outgoing.effectiveBPM
        // Match tempo only when the songs are already close, so the new song never
        // sounds sped up or slowed down.
        if let outgoingBPM, let own = incoming.track?.bpm, own > 0, abs(outgoingBPM / own - 1) <= 0.06 {
            incoming.setTempo(percent: (outgoingBPM / own - 1) * 100)
        }
        let duration = min(max(8 * 60 / (outgoingBPM ?? 120), 3), 6)
        let savedIncomingLow = incoming.eqLow
        let savedOutgoingLow = outgoing.eqLow
        let savedOutgoingFilter = outgoing.filter
        let startValue = crossfader
        let endValue: Double = incoming.id == .b ? 1 : -1
        let startDate = Date()
        var bassSwapped = false
        var finished = false

        isBlending = true
        blendProgress = 0
        incoming.setEQ(.low, value: -1)
        incoming.play()

        while !Task.isCancelled {
            // Someone paused or replaced the new song: stop helping.
            guard incoming.showsPlaying else { break }
            let t = min(1, Date().timeIntervalSince(startDate) / duration)
            let eased = t * t * (3 - 2 * t)
            setCrossfader(startValue + (endValue - startValue) * eased)
            outgoing.setFilter(savedOutgoingFilter + (0.7 - savedOutgoingFilter) * t)
            if t >= 0.5 && !bassSwapped {
                bassSwapped = true
                outgoing.setEQ(.low, value: -1)
                incoming.setEQ(.low, value: savedIncomingLow)
            }
            blendProgress = t
            if t >= 1 {
                finished = true
                break
            }
            try? await Task.sleep(nanoseconds: 33_000_000)
        }

        if finished {
            setCrossfader(endValue)
            outgoing.pause()
        }
        incoming.setEQ(.low, value: savedIncomingLow)
        outgoing.setEQ(.low, value: savedOutgoingLow)
        outgoing.setFilter(savedOutgoingFilter)
        isBlending = false
        blendProgress = 0
    }

    // MARK: Sound pads & rhythm loops

    func triggerPad(_ sound: PadSound) {
        startEngineIfNeeded()
        guard engine.isRunning else { return }
        padPlayer.trigger(sound)
    }

    func setPadLevel(_ value: Double) {
        padLevel = min(max(value, 0), 1)
        padPlayer.volume = Float(padLevel)
    }

    func toggleLoop(_ loop: PadLoop) {
        let wasSilent = activeLoops.isEmpty
        if activeLoops.contains(loop) {
            activeLoops.remove(loop)
            loopSequencer.setEnabled(false, for: loop)
        } else {
            activeLoops.insert(loop)
            loopSequencer.bpm = loopBPM
            if wasSilent { loopSequencer.restartPattern() }
            loopSequencer.setEnabled(true, for: loop)
            startEngineIfNeeded()
        }
    }

    func stopAllLoops() {
        for loop in activeLoops { loopSequencer.setEnabled(false, for: loop) }
        activeLoops.removeAll()
    }

    func setLoopLevel(_ value: Double) {
        loopLevel = min(max(value, 0), 1)
        loopChannel.outputVolume = Float(loopLevel)
    }

    /// Tempo the loops follow: the live deck's BPM, or 100 when nothing is loaded.
    var loopBPM: Double { masterBPM ?? 100 }

    // MARK: Engine lifecycle

    /// Audius serves 48 kHz stereo MP3, so deck chains run at this format by default.
    static let streamFormat = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!

    /// Rewires one deck for a file in a different format. AVAudioEngine throws if nodes in a
    /// prepared graph are reconnected with a new format, so: pause the other deck, stop
    /// (which releases the prepared graph), rewire, prepare, restart, resume.
    private func rebuildChain(for deck: DeckController, format: AVAudioFormat) {
        let other = self.deck(deck.id.other)
        let resumeOther = other.isPlaying
        AppLog.audio.notice("Rewiring deck \(deck.id.title, privacy: .public) for \(format.sampleRate, privacy: .public) Hz")
        if resumeOther { other.pause() }
        let wasRunning = engine.isRunning
        engine.stop()
        padPlayer.stopAll()
        deck.rewire(format: format)
        engine.prepare()
        if wasRunning || resumeOther || !activeLoops.isEmpty { startEngineIfNeeded() }
        // Stopping the engine can drop scheduled segments; reschedule from the saved playhead.
        if other.isReady { other.seek(to: other.position) }
        if resumeOther { other.play() }
    }

    private func startEngineIfNeeded() {
        guard !engine.isRunning else { return }
        do {
            try AudioSessionManager.activate()
            try engine.start()
            engineError = nil
        } catch {
            engineError = "Audio output is unavailable right now."
            AppLog.audio.error("Engine start failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func startTicker() {
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func tick() {
        deckA.tick()
        deckB.tick()
        if !activeLoops.isEmpty {
            loopSequencer.bpm = loopBPM
        }
    }

    private func observeSystemEvents() {
        let center = NotificationCenter.default
        notificationTokens.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let rawType = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            MainActor.assumeIsolated {
                guard let self, rawType == AVAudioSession.InterruptionType.began.rawValue else { return }
                self.deckA.handleEngineStopped()
                self.deckB.handleEngineStopped()
            }
        })
        notificationTokens.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
        ) { [weak self] note in
            let rawReason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            MainActor.assumeIsolated {
                // Headphones pulled / speaker lost: stop instead of blasting the room.
                guard let self, rawReason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
                AppLog.audio.notice("Output device lost; pausing decks")
                self.deckA.handleEngineStopped()
                self.deckB.handleEngineStopped()
            }
        })
        notificationTokens.append(center.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                // The hardware format/route was renegotiated and the engine stopped itself.
                // Restart and carry on from the same playhead (Apple's recommended handling).
                guard let self else { return }
                let resume = [self.deckA, self.deckB].filter(\.isPlaying)
                AppLog.audio.notice("Engine configuration changed; resuming \(resume.count, privacy: .public) deck(s)")
                self.deckA.handleEngineStopped()
                self.deckB.handleEngineStopped()
                self.padPlayer.stopAll()
                if !resume.isEmpty || !self.activeLoops.isEmpty { self.startEngineIfNeeded() }
                resume.forEach { $0.play() }
            }
        })
        notificationTokens.append(center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                // Don't hold the audio session (and battery) in the background when silent.
                guard let self, !self.isAnythingPlaying, self.engine.isRunning else { return }
                self.engine.pause()
            }
        })
    }
}
