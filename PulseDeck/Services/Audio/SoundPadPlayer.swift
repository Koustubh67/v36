import AVFoundation

/// Polyphonic one-shot sound pads. A small pool of player nodes feeds a dedicated sub-mix
/// ("padBus") so the pads have their own volume. Every `PadSound` is synthesised once at
/// init into a ready-to-play buffer, so `trigger` does no audio work on the main thread.
@MainActor
final class SoundPadPlayer {
    private static let voiceCount = 8

    private let engine: AVAudioEngine
    private let padBus = AVAudioMixerNode()
    private var players: [AVAudioPlayerNode] = []
    private var buffers: [PadSound: AVAudioPCMBuffer] = [:]
    /// System uptime at which each voice's current sound ends (free once it has passed).
    private var busyUntil: [TimeInterval]
    private var nextVoice = 0

    /// Attaches and connects everything immediately — call before `engine.prepare()`.
    init(engine: AVAudioEngine, output: AVAudioMixerNode, format: AVAudioFormat) {
        self.engine = engine
        busyUntil = Array(repeating: 0, count: Self.voiceCount)

        engine.attach(padBus)
        engine.connect(padBus, to: output, fromBus: 0, toBus: output.nextAvailableInputBus, format: format)
        for _ in 0..<Self.voiceCount {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: padBus, fromBus: 0, toBus: padBus.nextAvailableInputBus, format: format)
            players.append(player)
        }
        padBus.outputVolume = 0.9

        for sound in PadSound.allCases {
            let samples = SoundSynth.render(sound, sampleRate: format.sampleRate)
            buffers[sound] = Self.makeBuffer(samples, gain: sound.padTrim, format: format)
        }
    }

    /// Pad sub-mix level, 0…1.
    var volume: Float {
        get { padBus.outputVolume }
        set { padBus.outputVolume = min(max(newValue, 0), 1) }
    }

    /// Plays `sound` immediately on a free voice (or the one that frees up soonest), so
    /// rapid taps layer instead of cutting each other off.
    func trigger(_ sound: PadSound) {
        guard engine.isRunning, let buffer = buffers[sound], !players.isEmpty else { return }
        let now = ProcessInfo.processInfo.systemUptime

        var voice = -1
        for offset in 0..<players.count {
            let candidate = (nextVoice + offset) % players.count
            if busyUntil[candidate] <= now {
                voice = candidate
                break
            }
        }
        if voice < 0 {
            voice = busyUntil.indices.min { busyUntil[$0] < busyUntil[$1] } ?? nextVoice
        }
        nextVoice = (voice + 1) % players.count

        let player = players[voice]
        player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        // Always (re)start: after the engine stops and restarts (a deck rewiring for a new
        // file format, a route change) a voice can still report `isPlaying` while silent.
        player.play()
        busyUntil[voice] = now + Double(buffer.frameLength) / buffer.format.sampleRate
    }

    /// Call whenever the engine stops so every voice starts clean on the next tap.
    func stopAll() {
        for player in players {
            player.stop()
        }
        for index in busyUntil.indices {
            busyUntil[index] = 0
        }
    }

    /// Copies a mono render into every channel of a buffer in the connection format.
    private static func makeBuffer(_ samples: [Float], gain: Float, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channels = buffer.floatChannelData else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        let channelCount = Int(format.channelCount)
        let frames = samples.count
        samples.withUnsafeBufferPointer { source in
            guard let input = source.baseAddress else { return }
            if format.isInterleaved {
                let output = channels[0]
                for frame in 0..<frames {
                    let value = input[frame] * gain
                    for channel in 0..<channelCount {
                        output[frame * channelCount + channel] = value
                    }
                }
            } else {
                for channel in 0..<channelCount {
                    let output = channels[channel]
                    for frame in 0..<frames {
                        output[frame] = input[frame] * gain
                    }
                }
            }
        }
        return buffer
    }
}

private extension PadSound {
    /// Loudness balance across pads (every render is peak-normalised, which makes long,
    /// dense sounds like the siren feel far louder than a snap). Measured short-term
    /// loudness, pulled down towards the pack average; quiet transients stay at full level.
    var padTrim: Float {
        switch self {
        case .tablaGe, .kick: 0.79
        case .ghungroo: 0.89
        case .airHorn, .laser: 0.72
        case .siren: 0.65
        case .riser: 0.98
        case .tablaNa, .tablaTin, .tablaDha, .dhol, .dholTilli, .chutki, .snare, .clap, .hihat: 1
        }
    }
}
