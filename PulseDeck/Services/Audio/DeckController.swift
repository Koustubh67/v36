import Accelerate
import AVFoundation
import Observation

enum DeckError: LocalizedError {
    case unreadable

    var errorDescription: String? { "This track couldn't be decoded." }
}

/// One DJ deck: player → time/pitch (tempo + key lock) → 3-band EQ + resonant filter →
/// echo → reverb → channel fader. Observable state drives the deck UI; audio nodes are
/// ignored by observation.
@MainActor
@Observable
final class DeckController {
    enum EQBand: CaseIterable {
        case high, mid, low

        var title: String {
            switch self {
            case .high: "HI"
            case .mid: "MID"
            case .low: "LOW"
            }
        }
    }

    static let hotCueCount = 4
    static let loopSizes: [Double] = [1, 2, 4, 8]
    /// 33⅓ rpm platter: one revolution ≈ 1.8 s of audio.
    static let secondsPerRevolution = 1.8

    let id: DeckID

    private(set) var track: Track?
    private(set) var loadState: DeckLoadState = .empty
    private(set) var isPlaying = false
    private(set) var position: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var peaks: [Float] = []
    private(set) var overview: [Float] = []
    private(set) var tempoPercent: Double = 0
    private(set) var keyLock = true
    private(set) var eqHigh: Double = 0
    private(set) var eqMid: Double = 0
    private(set) var eqLow: Double = 0
    private(set) var filter: Double = 0
    private(set) var volume: Double = 0.9
    private(set) var echoOn = false
    private(set) var reverbOn = false
    private(set) var cuePoint: TimeInterval = 0
    private(set) var hotCues: [TimeInterval?] = Array(repeating: nil, count: DeckController.hotCueCount)
    private(set) var activeLoopBeats: Double?
    /// Output level 0…1 (dB-scaled, smoothed) for the LED meter.
    private(set) var level: Double = 0
    /// True while a finger is on the record (vinyl mode).
    private(set) var isScratching = false
    /// Whether the record spins on again when the finger lets go.
    private(set) var resumesAfterScratch = false
    /// A song waiting to replace the one that's playing. The old song keeps playing until
    /// the new one is ready, then they swap with a quick fade (no silence, no click).
    private(set) var upNext: Track?
    private(set) var upNextProgress: Double = 0

    /// What the play key shows: a record held under the finger that will spin on release
    /// still counts as playing.
    var showsPlaying: Bool { isPlaying || (isScratching && resumesAfterScratch) }

    var rate: Double { 1 + tempoPercent / 100 }
    var effectiveBPM: Double? {
        guard let bpm = track?.bpm, bpm > 0 else { return nil }
        return bpm * rate
    }
    var isReady: Bool { loadState == .ready }
    var progress: Double { duration > 0 ? min(1, position / duration) : 0 }
    var remaining: TimeInterval { max(0, duration - position) }

    func eqValue(_ band: EQBand) -> Double {
        switch band {
        case .high: eqHigh
        case .mid: eqMid
        case .low: eqLow
        }
    }

    // MARK: Audio graph

    @ObservationIgnored private let engine: AVAudioEngine
    @ObservationIgnored private let player = AVAudioPlayerNode()
    @ObservationIgnored private let timePitch = AVAudioUnitTimePitch()
    @ObservationIgnored private let eq = AVAudioUnitEQ(numberOfBands: 4)
    @ObservationIgnored private let delay = AVAudioUnitDelay()
    @ObservationIgnored private let reverb = AVAudioUnitReverb()
    @ObservationIgnored private let channel = AVAudioMixerNode()
    @ObservationIgnored private let meter = LevelTap()
    @ObservationIgnored private var file: AVAudioFile?
    @ObservationIgnored private var connectedFormat: AVAudioFormat?
    @ObservationIgnored private var segmentStartFrame: AVAudioFramePosition = 0
    @ObservationIgnored private var loop: LoopRegion?
    @ObservationIgnored private var crossfadeGain: Double = 1
    /// Short fades for song swaps and pausing; multiplies volume × crossfader.
    @ObservationIgnored private var fadeGain: Double = 1
    @ObservationIgnored private var scratchReader: AVAudioFile?
    @ObservationIgnored private var lastScratchUpdate: TimeInterval = 0
    @ObservationIgnored private let grains = GrainCounter()
    /// Set by the mixer; starts the shared engine on demand.
    @ObservationIgnored var requestEngineStart: () -> Void = {}
    /// Set by the mixer; safely rewires this deck's chain for a new file format. Rewiring a
    /// prepared/running graph throws inside AVAudioEngine, so the mixer stops it first.
    @ObservationIgnored var requestGraphRebuild: (DeckController, AVAudioFormat) -> Void = { deck, format in
        deck.rewire(format: format)
    }

    private struct LoopRegion {
        let start: AVAudioFramePosition
        let length: AVAudioFramePosition
    }

    /// - Parameters:
    ///   - chainFormat: format the player/effects run at (the catalog's native format, so
    ///     normal loads never rewire the graph).
    ///   - mixFormat: format of the master bus; the channel mixer converts between the two.
    init(id: DeckID, engine: AVAudioEngine, output: AVAudioMixerNode, chainFormat: AVAudioFormat, mixFormat: AVAudioFormat) {
        self.id = id
        self.engine = engine
        let nodes: [AVAudioNode] = [player, timePitch, eq, delay, reverb, channel]
        nodes.forEach { engine.attach($0) }
        configureEffects()
        connectChain(format: chainFormat)
        engine.connect(channel, to: output, fromBus: 0, toBus: output.nextAvailableInputBus, format: mixFormat)
        applyOutputGain()
        let meter = meter
        channel.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
            meter.ingest(buffer)
        }
    }

    /// Reconnects player → effects → channel at `format`. Only call while the engine is stopped.
    func rewire(format: AVAudioFormat) {
        connectChain(format: format)
    }

    // MARK: Loading

    func beginLoading(_ track: Track) {
        player.stop()
        isPlaying = false
        upNext = nil
        upNextProgress = 0
        fadeGain = 1
        applyOutputGain()
        file = nil
        self.track = track
        loadState = .downloading(0)
        position = 0
        duration = track.duration
        peaks = []
        overview = []
        cuePoint = 0
        hotCues = Array(repeating: nil, count: Self.hotCueCount)
        activeLoopBeats = nil
        loop = nil
        cancelScratch()
        scratchReader = nil
        tempoPercent = 0
        applyRate()
    }

    func updateDownloadProgress(_ progress: Double) {
        if case .downloading = loadState { loadState = .downloading(progress) }
    }

    func queueUpNext(_ track: Track) {
        upNext = track
        upNextProgress = 0
    }

    func updateUpNextProgress(_ progress: Double) {
        if upNext != nil { upNextProgress = progress }
    }

    func clearUpNext() {
        upNext = nil
        upNextProgress = 0
    }

    /// Smoothly changes this deck's level. Finishes instantly if the task is cancelled.
    func fade(to target: Double, over seconds: Double) async {
        let start = fadeGain
        let steps = max(1, Int(seconds * 60))
        for step in 1...steps {
            fadeGain = start + (target - start) * Double(step) / Double(steps)
            applyOutputGain()
            try? await Task.sleep(nanoseconds: 16_000_000)
        }
    }

    func setFadeGain(_ value: Double) {
        fadeGain = min(max(value, 0), 1)
        applyOutputGain()
    }

    /// Opens and measures a file away from the main thread. Reading `length` scans the whole
    /// MP3 the first time, which is what made switching songs stutter.
    nonisolated static func open(_ fileURL: URL) async throws -> OpenedAudioFile {
        try await Task.detached(priority: .userInitiated) {
            let audioFile = try AVAudioFile(forReading: fileURL)
            let format = audioFile.processingFormat
            let length = audioFile.length
            guard length > 0, format.sampleRate > 0, (1...2).contains(format.channelCount) else {
                throw DeckError.unreadable
            }
            return OpenedAudioFile(file: audioFile, length: length, format: format)
        }.value
    }

    func markPreparing() {
        if case .downloading = loadState { loadState = .preparing }
    }

    func finishLoading(fileURL: URL, startAt: TimeInterval = 0) throws {
        loadState = .preparing
        let audioFile = try AVAudioFile(forReading: fileURL)
        let format = audioFile.processingFormat
        guard audioFile.length > 0, format.sampleRate > 0, (1...2).contains(format.channelCount) else {
            throw DeckError.unreadable
        }
        finishLoading(OpenedAudioFile(file: audioFile, length: audioFile.length, format: format), startAt: startAt)
    }

    func finishLoading(_ opened: OpenedAudioFile, startAt: TimeInterval = 0) {
        let audioFile = opened.file
        let format = opened.format
        if !Self.formatsMatch(format, connectedFormat) {
            requestGraphRebuild(self, format)
        }

        file = audioFile
        duration = Double(opened.length) / format.sampleRate
        let start = frame(for: startAt)
        schedule(from: start)
        position = seconds(for: start)
        cuePoint = position
        loadState = .ready
        updateDelayTime()
    }

    /// The file on the deck right now (kept when freeing up space).
    var loadedFileURL: URL? { file?.url.standardizedFileURL }

    func setPeaks(_ values: [Float]) {
        peaks = values
        overview = WaveformMath.resample(values, to: 160)
    }

    func failLoading(_ message: String) {
        loadState = .failed(message)
    }

    // MARK: Transport

    func togglePlay() {
        showsPlaying ? pause() : play()
    }

    func play() {
        if isScratching {
            resumesAfterScratch = true
            return
        }
        guard isReady, file != nil, !isPlaying else { return }
        if position >= duration - 0.05 {
            schedule(from: 0)
            position = 0
        }
        requestEngineStart()
        player.play()
        isPlaying = true
    }

    func pause() {
        if isScratching {
            resumesAfterScratch = false
            return
        }
        guard isPlaying else { return }
        let current = currentFrame()
        player.stop()
        isPlaying = false
        clearLoopState()
        schedule(from: current)
        position = seconds(for: current)
    }

    func seek(to time: TimeInterval) {
        guard file != nil else { return }
        if isScratching {
            // The hand owns the record; release re-arms playback from here.
            position = min(max(time, 0), duration)
            return
        }
        let target = frame(for: time)
        player.stop()
        clearLoopState()
        schedule(from: target)
        position = seconds(for: target)
        if isPlaying {
            requestEngineStart()
            player.play()
        }
    }

    func seek(fraction: Double) {
        seek(to: min(max(fraction, 0), 1) * duration)
    }

    /// CDJ-style CUE: while playing, jump back to the cue point and stop; while stopped,
    /// set the cue point here.
    func cueTapped() {
        guard isReady else { return }
        if isPlaying {
            player.stop()
            isPlaying = false
            clearLoopState()
            let target = frame(for: cuePoint)
            schedule(from: target)
            position = seconds(for: target)
        } else {
            cuePoint = position
        }
    }

    func hotCueTapped(_ index: Int) {
        guard isReady, hotCues.indices.contains(index) else { return }
        if let cue = hotCues[index] {
            seek(to: cue)
            if !isPlaying { play() }
        } else {
            hotCues[index] = position
        }
    }

    func clearHotCue(_ index: Int) {
        guard hotCues.indices.contains(index) else { return }
        hotCues[index] = nil
    }

    // MARK: Loops

    func toggleLoop(beats: Double) {
        if activeLoopBeats == beats {
            exitLoop()
            return
        }
        guard isReady, !isScratching, let file else { return }
        let sampleRate = file.processingFormat.sampleRate
        let bpm = track?.bpm ?? 120
        let length = AVAudioFramePosition((beats * 60.0 / bpm) * sampleRate)
        let start = loop?.start ?? currentFrame()
        guard length > 0, start + length <= file.length,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(length))
        else { return }

        // Stop first: the player must not be reading the file while we read the loop.
        player.stop()
        do {
            file.framePosition = start
            try file.read(into: buffer, frameCount: AVAudioFrameCount(length))
        } catch {
            schedule(from: start)
            return
        }
        loop = LoopRegion(start: start, length: length)
        activeLoopBeats = beats
        segmentStartFrame = start
        player.scheduleBuffer(buffer, at: nil, options: [.loops], completionHandler: nil)
        requestEngineStart()
        player.play()
        isPlaying = true
    }

    func exitLoop() {
        guard loop != nil else { return }
        let current = currentFrame()
        player.stop()
        clearLoopState()
        schedule(from: current)
        position = seconds(for: current)
        if isPlaying {
            requestEngineStart()
            player.play()
        }
    }

    // MARK: Tempo

    func setTempo(percent: Double) {
        tempoPercent = min(max(percent, -50), 50)
        applyRate()
    }

    /// Matches this deck's tempo to `target` BPM, choosing half/double time if closer.
    func sync(toBPM target: Double) {
        guard let own = track?.bpm, own > 0, target > 0 else { return }
        let ratio = [target / own, (target * 2) / own, target / (own * 2)]
            .min { abs($0 - 1) < abs($1 - 1) } ?? 1
        setTempo(percent: (ratio - 1) * 100)
    }

    func toggleKeyLock() {
        keyLock.toggle()
        applyRate()
    }

    // MARK: Scratch (vinyl mode)

    /// Platter drag. The record stops under the finger and follows it exactly — playing or
    /// paused — and you hear the audio the needle passes over, forwards or backwards.
    func jog(degrees: Double) {
        guard isReady, file != nil else { return }
        if !isScratching { beginScratch() }
        scratch(to: position + degrees / 360 * Self.secondsPerRevolution)
    }

    /// Finger lifted: carry on from wherever the record was left.
    func endJog() {
        guard isScratching else { return }
        let resume = resumesAfterScratch
        cancelScratch()
        if resume {
            requestEngineStart()
            player.play()
            isPlaying = true
        }
    }

    private func beginScratch() {
        resumesAfterScratch = isPlaying
        let current = currentFrame()
        player.stop()
        isPlaying = false
        clearLoopState()
        position = seconds(for: current)
        if let url = file?.url, scratchReader?.url != url {
            scratchReader = try? AVAudioFile(forReading: url)
        }
        // Scratching is raw varispeed: no tempo stretch and no key lock.
        timePitch.rate = 1
        timePitch.pitch = 0
        lastScratchUpdate = ProcessInfo.processInfo.systemUptime
        isScratching = true
    }

    /// Drops any queued scratch audio and re-arms normal playback from the current spot.
    private func cancelScratch() {
        guard isScratching else { return }
        isScratching = false
        resumesAfterScratch = false
        player.stop()
        grains.reset()
        applyRate()
        schedule(from: frame(for: position))
    }

    /// Moves the record to `target` and plays the slice it passed over, resampled into the
    /// time the finger took — so pitch rises with speed and reverses with direction.
    private func scratch(to target: TimeInterval) {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = min(max(now - lastScratchUpdate, 1.0 / 240), 0.1)
        lastScratchUpdate = now
        let from = position
        let to = min(max(target, 0), duration)
        position = to
        guard abs(to - from) > 0.0005, let reader = scratchReader,
              let grain = Self.scratchGrain(reader: reader, from: from, to: to, outputSeconds: elapsed)
        else { return }
        // The finger outran playback: drop the backlog so the sound stays glued to the hand.
        if grains.pending >= 3 {
            player.stop()
            grains.reset()
        }
        grains.increment()
        let counter = grains
        player.scheduleBuffer(grain, completionCallbackType: .dataConsumed) { _ in counter.decrement() }
        requestEngineStart()
        player.play()
    }

    /// Reads the audio between `from` and `to` and resamples it to `outputSeconds` long,
    /// reversed when moving backwards. Speed is capped at 8× so a flick can't read seconds.
    nonisolated static func scratchGrain(reader: AVAudioFile, from: TimeInterval, to: TimeInterval, outputSeconds: Double) -> AVAudioPCMBuffer? {
        let format = reader.processingFormat
        let sampleRate = format.sampleRate
        let channelCount = Int(format.channelCount)
        guard sampleRate > 0, outputSeconds > 0, channelCount > 0 else { return nil }
        let forward = to >= from
        let span = min(abs(to - from), outputSeconds * 8)
        let readStart = forward ? from : from - span
        let startFrame = AVAudioFramePosition((max(0, readStart) * sampleRate).rounded())
        let available = reader.length - startFrame
        let inFrames = AVAudioFrameCount(min(max(2, Int64((span * sampleRate).rounded())), max(0, available)))
        let outFrames = AVAudioFrameCount(max(16, (outputSeconds * sampleRate).rounded()))
        guard inFrames >= 2,
              let source = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: inFrames),
              let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: outFrames)
        else { return nil }
        reader.framePosition = startFrame
        guard (try? reader.read(into: source, frameCount: inFrames)) != nil, source.frameLength >= 2,
              let input = source.floatChannelData, let out = output.floatChannelData
        else { return nil }
        output.frameLength = outFrames
        let last = Double(source.frameLength - 1)
        let step = last / Double(max(1, outFrames - 1))
        for channel in 0..<channelCount {
            let src = input[channel]
            let dst = out[channel]
            for index in 0..<Int(outFrames) {
                let travelled = Double(index) * step
                let position = forward ? travelled : last - travelled
                let lower = Int(position)
                let upper = min(lower + 1, Int(last))
                let fraction = Float(position - Double(lower))
                dst[index] = src[lower] + (src[upper] - src[lower]) * fraction
            }
        }
        return output
    }

    // MARK: EQ, filter, FX, levels

    func setEQ(_ band: EQBand, value: Double) {
        let clamped = Self.clampUnit(value)
        switch band {
        case .high:
            eqHigh = clamped
            eq.bands[2].gain = Self.eqGain(clamped)
        case .mid:
            eqMid = clamped
            eq.bands[1].gain = Self.eqGain(clamped)
        case .low:
            eqLow = clamped
            eq.bands[0].gain = Self.eqGain(clamped)
        }
    }

    /// −1 … 0 sweeps a low-pass down, 0 … +1 sweeps a high-pass up.
    func setFilter(_ value: Double) {
        let clamped = Self.clampUnit(value)
        filter = clamped
        let band = eq.bands[3]
        if abs(clamped) < 0.03 {
            band.bypass = true
            return
        }
        band.bypass = false
        if clamped < 0 {
            band.filterType = .resonantLowPass
            band.frequency = Self.lowPassFrequency(for: -clamped)
        } else {
            band.filterType = .resonantHighPass
            band.frequency = Self.highPassFrequency(for: clamped)
        }
    }

    func setVolume(_ value: Double) {
        volume = min(max(value, 0), 1)
        applyOutputGain()
    }

    func setCrossfadeGain(_ gain: Double) {
        crossfadeGain = gain
        applyOutputGain()
    }

    func toggleEcho() {
        echoOn.toggle()
        delay.wetDryMix = echoOn ? 35 : 0
    }

    func toggleReverb() {
        reverbOn.toggle()
        reverb.wetDryMix = reverbOn ? 28 : 0
    }

    /// Takes the record off the deck and puts every control back to its starting point.
    func eject() {
        cancelScratch()
        player.stop()
        isPlaying = false
        upNext = nil
        upNextProgress = 0
        fadeGain = 1
        file = nil
        scratchReader = nil
        track = nil
        loadState = .empty
        position = 0
        duration = 0
        peaks = []
        overview = []
        cuePoint = 0
        hotCues = Array(repeating: nil, count: Self.hotCueCount)
        activeLoopBeats = nil
        loop = nil
        level = 0
        tempoPercent = 0
        keyLock = true
        applyRate()
        setVolume(0.9)
        resetMixState()
    }

    func resetMixState() {
        EQBand.allCases.forEach { setEQ($0, value: 0) }
        setFilter(0)
        if echoOn { toggleEcho() }
        if reverbOn { toggleReverb() }
    }

    // MARK: Engine hooks

    /// Called ~30×/s by the mixer to publish the playhead and detect end of track.
    func tick() {
        let raw = meter.take()
        let target = isPlaying || isScratching ? Self.meterLevel(rms: raw) : 0
        // Fast attack, slow release — reads like a hardware meter.
        let next = target > level ? target : level * 0.86
        if abs(next - level) > 0.005 || (next == 0 && level != 0) { level = next < 0.01 ? 0 : next }
        guard isPlaying, let file else { return }
        let current = currentFrame()
        position = seconds(for: current)
        if loop == nil && current >= file.length {
            player.stop()
            isPlaying = false
            segmentStartFrame = file.length
            position = duration
        }
    }

    /// RMS → 0…1 over a 45 dB window.
    nonisolated static func meterLevel(rms: Float) -> Double {
        guard rms > 0 else { return 0 }
        let decibels = 20 * log10(Double(rms))
        return min(max((decibels + 45) / 45, 0), 1)
    }

    /// The engine stopped underneath us (route change, interruption).
    func handleEngineStopped() {
        cancelScratch()
        if isPlaying { pause() }
    }

    // MARK: Pure helpers (unit tested)

    nonisolated static func eqGain(_ value: Double) -> Float {
        value < 0 ? Float(value * 30) : Float(value * 6)
    }

    nonisolated static func lowPassFrequency(for amount: Double) -> Float {
        Float(20_000 * pow(200.0 / 20_000.0, min(max(amount, 0), 1)))
    }

    nonisolated static func highPassFrequency(for amount: Double) -> Float {
        Float(20 * pow(4_000.0 / 20.0, min(max(amount, 0), 1)))
    }

    nonisolated static func clampUnit(_ value: Double) -> Double {
        min(max(value, -1), 1)
    }

    // MARK: Private

    private func configureEffects() {
        let bands = eq.bands
        bands[0].filterType = .lowShelf
        bands[0].frequency = 120
        bands[1].filterType = .parametric
        bands[1].frequency = 1_000
        bands[1].bandwidth = 1.6
        bands[2].filterType = .highShelf
        bands[2].frequency = 8_000
        for band in bands.prefix(3) {
            band.gain = 0
            band.bypass = false
        }
        bands[3].filterType = .resonantLowPass
        bands[3].frequency = 20_000
        bands[3].bandwidth = 0.6
        bands[3].bypass = true

        delay.delayTime = 0.375
        delay.feedback = 45
        delay.lowPassCutoff = 6_000
        delay.wetDryMix = 0

        reverb.loadFactoryPreset(.largeHall)
        reverb.wetDryMix = 0
    }

    private func connectChain(format: AVAudioFormat) {
        engine.connect(player, to: timePitch, format: format)
        engine.connect(timePitch, to: eq, format: format)
        engine.connect(eq, to: delay, format: format)
        engine.connect(delay, to: reverb, format: format)
        engine.connect(reverb, to: channel, format: format)
        connectedFormat = format
    }

    private func schedule(from frame: AVAudioFramePosition) {
        guard let file else { return }
        let start = max(0, min(frame, file.length))
        segmentStartFrame = start
        let remaining = file.length - start
        guard remaining > 0 else { return }
        player.scheduleSegment(file, startingFrame: start, frameCount: AVAudioFrameCount(remaining), at: nil, completionHandler: nil)
    }

    private func currentFrame() -> AVAudioFramePosition {
        guard let file else { return 0 }
        guard isPlaying else { return segmentStartFrame }
        // If the engine has already stopped (route/config change) there is no render time;
        // fall back to the last ticked playhead rather than jumping to the segment start.
        guard let nodeTime = player.lastRenderTime, nodeTime.isSampleTimeValid,
              let playerTime = player.playerTime(forNodeTime: nodeTime)
        else { return min(frame(for: position), file.length) }
        let elapsed = max(0, playerTime.sampleTime)
        if let loop {
            return loop.start + elapsed % max(1, loop.length)
        }
        return min(segmentStartFrame + elapsed, file.length)
    }

    private func clearLoopState() {
        loop = nil
        activeLoopBeats = nil
    }

    private func applyRate() {
        let effective = max(0.25, rate)
        timePitch.rate = Float(effective)
        timePitch.pitch = keyLock ? 0 : Float(1200 * log2(effective))
        updateDelayTime()
    }

    private func updateDelayTime() {
        // Dotted-eighth echo, synced to the playing tempo.
        let bpm = effectiveBPM ?? 120
        delay.delayTime = min(max(0.75 * 60 / bpm, 0.05), 2)
    }

    private func applyOutputGain() {
        channel.outputVolume = Float(volume * crossfadeGain * fadeGain)
    }

    private var sampleRate: Double { file?.processingFormat.sampleRate ?? 48_000 }

    private func seconds(for frame: AVAudioFramePosition) -> TimeInterval {
        Double(frame) / sampleRate
    }

    private func frame(for time: TimeInterval) -> AVAudioFramePosition {
        guard let file else { return 0 }
        let value = AVAudioFramePosition((max(0, time) * sampleRate).rounded())
        return min(value, file.length)
    }

    private static func formatsMatch(_ lhs: AVAudioFormat, _ rhs: AVAudioFormat?) -> Bool {
        guard let rhs else { return false }
        return lhs.sampleRate == rhs.sampleRate
            && lhs.channelCount == rhs.channelCount
            && lhs.commonFormat == rhs.commonFormat
            && lhs.isInterleaved == rhs.isInterleaved
    }
}

/// Collects the loudest RMS seen by the audio tap between UI ticks. The tap runs on an
/// audio thread, so access is guarded by a lock (held for a few instructions only).
private final class LevelTap: @unchecked Sendable {
    private let lock = NSLock()
    private var peak: Float = 0

    func ingest(_ buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return }
        let frames = vDSP_Length(buffer.frameLength)
        var loudest: Float = 0
        for index in 0..<Int(buffer.format.channelCount) {
            var rms: Float = 0
            vDSP_rmsqv(channels[index], 1, &rms, frames)
            loudest = max(loudest, rms)
        }
        lock.lock()
        peak = max(peak, loudest)
        lock.unlock()
    }

    func take() -> Float {
        lock.lock()
        defer {
            peak = 0
            lock.unlock()
        }
        return peak
    }
}

/// Scratch grains waiting in the player. Completion handlers arrive on an audio thread.
private final class GrainCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var pending: Int { lock.withLock { count } }
    func increment() { lock.withLock { count += 1 } }
    func decrement() { lock.withLock { count = max(0, count - 1) } }
    func reset() { lock.withLock { count = 0 } }
}

/// An opened, measured audio file handed from a background task to the deck. The file is
/// only touched by one side at a time (opened in the background, then used on the main
/// actor), so passing it across is safe.
struct OpenedAudioFile: @unchecked Sendable {
    let file: AVAudioFile
    let length: AVAudioFramePosition
    let format: AVAudioFormat
}
