import AVFoundation

/// BPM-synced backing loops the DJ can layer over the decks. Every hit is a pre-rendered
/// `SoundSynth` voice, so the loops are 100 % synthesised and royalty-free.
enum PadLoop: String, CaseIterable, Identifiable, Sendable {
    case tablaTheka, dholBhangra, houseBeat, shakerGroove

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tablaTheka: "Tabla Theka"
        case .dholBhangra: "Bhangra Dhol"
        case .houseBeat: "House Beat"
        case .shakerGroove: "Shaker"
        }
    }

    var subtitle: String {
        switch self {
        case .tablaTheka: "Keherwa groove"
        case .dholBhangra: "Punjabi chaal"
        case .houseBeat: "Four on the floor"
        case .shakerGroove: "Light shaker layer"
        }
    }

    var symbol: String {
        switch self {
        case .tablaTheka: "hand.tap.fill"
        case .dholBhangra: "figure.dance"
        case .houseBeat: "hifispeaker.fill"
        case .shakerGroove: "waveform.path"
        }
    }

    /// Bit position in the render thread's enable mask.
    fileprivate var slot: Int {
        switch self {
        case .tablaTheka: 0
        case .dholBhangra: 1
        case .houseBeat: 2
        case .shakerGroove: 3
        }
    }
}

/// Plays any combination of `PadLoop`s locked to the master BPM on a 16th-note grid
/// (two-bar patterns). Replaces the old `BeatSynth`, with the same threading model: the
/// main thread writes plain scalars (flags, BPM) and the render thread reads them, so a
/// one-buffer delay is possible. The render block never allocates or locks.
final class LoopSequencer {
    let node: AVAudioSourceNode
    private let core: LoopCore

    /// Pre-renders every voice the loops need at `format.sampleRate`. Output is stereo.
    init(format: AVAudioFormat) {
        let core = LoopCore(sampleRate: format.sampleRate)
        self.core = core
        node = AVAudioSourceNode(format: format) { _, _, frameCount, bufferList in
            core.render(frameCount: Int(frameCount), into: bufferList)
            return noErr
        }
    }

    /// Master tempo, clamped to 60…200.
    var bpm: Double {
        get { core.bpm }
        set { core.bpm = newValue.isFinite ? min(max(newValue, 60), 200) : 120 }
    }

    func setEnabled(_ enabled: Bool, for loop: PadLoop) {
        core.enabled[loop.slot] = enabled
    }

    func isEnabled(_ loop: PadLoop) -> Bool {
        core.enabled[loop.slot]
    }

    var anyEnabled: Bool {
        PadLoop.allCases.contains { isEnabled($0) }
    }

    /// Restarts the pattern on the downbeat at the next render cycle.
    func restartPattern() {
        core.resetPending = true
    }
}

// MARK: - Instruments & patterns

/// Every voice the loops can trigger, with its mix placement.
private enum Instrument: Int, CaseIterable {
    case na, tin, ge, ka, dhol, tilli, kick, clap, openHat, shaker

    func render(sampleRate: Double) -> [Float] {
        switch self {
        case .na: SoundSynth.render(.tablaNa, sampleRate: sampleRate)
        case .tin: SoundSynth.render(.tablaTin, sampleRate: sampleRate)
        case .ge: SoundSynth.render(.tablaGe, sampleRate: sampleRate)
        case .ka: SoundSynth.render(aux: .tablaKa, sampleRate: sampleRate)
        case .dhol: SoundSynth.render(.dhol, sampleRate: sampleRate)
        case .tilli: SoundSynth.render(.dholTilli, sampleRate: sampleRate)
        case .kick: SoundSynth.render(.kick, sampleRate: sampleRate)
        case .clap: SoundSynth.render(.clap, sampleRate: sampleRate)
        case .openHat: SoundSynth.render(aux: .openHat, sampleRate: sampleRate)
        case .shaker: SoundSynth.render(aux: .shaker, sampleRate: sampleRate)
        }
    }

    /// Voices in the same group cut each other off (a hand damping the head, a closed hat
    /// choking an open one). 0 = never choked.
    var chokeGroup: Int {
        switch self {
        case .na, .tin: 1        // dayan
        case .ge, .ka: 2         // bayan — Ka is the closed stroke that kills Ge's ring
        case .dhol: 3
        case .kick: 4
        case .openHat: 5
        case .tilli, .clap, .shaker: 0
        }
    }

    /// −1 (left) … +1 (right).
    var pan: Float {
        switch self {
        case .na, .tin: 0.18
        case .ge, .ka: -0.18
        case .tilli: 0.22
        case .openHat: 0.3
        case .shaker: -0.25
        case .dhol, .kick, .clap: 0
        }
    }

    /// Level trim so the peak-normalised one-shots sit together in a mix.
    var trim: Float {
        switch self {
        case .na: 0.78
        case .tin: 0.74
        case .ge: 0.6
        case .ka: 0.95
        case .dhol: 0.85
        case .tilli: 0.9
        case .kick: 0.8
        case .clap: 0.85
        case .openHat: 0.4
        case .shaker: 0.95
        }
    }
}

private struct PatternHit {
    var instrument: Instrument
    var velocity: Float
}

private enum LoopPatterns {
    /// Two bars of 16th notes.
    static let steps = 32

    static func hits(for loop: PadLoop) -> [[PatternHit]] {
        var pattern = [[PatternHit]](repeating: [], count: steps)
        func add(_ step: Int, _ instrument: Instrument, _ velocity: Float) {
            pattern[step].append(PatternHit(instrument: instrument, velocity: velocity))
        }
        switch loop {
        case .tablaTheka:
            // Keherwa, one cycle per bar, one matra per 8th note:
            // Dha Ge Na Tin | Na Ka Dhi Na   (Dha = Na + Ge, Dhi = Tin + Ge).
            for bar in 0..<2 {
                let o = bar * 16
                add(o + 0, .na, bar == 0 ? 1.0 : 0.95); add(o + 0, .ge, bar == 0 ? 1.0 : 0.95)
                add(o + 2, .ge, 0.75)
                add(o + 4, .na, 0.82)
                add(o + 6, .tin, 0.75)
                add(o + 8, .na, 0.78)
                add(o + 10, .ka, 0.8)
                add(o + 12, .tin, 0.88); add(o + 12, .ge, 0.85)
                add(o + 14, .na, 0.78)
            }
            // Second-bar ornaments: a bayan bounce and a pickup into the sam.
            add(19, .ge, 0.38)
            add(27, .na, 0.4)
            add(31, .na, 0.5)
        case .dholBhangra:
            // Chaal: "DUG-ga DUG-ga" — dagga (bass) on every beat, tilli on the last 16th
            // of each beat (the bouncy dotted feel), ghost tilli in between.
            for beat in 0..<8 {
                let o = beat * 4
                let strong = beat % 2 == 0
                add(o, .dhol, strong ? 1.0 : 0.82)
                if strong { add(o, .tilli, 0.45) }
                add(o + 2, .tilli, 0.3)
                add(o + 3, .tilli, 0.92)
            }
            add(15, .dhol, 0.5)   // "ga-DUG" pickup into bar two
            add(30, .dhol, 0.62)  // turnaround
        case .houseBeat:
            for beat in 0..<8 {
                let o = beat * 4
                add(o, .kick, 1.0)
                add(o + 2, .openHat, beat % 2 == 0 ? 0.8 : 0.72)
                if beat % 2 == 1 { add(o, .clap, 0.9) }
            }
        case .shakerGroove:
            // Accent the off-beat 8th, lean on the downbeat, keep the e/a light.
            let accents: [Float] = [0.62, 0.3, 0.92, 0.38]
            for step in 0..<steps {
                add(step, .shaker, accents[step % 4])
            }
        }
        return pattern
    }
}

// MARK: - Render-thread engine

private struct InstrumentSlot {
    var offset: Int
    var length: Int
    var chokeGroup: Int
    var gainLeft: Float
    var gainRight: Float
}

private struct Voice {
    var active = false
    var instrument = 0
    var position = 0
    var length = 0
    var chokeGroup = 0
    var gainLeft: Float = 0
    var gainRight: Float = 0
    /// Samples left in a choke fade-out; 0 = not fading.
    var fadeRemaining = 0
}

/// All render-thread state. Every buffer is allocated once in `init` and freed in
/// `deinit`; `render` only reads/writes through raw pointers and scalars.
private final class LoopCore: @unchecked Sendable {
    var bpm: Double = 120
    var resetPending = true
    /// One flag per `PadLoop.slot`. Main thread writes, render thread reads.
    let enabled: UnsafeMutablePointer<Bool>

    /// Literal constants so the render thread never touches a lazily-initialised global.
    private static let voiceCount = 24
    private static let loopCount = 4

    private let sampleRate: Double
    private let samples: UnsafeMutablePointer<Float>
    private let sampleCount: Int
    private let instruments: UnsafeMutablePointer<InstrumentSlot>
    private let instrumentCount: Int
    /// CSR layout: hits for (loop, step) are `hits[hitStart[i] ..< hitStart[i + 1]]`,
    /// i = loop * steps + step.
    private let hitStart: UnsafeMutablePointer<Int>
    private let hitInstrument: UnsafeMutablePointer<Int>
    private let hitVelocity: UnsafeMutablePointer<Float>
    private let hitCount: Int
    private let voices: UnsafeMutablePointer<Voice>
    private let chokeFadeLength: Int
    private let gainSmoothing: Float

    private var stepCounter: Double = 0
    private var step = 0
    private var activeVoices = 0
    private var masterGain: Float = 1
    private var randomState: UInt32 = 0x9E37_79B9

    init(sampleRate: Double) {
        precondition(PadLoop.allCases.count == Self.loopCount, "LoopCore.loopCount must match PadLoop")
        let rate = sampleRate.isFinite && sampleRate > 0 ? sampleRate : 48_000
        self.sampleRate = rate
        chokeFadeLength = max(16, Int(rate * 0.004))
        gainSmoothing = Float(1 - exp(-1 / (0.05 * rate)))

        enabled = .allocate(capacity: Self.loopCount)
        enabled.initialize(repeating: false, count: Self.loopCount)

        // Pre-render every instrument into one contiguous buffer.
        let rendered = Instrument.allCases.map { $0.render(sampleRate: rate) }
        let totalSamples = max(1, rendered.reduce(0) { $0 + $1.count })
        let sampleBuffer = UnsafeMutablePointer<Float>.allocate(capacity: totalSamples)
        sampleBuffer.initialize(repeating: 0, count: totalSamples)
        let slots = UnsafeMutablePointer<InstrumentSlot>.allocate(capacity: Instrument.allCases.count)
        var offset = 0
        for (index, instrument) in Instrument.allCases.enumerated() {
            let voice = rendered[index]
            voice.withUnsafeBufferPointer { source in
                if let base = source.baseAddress {
                    (sampleBuffer + offset).update(from: base, count: source.count)
                }
            }
            let pan = instrument.pan
            (slots + index).initialize(to: InstrumentSlot(
                offset: offset,
                length: voice.count,
                chokeGroup: instrument.chokeGroup,
                gainLeft: instrument.trim * (pan > 0 ? 1 - pan : 1),
                gainRight: instrument.trim * (pan < 0 ? 1 + pan : 1)
            ))
            offset += voice.count
        }
        samples = sampleBuffer
        sampleCount = totalSamples
        instruments = slots
        instrumentCount = Instrument.allCases.count

        // Flatten the patterns.
        let steps = LoopPatterns.steps
        var starts: [Int] = []
        var flatInstruments: [Int] = []
        var flatVelocities: [Float] = []
        for loop in PadLoop.allCases.sorted(by: { $0.slot < $1.slot }) {
            for hits in LoopPatterns.hits(for: loop) {
                starts.append(flatInstruments.count)
                for hit in hits {
                    flatInstruments.append(hit.instrument.rawValue)
                    flatVelocities.append(hit.velocity)
                }
            }
        }
        starts.append(flatInstruments.count)
        precondition(starts.count == Self.loopCount * steps + 1)
        hitCount = flatInstruments.count
        hitStart = .allocate(capacity: starts.count)
        hitStart.initialize(from: starts, count: starts.count)
        hitInstrument = .allocate(capacity: max(1, hitCount))
        hitInstrument.initialize(from: flatInstruments, count: hitCount)
        hitVelocity = .allocate(capacity: max(1, hitCount))
        hitVelocity.initialize(from: flatVelocities, count: hitCount)

        voices = .allocate(capacity: Self.voiceCount)
        voices.initialize(repeating: Voice(), count: Self.voiceCount)
    }

    deinit {
        enabled.deallocate()
        samples.deallocate()
        instruments.deallocate()
        hitStart.deallocate()
        hitInstrument.deallocate()
        hitVelocity.deallocate()
        voices.deallocate()
    }

    // MARK: Render

    func render(frameCount: Int, into bufferList: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        guard buffers.count > 0, let left = buffers[0].mData?.assumingMemoryBound(to: Float.self) else { return }
        let right = buffers.count > 1 ? buffers[1].mData?.assumingMemoryBound(to: Float.self) : nil
        let capacity = Int(buffers[0].mDataByteSize) / MemoryLayout<Float>.size
        let frames = min(frameCount, capacity)
        guard frames > 0 else { return }

        left.update(repeating: 0, count: frames)
        right?.update(repeating: 0, count: frames)

        var mask = 0
        var active = 0
        var loop = 0
        while loop < Self.loopCount {
            if enabled[loop] {
                mask |= 1 << loop
                active += 1
            }
            loop += 1
        }

        if mask == 0 && activeVoices == 0 {
            resetPending = true
            masterGain = 1
            return
        }

        if resetPending {
            resetPending = false
            stepCounter = 0
            step = 0
            trigger(step: 0, mask: mask)
        }

        let samplesPerStep = sampleRate * 60 / min(max(bpm, 60), 200) / 4
        var frame = 0
        while frame < frames {
            if stepCounter >= samplesPerStep {
                stepCounter -= samplesPerStep
                // After a big tempo jump, land on the new grid instead of machine-gunning.
                if stepCounter >= samplesPerStep { stepCounter = 0 }
                step = (step + 1) % LoopPatterns.steps
                trigger(step: step, mask: mask)
            }
            let untilNextStep = Int((samplesPerStep - stepCounter).rounded(.up))
            let chunk = min(frames - frame, max(1, untilNextStep))
            mixVoices(left: left + frame, right: right != nil ? right! + frame : nil, count: chunk)
            stepCounter += Double(chunk)
            frame += chunk
        }

        // Headroom that eases in as more loops stack up, then a soft knee into tanh so
        // the sum can never clip harshly (output magnitude is always < 1).
        let targetGain: Float = active <= 1 ? 1 : (active == 2 ? 0.84 : (active == 3 ? 0.74 : 0.66))
        var gain = masterGain
        var index = 0
        while index < frames {
            gain += (targetGain - gain) * gainSmoothing
            left[index] = Self.softClip(left[index] * gain)
            if let right { right[index] = Self.softClip(right[index] * gain) }
            index += 1
        }
        masterGain = gain
    }

    @inline(__always)
    private static func softClip(_ x: Float) -> Float {
        let magnitude = abs(x)
        if magnitude <= 0.5 { return x }
        let shaped = 0.5 + 0.5 * tanh((magnitude - 0.5) * 2)
        return x < 0 ? -shaped : shaped
    }

    private func mixVoices(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>?, count: Int) {
        var index = 0
        while index < Self.voiceCount {
            let voice = voices + index
            index += 1
            guard voice.pointee.active else { continue }
            let slot = instruments[voice.pointee.instrument]
            let source = samples + slot.offset + voice.pointee.position
            var length = min(count, voice.pointee.length - voice.pointee.position)
            let gainLeft = voice.pointee.gainLeft
            let gainRight = voice.pointee.gainRight
            var fadeRemaining = voice.pointee.fadeRemaining
            if fadeRemaining > 0 {
                // Choked: linear fade over `chokeFadeLength`, then free the voice.
                length = min(length, fadeRemaining)
                let fadeStep = 1 / Float(chokeFadeLength)
                var k = 0
                while k < length {
                    let fade = Float(fadeRemaining) * fadeStep
                    let value = source[k] * fade
                    left[k] += value * gainLeft
                    right?[k] += value * gainRight
                    fadeRemaining -= 1
                    k += 1
                }
                voice.pointee.fadeRemaining = fadeRemaining
                voice.pointee.position += length
                if fadeRemaining == 0 || voice.pointee.position >= voice.pointee.length {
                    release(voice)
                }
                continue
            }
            var k = 0
            if let right {
                while k < length {
                    let value = source[k]
                    left[k] += value * gainLeft
                    right[k] += value * gainRight
                    k += 1
                }
            } else {
                while k < length {
                    left[k] += source[k] * gainLeft
                    k += 1
                }
            }
            voice.pointee.position += length
            if voice.pointee.position >= voice.pointee.length {
                release(voice)
            }
        }
    }

    private func release(_ voice: UnsafeMutablePointer<Voice>) {
        voice.pointee.active = false
        voice.pointee.fadeRemaining = 0
        activeVoices -= 1
    }

    private func trigger(step: Int, mask: Int) {
        guard mask != 0 else { return }
        var loop = 0
        while loop < Self.loopCount {
            if mask & (1 << loop) != 0 {
                let cell = loop * LoopPatterns.steps + step
                var hit = hitStart[cell]
                let end = hitStart[cell + 1]
                while hit < end {
                    start(instrument: hitInstrument[hit], velocity: hitVelocity[hit])
                    hit += 1
                }
            }
            loop += 1
        }
    }

    private func start(instrument: Int, velocity: Float) {
        let slot = instruments[instrument]

        // Choke earlier voices in the same group (short fade, no click).
        if slot.chokeGroup != 0 {
            var index = 0
            while index < Self.voiceCount {
                let voice = voices + index
                if voice.pointee.active && voice.pointee.chokeGroup == slot.chokeGroup && voice.pointee.fadeRemaining == 0 {
                    voice.pointee.fadeRemaining = chokeFadeLength
                }
                index += 1
            }
        }

        // Free slot, else steal the voice that has played longest (quietest tail).
        var target = -1
        var oldestPosition = -1
        var index = 0
        while index < Self.voiceCount {
            let voice = voices[index]
            if !voice.active {
                target = index
                break
            }
            if voice.position > oldestPosition {
                oldestPosition = voice.position
                target = index
            }
            index += 1
        }
        guard target >= 0 else { return }
        if !voices[target].active { activeVoices += 1 }

        // ±5 % velocity humanisation so repeated hits don't sound machine-stamped.
        let human = 1 + 0.05 * nextRandom()
        let level = velocity * human
        voices[target] = Voice(
            active: true,
            instrument: instrument,
            position: 0,
            length: slot.length,
            chokeGroup: slot.chokeGroup,
            gainLeft: slot.gainLeft * level,
            gainRight: slot.gainRight * level,
            fadeRemaining: 0
        )
    }

    /// xorshift32 in −1…1.
    private func nextRandom() -> Float {
        randomState ^= randomState << 13
        randomState ^= randomState >> 17
        randomState ^= randomState << 5
        return Float(Int32(bitPattern: randomState)) * (1.0 / 2_147_483_648.0)
    }
}
