import Foundation

// MARK: - Catalogue

/// Pad banks shown as tabs above the sound-pad grid.
enum PadGroup: String, CaseIterable, Identifiable, Sendable {
    case tabla, desi, drums, fx

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tabla: "TABLA"
        case .desi: "DESI"
        case .drums: "DRUMS"
        case .fx: "FX"
        }
    }

    /// The four pads in this bank, in display order.
    var sounds: [PadSound] { PadSound.allCases.filter { $0.group == self } }
}

/// One-shot pad sounds. Every one is synthesised in code by `SoundSynth` — there are no
/// samples, recordings or downloaded files, so nothing here can carry a copyright claim.
enum PadSound: String, CaseIterable, Identifiable, Sendable {
    // tabla
    case tablaNa, tablaTin, tablaGe, tablaDha
    // desi
    case dhol, dholTilli, ghungroo, chutki
    // drums
    case kick, snare, clap, hihat
    // fx
    case airHorn, siren, laser, riser

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tablaNa: "Na"
        case .tablaTin: "Tin"
        case .tablaGe: "Ge"
        case .tablaDha: "Dha"
        case .dhol: "Dhol"
        case .dholTilli: "Tilli"
        case .ghungroo: "Ghungroo"
        case .chutki: "Snap"
        case .kick: "Kick"
        case .snare: "Snare"
        case .clap: "Clap"
        case .hihat: "Hi-Hat"
        case .airHorn: "Air Horn"
        case .siren: "Siren"
        case .laser: "Laser"
        case .riser: "Riser"
        }
    }

    var group: PadGroup {
        switch self {
        case .tablaNa, .tablaTin, .tablaGe, .tablaDha: .tabla
        case .dhol, .dholTilli, .ghungroo, .chutki: .desi
        case .kick, .snare, .clap, .hihat: .drums
        case .airHorn, .siren, .laser, .riser: .fx
        }
    }

    /// SF Symbol name (all available on iOS 16 or earlier).
    var symbol: String {
        switch self {
        case .tablaNa: "hand.point.up.fill"
        case .tablaTin: "circle.circle.fill"
        case .tablaGe: "water.waves"
        case .tablaDha: "circle.hexagongrid.fill"
        case .dhol: "circle.inset.filled"
        case .dholTilli: "bolt.fill"
        case .ghungroo: "bell.and.waves.left.and.right.fill"
        case .chutki: "hand.raised.fingers.spread.fill"
        case .kick: "smallcircle.filled.circle.fill"
        case .snare: "record.circle.fill"
        case .clap: "hands.clap.fill"
        case .hihat: "sparkle"
        case .airHorn: "megaphone.fill"
        case .siren: "light.beacon.max.fill"
        case .laser: "wand.and.rays"
        case .riser: "arrow.up.right"
        }
    }
}

// MARK: - Synthesis

/// Renders every pad sound from first principles (modal synthesis, filtered noise,
/// band-limited oscillators). Output is mono, peak-normalised to about −1 dBFS, starts and
/// ends at exactly zero, and is fully deterministic (all noise comes from fixed seeds).
enum SoundSynth {
    /// Peak level of every rendered sound (≈ −1 dBFS).
    static let peakLevel: Float = 0.89

    /// Extra voices used only by the loop sequencer (never shown as pads).
    enum Aux: CaseIterable, Sendable {
        /// Tabla "Ka": a closed, non-ringing slap on the bass drum.
        case tablaKa
        /// Open-ish hi-hat for house off-beats.
        case openHat
        /// One shaker grain.
        case shaker
    }

    /// Mono samples at `sampleRate`, peak-normalised to about −1 dBFS (0.89), with a short
    /// fade-out so there are no clicks. Deterministic (seeded noise) so tests are stable.
    static func render(_ sound: PadSound, sampleRate: Double) -> [Float] {
        let rate = sanitized(sampleRate)
        switch sound {
        case .tablaNa: return finish(tablaNa(rate), fadeOut: 0.03)
        case .tablaTin: return finish(tablaTin(rate), fadeOut: 0.03)
        case .tablaGe: return finish(tablaGe(rate), fadeOut: 0.04)
        case .tablaDha: return finish(tablaDha(rate), fadeOut: 0.04)
        case .dhol: return finish(dhol(rate), fadeOut: 0.04)
        case .dholTilli: return finish(tilli(rate), fadeOut: 0.02)
        case .ghungroo: return finish(ghungroo(rate), fadeOut: 0.05)
        case .chutki: return finish(chutki(rate), fadeOut: 0.015)
        case .kick: return finish(kick(rate), fadeOut: 0.03)
        case .snare: return finish(snare(rate), fadeOut: 0.03)
        case .clap: return finish(clap(rate), fadeOut: 0.03)
        case .hihat: return finish(hiHat(rate, open: false), fadeOut: 0.015)
        case .airHorn: return finish(airHorn(rate), fadeOut: 0.02)
        case .siren: return finish(siren(rate), fadeOut: 0.02)
        case .laser: return finish(laser(rate), fadeOut: 0.02)
        case .riser: return finish(riser(rate), fadeOut: 0.006)
        }
    }

    /// Same contract as `render(_:sampleRate:)`, for the loop-only voices.
    static func render(aux: Aux, sampleRate: Double) -> [Float] {
        let rate = sanitized(sampleRate)
        switch aux {
        case .tablaKa: return finish(tablaKa(rate), fadeOut: 0.02)
        case .openHat: return finish(hiHat(rate, open: true), fadeOut: 0.04)
        case .shaker: return finish(shaker(rate), fadeOut: 0.015)
        }
    }

    private static func sanitized(_ sampleRate: Double) -> Double {
        sampleRate.isFinite && sampleRate >= 8_000 && sampleRate <= 384_000 ? sampleRate : 48_000
    }

    /// Click-free edges (raised-cosine fades, so the first and last samples are exactly 0),
    /// then peak normalisation.
    private static func finish(_ signal: Signal, fadeIn: Double = 0.0004, fadeOut: Double) -> [Float] {
        let count = signal.count
        let samples = signal.samples
        let inLength = min(count, max(4, Int(fadeIn * signal.rate)))
        var index = 0
        while index < inLength {
            samples[index] *= 0.5 - 0.5 * cos(Double.pi * Double(index) / Double(inLength))
            index += 1
        }
        let outLength = min(count, max(8, Int(fadeOut * signal.rate)))
        index = 0
        while index < outLength {
            samples[count - 1 - index] *= 0.5 - 0.5 * cos(Double.pi * Double(index) / Double(outLength))
            index += 1
        }
        let peak = signal.peak()
        let gain = peak > 1e-12 ? Double(peakLevel) / peak : 0
        return [Float](unsafeUninitializedCapacity: count) { buffer, initialized in
            guard let output = buffer.baseAddress else { return }
            var position = 0
            while position < count {
                output[position] = Float(samples[position] * gain)
                position += 1
            }
            initialized = count
        }
    }

    // MARK: Tabla

    /// The whole kit is tuned to A so layered loops share harmonics instead of beating
    /// against each other: dayan A4, bayan glides up to A2, dhol and kick settle on A1.
    /// (The syahi — the dayan's black loaded patch — makes its modes near-harmonic, which is
    /// what gives tabla its sung, pitched ring.)
    static let dayanPitch = 440.0

    /// Na: rim stroke — bright and ringing; harmonics 1–6 with the higher ones dying faster.
    private static func tablaNa(_ rate: Double, seconds: Double = 0.62) -> Signal {
        let signal = Signal(seconds: seconds, rate: rate)
        var noise = Noise(seed: 0xA11C_E001)
        let f0 = dayanPitch
        // The strike briefly raises head tension: pitch starts ~1.6 % sharp and settles.
        let bend = signal.curve { t in f0 * (1 + 0.016 * exp(-t / 0.022)) }
        // (ratio, amplitude, decay τ in seconds)
        let partials: [(Double, Double, Double)] = [
            (1.0, 0.85, 0.20), (2.0, 1.0, 0.15), (2.99, 0.7, 0.105),
            (4.02, 0.42, 0.075), (5.03, 0.28, 0.05), (6.05, 0.12, 0.032),
        ]
        for (ratio, amplitude, decay) in partials {
            signal.sweep(bend, ratio: ratio, amplitude: amplitude, decay: decay, attack: 0.0006)
        }
        // Split (degenerate) modes beat slowly against the main ones — keeps the ring alive.
        signal.mode(frequency: f0 * 1.0035, amplitude: 0.22, decay: 0.19)
        signal.mode(frequency: f0 * 2.006, amplitude: 0.18, decay: 0.13)
        // Short inharmonic membrane modes from the maidan (bare skin) outside the syahi.
        signal.mode(frequency: f0 * 1.53, amplitude: 0.16, decay: 0.016)
        signal.mode(frequency: f0 * 2.44, amplitude: 0.14, decay: 0.012)
        signal.mode(frequency: f0 * 3.61, amplitude: 0.1, decay: 0.009)
        // Finger on the kinar (rim): a very short bright click.
        signal.noise(&noise, amplitude: 0.55, attack: 0.0002, decay: 0.0012,
                     filters: [Biquad(.bandpass, frequency: 3_800, q: 0.8, rate: rate)])
        signal.noise(&noise, amplitude: 0.2, attack: 0.0001, decay: 0.0006,
                     filters: [Biquad(.highpass, frequency: 6_000, q: 0.7, rate: rate)])
        signal.room(amount: 0.12)
        return signal
    }

    /// Tin: struck on the maidan with the fundamental damped — 2nd/3rd partials, shorter.
    private static func tablaTin(_ rate: Double) -> Signal {
        let signal = Signal(seconds: 0.36, rate: rate)
        var noise = Noise(seed: 0xA11C_E002)
        let f0 = dayanPitch
        let bend = signal.curve { t in f0 * (1 + 0.008 * exp(-t / 0.018)) }
        let partials: [(Double, Double, Double)] = [
            (1.0, 0.3, 0.04), (2.0, 0.95, 0.095), (3.0, 1.0, 0.08),
            (4.02, 0.32, 0.05), (5.03, 0.14, 0.03),
        ]
        for (ratio, amplitude, decay) in partials {
            signal.sweep(bend, ratio: ratio, amplitude: amplitude, decay: decay, attack: 0.0009)
        }
        signal.mode(frequency: f0 * 3.012, amplitude: 0.2, decay: 0.07)
        signal.mode(frequency: f0 * 2.44, amplitude: 0.12, decay: 0.01)
        signal.noise(&noise, amplitude: 0.3, attack: 0.0003, decay: 0.002,
                     filters: [Biquad(.lowpass, frequency: 2_800, q: 0.7, rate: rate)])
        signal.room(amount: 0.1)
        return signal
    }

    /// Ge: open bayan (bass drum) stroke with the wrist-pressure pitch glide upward.
    private static func tablaGe(_ rate: Double) -> Signal {
        let signal = Signal(seconds: 0.9, rate: rate)
        var noise = Noise(seed: 0xA11C_E003)
        // ~72 Hz → ~110 Hz (A2) over the first ~150 ms as the heel of the palm presses in.
        let glide = signal.curve { t in 72 + 38 * (1 - exp(-t / 0.06)) }
        signal.sweep(glide, ratio: 1, amplitude: 1.0, decay: 0.22, attack: 0.004)
        signal.sweep(glide, ratio: 2, amplitude: 0.26, decay: 0.14, attack: 0.003)
        signal.sweep(glide, ratio: 3, amplitude: 0.1, decay: 0.07, attack: 0.002)
        signal.sweep(glide, ratio: 2.62, amplitude: 0.07, decay: 0.045, attack: 0.002)
        // Soft palm thud.
        signal.noise(&noise, amplitude: 0.45, attack: 0.001, decay: 0.012,
                     filters: [Biquad(.lowpass, frequency: 380, q: 0.7, rate: rate)])
        signal.saturate(drive: 1.4)
        return signal
    }

    /// Ka: closed bayan slap — no ring, just a dead thud and skin.
    private static func tablaKa(_ rate: Double) -> Signal {
        let signal = Signal(seconds: 0.14, rate: rate)
        var noise = Noise(seed: 0xA11C_E004)
        signal.noise(&noise, amplitude: 0.9, attack: 0.0003, decay: 0.011,
                     filters: [Biquad(.bandpass, frequency: 650, q: 1.0, rate: rate)])
        signal.mode(frequency: 148, amplitude: 0.6, decay: 0.02, attack: 0.001)
        signal.mode(frequency: 305, amplitude: 0.3, decay: 0.012)
        signal.noise(&noise, amplitude: 0.22, attack: 0.0001, decay: 0.0015,
                     filters: [Biquad(.highpass, frequency: 3_000, q: 0.7, rate: rate)])
        return signal
    }

    /// Dha: Na and Ge struck together.
    private static func tablaDha(_ rate: Double) -> Signal {
        let signal = tablaGe(rate)
        signal.normalize(to: 1.0)
        let na = tablaNa(rate, seconds: signal.duration)
        na.normalize(to: 0.82)
        signal.add(na)
        return signal
    }

    // MARK: Desi

    /// Dhol bass head (dagga side): boomy thump with a pitch drop and some skin slap.
    private static func dhol(_ rate: Double) -> Signal {
        let signal = Signal(seconds: 0.75, rate: rate)
        var noise = Noise(seed: 0xD401_0001)
        let drop = signal.curve { t in 55 + 55 * exp(-t / 0.04) }
        // The paste on the inside of the bass head pulls its overtones towards a fifth and an
        // octave (a bare membrane would sit at 1.59× / 2.14×), plus a short inharmonic one.
        signal.sweep(drop, ratio: 1, amplitude: 1.0, decay: 0.2, attack: 0.0015)
        signal.sweep(drop, ratio: 1.5, amplitude: 0.3, decay: 0.08, attack: 0.001)
        signal.sweep(drop, ratio: 2, amplitude: 0.17, decay: 0.05, attack: 0.001)
        signal.sweep(drop, ratio: 2.65, amplitude: 0.09, decay: 0.03, attack: 0.001)
        signal.noise(&noise, amplitude: 0.5, attack: 0.0005, decay: 0.02,
                     filters: [Biquad(.lowpass, frequency: 200, q: 0.8, rate: rate)])
        signal.noise(&noise, amplitude: 0.42, attack: 0.0003, decay: 0.011,
                     filters: [Biquad(.bandpass, frequency: 950, q: 0.9, rate: rate)])
        signal.noise(&noise, amplitude: 0.16, attack: 0.0001, decay: 0.002,
                     filters: [Biquad(.highpass, frequency: 3_000, q: 0.7, rate: rate)])
        signal.saturate(drive: 1.8)
        return signal
    }

    /// Tilli: the thin cane on the treble head — a sharp, short crack with a small ring.
    private static func tilli(_ rate: Double) -> Signal {
        let signal = Signal(seconds: 0.22, rate: rate)
        var noise = Noise(seed: 0xD401_0002)
        signal.noise(&noise, amplitude: 1.0, attack: 0.0001, decay: 0.016,
                     filters: [Biquad(.bandpass, frequency: 2_400, q: 1.3, rate: rate)])
        signal.noise(&noise, amplitude: 0.4, attack: 0.0001, decay: 0.0015,
                     filters: [Biquad(.highpass, frequency: 6_500, q: 0.7, rate: rate)])
        signal.mode(frequency: 700, amplitude: 0.55, decay: 0.045)
        signal.mode(frequency: 1_128, amplitude: 0.28, decay: 0.03)
        signal.mode(frequency: 1_612, amplitude: 0.15, decay: 0.02)
        signal.room(amount: 0.12)
        return signal
    }

    /// Ghungroo: a cluster of tiny brass ankle bells shaken together.
    private static func ghungroo(_ rate: Double) -> Signal {
        let signal = Signal(seconds: 0.7, rate: rate)
        var random = Noise(seed: 0x6B0B_0001)
        let ratios: [Double] = [1.0, 1.42, 1.87, 2.13]
        let partialLevels: [Double] = [1.0, 0.62, 0.42, 0.25]
        // (time, level): the main shake, then a few bells still settling.
        var hits: [(Double, Double)] = [(0, 1.0)]
        for _ in 0..<10 {
            hits.append((0.12 * pow(random.unit(), 1.3), 0.55 + 0.45 * random.unit()))
        }
        for _ in 0..<6 {
            hits.append((0.15 + 0.27 * random.unit(), 0.2 + 0.25 * random.unit()))
        }
        for (time, level) in hits {
            let base = 3_000 + 1_400 * random.unit()
            let ring = 0.08 + 0.09 * random.unit()
            for index in ratios.indices {
                let detune = 1 + 0.01 * (random.unit() - 0.5)
                signal.mode(frequency: base * ratios[index] * detune,
                            amplitude: level * partialLevels[index] * 0.5,
                            decay: ring / (1 + 0.45 * Double(index)),
                            at: time,
                            phase: random.unit())
            }
            // The pellet inside rattling against the shell.
            signal.noise(&random, amplitude: level * 0.35, attack: 0.0001, decay: 0.002, at: time,
                         filters: [Biquad(.highpass, frequency: 5_000, q: 0.7, rate: rate)],
                         normalize: false)
        }
        // Airy shimmer under the tail.
        signal.noise(&random, amplitude: 0.07, attack: 0.01, decay: 0.16,
                     filters: [Biquad(.highpass, frequency: 7_000, q: 0.7, rate: rate)])
        return signal
    }

    /// Chutki: a finger snap — very short and bright with a touch of room.
    private static func chutki(_ rate: Double) -> Signal {
        let signal = Signal(seconds: 0.16, rate: rate)
        var noise = Noise(seed: 0xC4A7_0001)
        signal.noise(&noise, amplitude: 1.0, attack: 0.0002, decay: 0.0075,
                     filters: [Biquad(.bandpass, frequency: 2_700, q: 1.6, rate: rate)])
        signal.noise(&noise, amplitude: 0.35, attack: 0.0001, decay: 0.001,
                     filters: [Biquad(.highpass, frequency: 7_000, q: 0.7, rate: rate)])
        signal.mode(frequency: 1_850, amplitude: 0.35, decay: 0.006)
        signal.mode(frequency: 3_300, amplitude: 0.2, decay: 0.004)
        signal.mode(frequency: 420, amplitude: 0.07, decay: 0.01)
        signal.room(amount: 0.3)
        return signal
    }

    // MARK: Drums

    private static func kick(_ rate: Double) -> Signal {
        let signal = Signal(seconds: 0.5, rate: rate)
        var noise = Noise(seed: 0xD12A_0001)
        let drop = signal.curve { t in 55 + 95 * exp(-t / 0.032) }
        signal.sweep(drop, ratio: 1, amplitude: 1.0, decay: 0.13, attack: 0.0005)
        signal.noise(&noise, amplitude: 0.13, attack: 0.0001, decay: 0.0015,
                     filters: [Biquad(.highpass, frequency: 2_500, q: 0.7, rate: rate)])
        signal.saturate(drive: 1.6)
        return signal
    }

    private static func snare(_ rate: Double) -> Signal {
        let signal = Signal(seconds: 0.38, rate: rate)
        var noise = Noise(seed: 0xD12A_0002)
        let tension = signal.curve { t in 1 + 0.25 * exp(-t / 0.008) }
        signal.sweep(tension, ratio: 185, amplitude: 0.9, decay: 0.075, attack: 0.0005)
        signal.sweep(tension, ratio: 330, amplitude: 0.45, decay: 0.045, attack: 0.0005)
        signal.mode(frequency: 472, amplitude: 0.2, decay: 0.03)
        // Snare wires: a longer rattle plus a crisp burst.
        signal.noise(&noise, amplitude: 0.85, attack: 0.0003, decay: 0.11,
                     filters: [Biquad(.highpass, frequency: 1_200, q: 0.7, rate: rate),
                               Biquad(.lowpass, frequency: 9_000, q: 0.7, rate: rate)])
        signal.noise(&noise, amplitude: 0.5, attack: 0.0002, decay: 0.01,
                     filters: [Biquad(.bandpass, frequency: 3_500, q: 0.8, rate: rate)])
        signal.saturate(drive: 1.2)
        return signal
    }

    /// Classic hand clap: four quick slaps ~10 ms apart, then a short diffuse tail.
    private static func clap(_ rate: Double) -> Signal {
        let signal = Signal(seconds: 0.5, rate: rate)
        var noise = Noise(seed: 0xD12A_0003)
        var band = Biquad(.bandpass, frequency: 1_250, q: 1.2, rate: rate)
        var bright = Biquad(.highpass, frequency: 2_800, q: 0.7, rate: rate)
        let slapStarts = [0, 0.0105, 0.0205, 0.0315].map { signal.index($0) }
        let slapLevels = [0.8, 0.9, 0.85, 1.0]
        let slapDamping = exp(-1 / (0.0038 * rate))
        let tailDamping = exp(-1 / (0.085 * rate))
        let output = signal.samples
        var slap = 0.0, tail = 0.0, nextSlap = 0, index = 0
        while index < signal.count {
            while nextSlap < slapStarts.count && index == slapStarts[nextSlap] {
                slap += slapLevels[nextSlap]
                if nextSlap == slapStarts.count - 1 { tail = 0.55 }
                nextSlap += 1
            }
            let white = Double(noise.bipolar())
            output[index] = (band.process(white) + 0.25 * bright.process(white)) * (slap + tail)
            slap *= slapDamping
            tail *= tailDamping
            index += 1
        }
        signal.room(amount: 0.25)
        return signal
    }

    /// 808-style metallic hat: six inharmonic square waves plus noise, band-limited high.
    private static func hiHat(_ rate: Double, open: Bool) -> Signal {
        let signal = Signal(seconds: open ? 0.45 : 0.13, rate: rate)
        var noise = Noise(seed: open ? 0xD12A_0005 : 0xD12A_0004)
        let increments = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0].map { $0 * 1.3 / rate }
        var phases = increments.map { _ in noise.unit() }
        var band = Biquad(.bandpass, frequency: open ? 9_000 : 10_000, q: 0.8, rate: rate)
        var high = Biquad(.highpass, frequency: 6_500, q: 0.7, rate: rate)
        let decay = open ? 0.12 : 0.022
        let fast = exp(-1 / (decay * rate)), slow = exp(-1 / (decay * 2.5 * rate))
        var envelopeFast = 1.0, envelopeSlow = 0.15
        let output = signal.samples
        var index = 0
        while index < signal.count {
            var metal = 0.0
            for oscillator in 0..<6 {
                var phase = phases[oscillator] + increments[oscillator]
                if phase >= 1 { phase -= 1 }
                phases[oscillator] = phase
                metal += phase < 0.5 ? 1 : -1
            }
            let raw = metal / 6 * 0.7 + Double(noise.bipolar()) * 0.5
            output[index] = high.process(band.process(raw)) * (envelopeFast + envelopeSlow)
            envelopeFast *= fast
            envelopeSlow *= slow
            index += 1
        }
        return signal
    }

    /// Shaker grain: a high band of noise with a soft swell, then a little bead settle.
    private static func shaker(_ rate: Double) -> Signal {
        let signal = Signal(seconds: 0.11, rate: rate)
        var noise = Noise(seed: 0x5A4E_0001)
        var band = Biquad(.bandpass, frequency: 7_200, q: 1.1, rate: rate)
        var high = Biquad(.highpass, frequency: 4_000, q: 0.7, rate: rate)
        let output = signal.samples
        let swellEnd = 0.003, settle = 0.014
        var index = 0
        while index < signal.count {
            let t = Double(index) / rate
            let swell = t < swellEnd ? (t / swellEnd) * (t / swellEnd) : 1
            var envelope = swell * exp(-max(0, t - swellEnd) / 0.026)
            if t > settle { envelope += 0.35 * exp(-(t - settle) / 0.012) }
            output[index] = high.process(band.process(Double(noise.bipolar()))) * envelope
            index += 1
        }
        return signal
    }

    // MARK: FX

    /// Reggae / sound-system air horn: stacked detuned saws, "baa-baa-baaaaa".
    private static func airHorn(_ rate: Double) -> Signal {
        let signal = Signal(seconds: 1.62, rate: rate)
        var random = Noise(seed: 0xF0F0_0001)
        let root = 440.0
        // (ratio, detune in cents, level): a fat root, a fifth, an octave and a sub.
        let voices: [(Double, Double, Double)] = [
            (1, -8, 0.5), (1, 0, 0.6), (1, 7, 0.5),
            (1.4983, -5, 0.34), (1.4983, 6, 0.3), (2, 3, 0.2), (0.5, 0, 0.18),
        ]
        let voiceCount = voices.count
        let ratios = UnsafeMutablePointer<Double>.allocate(capacity: voiceCount)
        let levels = UnsafeMutablePointer<Double>.allocate(capacity: voiceCount)
        let phases = UnsafeMutablePointer<Double>.allocate(capacity: voiceCount)
        defer {
            ratios.deallocate()
            levels.deallocate()
            phases.deallocate()
        }
        for (index, voice) in voices.enumerated() {
            ratios[index] = voice.0 * pow(2, voice.1 / 1_200) * root / rate
            levels[index] = voice.2
            phases[index] = random.unit()
        }
        var lowpass = Biquad(.lowpass, frequency: 3_000, q: 0.8, rate: rate)
        var body = Biquad(.peak(5), frequency: 1_400, q: 1.2, rate: rate)
        var smooth = Biquad(.lowpass, frequency: 6_000, q: 0.7, rate: rate)
        let output = signal.samples
        let vibratoStep = 2 * Double.pi * 5.8 / rate
        var index = 0
        while index < signal.count {
            let blast = Self.hornBlast(at: Double(index) / rate)
            var sample = 0.0
            if blast.level > 0 {
                // Scoop up into pitch, then a gentle vibrato that fades in.
                let scoop = 1 - 0.035 * exp(-blast.noteTime / 0.03)
                let vibrato = 1 + 0.004 * min(1, blast.noteTime / 0.25) * sin(vibratoStep * Double(index))
                let pitch = scoop * vibrato * blast.bend
                var sum = 0.0
                var voice = 0
                while voice < voiceCount {
                    let increment = ratios[voice] * pitch
                    var phase = phases[voice] + increment
                    if phase >= 1 { phase -= 1 }
                    phases[voice] = phase
                    sum += levels[voice] * Osc.saw(phase, increment)
                    voice += 1
                }
                sample = sum * 0.45 * blast.level
            }
            let shaped = body.process(lowpass.process(sample))
            output[index] = smooth.process(tanh(2.2 * shaped))
            index += 1
        }
        return signal
    }

    /// The "baa – baa – baaaaa" rhythm: level, time since the current blast began, and the
    /// slight pitch sag as the air runs out on release.
    private static func hornBlast(at t: Double) -> (level: Double, noteTime: Double, bend: Double) {
        let start: Double, end: Double, release: Double, sustain: Double
        if t < 0.19 {
            (start, end, release, sustain) = (0, 0.12, 0.025, 1)
        } else if t < 0.38 {
            (start, end, release, sustain) = (0.19, 0.31, 0.025, 1)
        } else {
            (start, end, release, sustain) = (0.38, 1.5, 0.1, 0.88)
        }
        let noteTime = t - start
        if t < end {
            let attack = min(1, noteTime / 0.008)
            let level = sustain < 1 ? sustain + (1 - sustain) * exp(-noteTime / 0.3) : 1
            return (attack * level, noteTime, 1)
        }
        guard t < end + release else { return (0, noteTime, 1) }
        let progress = (t - end) / release
        return (sustain * (0.5 + 0.5 * cos(Double.pi * progress)), noteTime, 1 - 0.025 * progress)
    }

    /// Dub-style siren: a triangle-ish tone wobbling between ~600 and ~1300 Hz.
    private static func siren(_ rate: Double) -> Signal {
        let signal = Signal(seconds: 1.6, rate: rate)
        var phase = 0.25
        var lowpass = Biquad(.lowpass, frequency: 3_500, q: 0.7, rate: rate)
        let length = signal.duration
        let output = signal.samples
        var index = 0
        while index < signal.count {
            let t = Double(index) / rate
            let increment = (950 - 350 * cos(2 * Double.pi * 2.6 * t)) / rate
            phase += increment
            if phase >= 1 { phase -= 1 }
            let triangle = 4 * abs(phase - 0.5) - 1
            let square = Osc.square(phase, increment)
            let attack = min(1, t / 0.015)
            let release = min(1, max(0, (length - t) / 0.08))
            output[index] = lowpass.process(0.8 * triangle + 0.22 * square) * attack * release
            index += 1
        }
        return signal
    }

    /// Laser zap: fast exponential down-sweep (2.5 kHz → 120 Hz) through a resonant filter.
    private static func laser(_ rate: Double) -> Signal {
        let signal = Signal(seconds: 0.34, rate: rate)
        var phase = 0.0
        var filter = Biquad(.lowpass, frequency: 6_500, q: 6, rate: rate)
        let output = signal.samples
        let span = log(120.0 / 2_500)
        var index = 0
        while index < signal.count {
            let t = Double(index) / rate
            let frequency = 2_500 * exp(span * min(t / 0.3, 1))
            if index % 16 == 0 {
                filter.set(.lowpass, frequency: min(frequency * 2.6, rate * 0.42), q: 6, rate: rate)
            }
            let increment = frequency / rate
            phase += increment
            if phase >= 1 { phase -= 1 }
            let tone = 0.55 * Osc.square(phase, increment) + 0.6 * sin(2 * Double.pi * phase)
            output[index] = filter.process(tone) * exp(-t / 0.16)
            index += 1
        }
        return signal
    }

    /// Riser: noise through a climbing band-pass plus a rising tone, crescendo into the drop.
    private static func riser(_ rate: Double) -> Signal {
        let length = 2.5
        let whoosh = Signal(seconds: length, rate: rate)
        var noise = Noise(seed: 0xF0F0_0004)
        var band = Biquad(.bandpass, frequency: 220, q: 1.8, rate: rate)
        let bandSpan = log(9_000.0 / 220)
        var output = whoosh.samples
        var index = 0
        while index < whoosh.count {
            let t = Double(index) / rate
            let progress = t / length
            if index % 32 == 0 {
                band.set(.bandpass, frequency: 220 * exp(bandSpan * progress), q: 1.8, rate: rate)
            }
            let envelope = (0.05 + 0.95 * pow(progress, 2.4)) * min(1, t / 0.15)
            output[index] = band.process(Double(noise.bipolar())) * envelope
            index += 1
        }
        whoosh.normalize(to: 1.0)

        let tone = Signal(seconds: length, rate: rate)
        var phaseLow = 0.0, phaseHigh = 0.37
        let detuneLow = pow(2, -10.0 / 1_200), detuneHigh = pow(2, 10.0 / 1_200)
        var lowpass = Biquad(.lowpass, frequency: 440, q: 0.9, rate: rate)
        let toneSpan = log(8.0)
        output = tone.samples
        index = 0
        while index < tone.count {
            let progress = Double(index) / rate / length
            let frequency = 110 * exp(toneSpan * progress)
            if index % 32 == 0 {
                lowpass.set(.lowpass, frequency: min(frequency * 4, rate * 0.4), q: 0.9, rate: rate)
            }
            let incrementLow = frequency * detuneLow / rate
            let incrementHigh = frequency * detuneHigh / rate
            phaseLow += incrementLow
            if phaseLow >= 1 { phaseLow -= 1 }
            phaseHigh += incrementHigh
            if phaseHigh >= 1 { phaseHigh -= 1 }
            let sum = Osc.saw(phaseLow, incrementLow) + Osc.saw(phaseHigh, incrementHigh)
            output[index] = lowpass.process(sum * 0.5) * pow(progress, 1.8)
            index += 1
        }
        tone.normalize(to: 0.5)
        whoosh.add(tone)
        return whoosh
    }
}

// MARK: - DSP primitives (used at render time only, never on the audio thread)

/// xorshift32 — tiny, fast and deterministic.
private struct Noise {
    private var state: UInt32

    init(seed: UInt32) {
        state = seed == 0 ? 0x2545_F491 : seed
    }

    mutating func next() -> UInt32 {
        state ^= state << 13
        state ^= state >> 17
        state ^= state << 5
        return state
    }

    /// Uniform in −1..<1.
    mutating func bipolar() -> Float {
        Float(Int32(bitPattern: next())) * (1.0 / 2_147_483_648.0)
    }

    /// Uniform in 0..<1.
    mutating func unit() -> Double {
        Double(next() >> 8) * (1.0 / 16_777_216.0)
    }
}

/// RBJ-cookbook biquad, transposed direct form II, double precision.
private struct Biquad {
    enum Kind {
        case lowpass, highpass, bandpass
        /// Peaking EQ with the given gain in dB.
        case peak(Double)
    }

    private var b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
    private var z1 = 0.0, z2 = 0.0

    init(_ kind: Kind, frequency: Double, q: Double, rate: Double) {
        set(kind, frequency: frequency, q: q, rate: rate)
    }

    /// Updates the coefficients (filter state is kept, so it can sweep smoothly).
    mutating func set(_ kind: Kind, frequency: Double, q: Double, rate: Double) {
        let clamped = min(max(frequency, 10), rate * 0.45)
        let omega = 2 * Double.pi * clamped / rate
        let cosine = cos(omega)
        let alpha = sin(omega) / (2 * max(q, 0.05))
        var n0 = 0.0, n1 = 0.0, n2 = 0.0
        var d0 = 1 + alpha, d1 = -2 * cosine, d2 = 1 - alpha
        switch kind {
        case .lowpass:
            n0 = (1 - cosine) / 2; n1 = 1 - cosine; n2 = n0
        case .highpass:
            n0 = (1 + cosine) / 2; n1 = -(1 + cosine); n2 = n0
        case .bandpass:
            n0 = alpha; n1 = 0; n2 = -alpha
        case .peak(let gainDB):
            let gain = pow(10, gainDB / 40)
            n0 = 1 + alpha * gain; n1 = -2 * cosine; n2 = 1 - alpha * gain
            d0 = 1 + alpha / gain; d1 = -2 * cosine; d2 = 1 - alpha / gain
        }
        b0 = n0 / d0; b1 = n1 / d0; b2 = n2 / d0
        a1 = d1 / d0; a2 = d2 / d0
    }

    mutating func process(_ input: Double) -> Double {
        let output = b0 * input + z1
        z1 = b1 * input - a1 * output + z2
        z2 = b2 * input - a2 * output
        return output
    }
}

/// Band-limited (polyBLEP) oscillator shapes. `phase` is 0..<1, `increment` = f / rate.
private enum Osc {
    static func blep(_ phase: Double, _ increment: Double) -> Double {
        if phase < increment {
            let x = phase / increment
            return x + x - x * x - 1
        } else if phase > 1 - increment {
            let x = (phase - 1) / increment
            return x * x + x + x + 1
        }
        return 0
    }

    static func saw(_ phase: Double, _ increment: Double) -> Double {
        2 * phase - 1 - blep(phase, increment)
    }

    static func square(_ phase: Double, _ increment: Double) -> Double {
        var shifted = phase + 0.5
        if shifted >= 1 { shifted -= 1 }
        return (phase < 0.5 ? 1 : -1) + blep(phase, increment) - blep(shifted, increment)
    }
}

/// A mono double-precision work buffer plus the building blocks every recipe uses.
/// Component `amplitude`s are (approximate) peak levels, so the recipes read like a mix
/// sheet. Backed by a raw pointer and `while` loops so it is quick even in Debug builds.
private final class Signal {
    /// Tails are cut once a component has decayed by 60 dB (6.9 time constants).
    private static let tailConstants = 6.9

    let rate: Double
    let count: Int
    let samples: UnsafeMutablePointer<Double>

    init(count: Int, rate: Double) {
        self.rate = rate
        self.count = max(1, count)
        samples = .allocate(capacity: self.count)
        samples.initialize(repeating: 0, count: self.count)
    }

    convenience init(seconds: Double, rate: Double) {
        self.init(count: Int(seconds * rate), rate: rate)
    }

    deinit {
        samples.deallocate()
    }

    var duration: Double { Double(count) / rate }

    func index(_ seconds: Double) -> Int { min(count, max(0, Int(seconds * rate))) }

    private func span(start: Int, attack: Int, decay: Double) -> Int {
        max(0, min(count - start, attack + Int(decay * rate * Self.tailConstants)))
    }

    /// A per-sample control curve (e.g. a pitch envelope in Hz), same length as this buffer.
    func curve(_ value: (Double) -> Double) -> Signal {
        let curve = Signal(count: count, rate: rate)
        let output = curve.samples
        var index = 0
        while index < curve.count {
            output[index] = value(Double(index) / rate)
            index += 1
        }
        return curve
    }

    func peak() -> Double {
        var peak = 0.0
        var index = 0
        while index < count {
            peak = max(peak, abs(samples[index]))
            index += 1
        }
        return peak
    }

    /// Exponentially decaying sinusoid at a fixed frequency (phasor recursion — no `sin`
    /// per sample).
    func mode(frequency: Double, amplitude: Double, decay: Double,
              at start: Double = 0, attack: Double = 0.0006, phase: Double = 0) {
        guard frequency > 0, frequency < rate * 0.48, decay > 0 else { return }
        let first = index(start)
        let attackLength = max(1, Int(attack * rate))
        let total = span(start: first, attack: attackLength, decay: decay)
        let omega = 2 * Double.pi * frequency / rate
        let stepCos = cos(omega), stepSin = sin(omega)
        let damping = exp(-1 / (decay * rate))
        let rampStep = 1 / Double(attackLength)
        var re = cos(2 * Double.pi * phase), im = sin(2 * Double.pi * phase)
        var level = amplitude
        let output = samples + first
        var offset = 0
        while offset < total {
            let ramp = offset < attackLength ? Double(offset) * rampStep : 1
            output[offset] += level * ramp * im
            let nextRe = re * stepCos - im * stepSin
            im = re * stepSin + im * stepCos
            re = nextRe
            level *= damping
            offset += 1
        }
    }

    /// Decaying sinusoid at `ratio ×` the frequency curve `pitch` (Hz per sample, starting
    /// at t = 0).
    func sweep(_ pitch: Signal, ratio: Double, amplitude: Double, decay: Double, attack: Double = 0.0008) {
        guard decay > 0 else { return }
        let attackLength = max(1, Int(attack * rate))
        let total = min(span(start: 0, attack: attackLength, decay: decay), pitch.count)
        let damping = exp(-1 / (decay * rate))
        let rampStep = 1 / Double(attackLength)
        let limit = rate * 0.48
        let radiansPerHz = 2 * Double.pi / rate
        let twoPi = 2 * Double.pi
        let frequencies = pitch.samples
        var phase = 0.0
        var level = amplitude
        var offset = 0
        while offset < total {
            let frequency = frequencies[offset] * ratio
            if frequency < limit {
                let ramp = offset < attackLength ? Double(offset) * rampStep : 1
                samples[offset] += level * ramp * sin(phase)
            }
            phase += frequency * radiansPerHz
            if phase > twoPi { phase -= twoPi }
            level *= damping
            offset += 1
        }
    }

    /// Filtered white-noise burst (up to two filters in series): linear attack, exponential
    /// decay. With `normalize` the filtered burst is scaled so its own peak is `amplitude`.
    func noise(_ generator: inout Noise, amplitude: Double, attack: Double, decay: Double,
               at start: Double = 0, filters: [Biquad] = [], normalize: Bool = true) {
        let first = index(start)
        let attackLength = max(1, Int(attack * rate))
        let total = span(start: first, attack: attackLength, decay: decay)
        guard total > 0 else { return }
        var filterA = filters.count > 0 ? filters[0] : nil
        var filterB = filters.count > 1 ? filters[1] : nil
        let burst = UnsafeMutablePointer<Double>.allocate(capacity: total)
        defer { burst.deallocate() }
        let damping = exp(-1 / (decay * rate))
        let rampStep = 1 / Double(attackLength)
        var level = 1.0
        var peak = 0.0
        var offset = 0
        while offset < total {
            var value = Double(generator.bipolar())
            if filterA != nil { value = filterA!.process(value) }
            if filterB != nil { value = filterB!.process(value) }
            if offset < attackLength {
                value *= Double(offset) * rampStep
            } else {
                level *= damping
                value *= level
            }
            burst[offset] = value
            peak = max(peak, abs(value))
            offset += 1
        }
        let gain = normalize ? (peak > 1e-12 ? amplitude / peak : 0) : amplitude
        let output = samples + first
        offset = 0
        while offset < total {
            output[offset] += burst[offset] * gain
            offset += 1
        }
    }

    /// Normalises to peak 1, then soft-saturates with `tanh(drive·x)` (peak stays 1).
    func saturate(drive: Double) {
        normalize(to: 1)
        let scale = 1 / tanh(drive)
        var index = 0
        while index < count {
            samples[index] = tanh(drive * samples[index]) * scale
            index += 1
        }
    }

    /// A handful of darkened early reflections — puts a dry hit in a small room.
    func room(amount: Double) {
        let dry = UnsafeMutablePointer<Double>.allocate(capacity: count)
        defer { dry.deallocate() }
        dry.initialize(from: samples, count: count)
        let taps: [(Double, Double)] = [(0.0061, 0.55), (0.0113, 0.42), (0.0179, 0.32), (0.0262, 0.22), (0.0347, 0.14)]
        for (delay, gain) in taps {
            let offset = Int(delay * rate)
            guard offset < count else { continue }
            var darken = Biquad(.lowpass, frequency: 4_500, q: 0.6, rate: rate)
            let level = gain * amount
            var index = offset
            while index < count {
                samples[index] += darken.process(dry[index - offset]) * level
                index += 1
            }
        }
    }

    func normalize(to level: Double) {
        let peak = peak()
        guard peak > 1e-12 else { return }
        let gain = level / peak
        var index = 0
        while index < count {
            samples[index] *= gain
            index += 1
        }
    }

    /// Mixes `other` in (truncated to this buffer's length).
    func add(_ other: Signal) {
        let shared = min(count, other.count)
        var index = 0
        while index < shared {
            samples[index] += other.samples[index]
            index += 1
        }
    }
}
