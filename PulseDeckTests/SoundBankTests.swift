import AVFoundation
import XCTest
@testable import PulseDeck

final class SoundBankTests: XCTestCase {
    private let rates: [Double] = [48_000, 44_100]

    func testEverySoundRendersFiniteNormalisedAndClickFree() {
        for rate in rates {
            for sound in PadSound.allCases {
                let samples = SoundSynth.render(sound, sampleRate: rate)
                assertWellFormed(samples, rate: rate, name: "\(sound.rawValue) @ \(Int(rate))")
            }
        }
    }

    func testLoopOnlyVoicesRenderFiniteNormalisedAndClickFree() {
        for aux in SoundSynth.Aux.allCases {
            let samples = SoundSynth.render(aux: aux, sampleRate: 48_000)
            assertWellFormed(samples, rate: 48_000, name: "aux \(aux)")
        }
    }

    func testRenderingIsDeterministic() {
        for sound in PadSound.allCases {
            XCTAssertEqual(SoundSynth.render(sound, sampleRate: 48_000),
                           SoundSynth.render(sound, sampleRate: 48_000),
                           "\(sound.rawValue) must render identically every time")
        }
        for aux in SoundSynth.Aux.allCases {
            XCTAssertEqual(SoundSynth.render(aux: aux, sampleRate: 44_100),
                           SoundSynth.render(aux: aux, sampleRate: 44_100))
        }
    }

    func testDurationTracksSampleRate() {
        for sound in PadSound.allCases {
            let at48 = Double(SoundSynth.render(sound, sampleRate: 48_000).count) / 48_000
            let at44 = Double(SoundSynth.render(sound, sampleRate: 44_100).count) / 44_100
            XCTAssertEqual(at48, at44, accuracy: 0.001, "\(sound.rawValue) should last the same time at any rate")
        }
    }

    func testInvalidSampleRateFallsBackInsteadOfFailing() {
        for rate in [0, -1, .nan, .infinity] as [Double] {
            let samples = SoundSynth.render(.kick, sampleRate: rate)
            XCTAssertFalse(samples.isEmpty)
            XCTAssertTrue(samples.allSatisfy(\.isFinite))
        }
    }

    func testSpectralCharacterIsPlausible() {
        // Zero-crossing rate is a cheap pitch / brightness proxy.
        func crossingsPerSecond(_ sound: PadSound) -> Double {
            let samples = SoundSynth.render(sound, sampleRate: 48_000)
            var crossings = 0
            for index in 1..<samples.count where (samples[index - 1] < 0) != (samples[index] < 0) {
                crossings += 1
            }
            return Double(crossings) / (Double(samples.count) / 48_000)
        }
        XCTAssertLessThan(crossingsPerSecond(.kick), 300, "Kick should be sub-bass")
        XCTAssertLessThan(crossingsPerSecond(.dhol), 400, "Dhol bass head should be low")
        XCTAssertGreaterThan(crossingsPerSecond(.hihat), 5_000, "Hi-hat should be bright")
        XCTAssertGreaterThan(crossingsPerSecond(.ghungroo), 3_000, "Ghungroo bells should be high")
        XCTAssertGreaterThan(crossingsPerSecond(.tablaNa), crossingsPerSecond(.tablaGe) * 3,
                             "Dayan (Na) must sit far above bayan (Ge)")
    }

    func testCatalogueMetadata() {
        XCTAssertEqual(PadSound.allCases.count, 16)
        XCTAssertEqual(Set(PadSound.allCases.map(\.title)).count, PadSound.allCases.count, "Pad titles are unique")
        for sound in PadSound.allCases {
            XCTAssertFalse(sound.title.isEmpty, "\(sound) title")
            XCTAssertFalse(sound.symbol.isEmpty, "\(sound) symbol")
            XCTAssertEqual(sound.id, sound.rawValue)
        }
        for group in PadGroup.allCases {
            XCTAssertFalse(group.title.isEmpty)
            let members = PadSound.allCases.filter { $0.group == group }
            XCTAssertEqual(members.count, 4, "\(group) must have exactly four pads")
            XCTAssertEqual(group.sounds, members)
        }
    }

    func testPadLoopMetadata() {
        XCTAssertEqual(Set(PadLoop.allCases.map(\.id)).count, PadLoop.allCases.count)
        for loop in PadLoop.allCases {
            XCTAssertFalse(loop.title.isEmpty, "\(loop) title")
            XCTAssertFalse(loop.subtitle.isEmpty, "\(loop) subtitle")
            XCTAssertFalse(loop.symbol.isEmpty, "\(loop) symbol")
        }
    }

    private func assertWellFormed(_ samples: [Float], rate: Double, name: String,
                                  file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(samples.isEmpty, "\(name) is empty", file: file, line: line)
        guard let first = samples.first, let last = samples.last else { return }
        let seconds = Double(samples.count) / rate
        XCTAssertTrue((0.08...3.0).contains(seconds), "\(name) length \(seconds) s", file: file, line: line)
        XCTAssertTrue(samples.allSatisfy(\.isFinite), "\(name) has NaN/Inf", file: file, line: line)
        let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
        XCTAssertEqual(peak, SoundSynth.peakLevel, accuracy: 0.01, "\(name) peak", file: file, line: line)
        XCTAssertLessThan(abs(first), 1e-3, "\(name) starts with a click", file: file, line: line)
        XCTAssertLessThan(abs(last), 1e-3, "\(name) ends with a click", file: file, line: line)
        let tail = samples.suffix(32).reduce(Float(0)) { max($0, abs($1)) }
        XCTAssertLessThan(tail, 0.05, "\(name) is still loud at the very end", file: file, line: line)
    }
}

final class LoopSequencerTests: XCTestCase {
    private let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!

    func testFlagsAndTempoClamp() {
        let sequencer = LoopSequencer(format: format)
        XCTAssertFalse(sequencer.anyEnabled)
        sequencer.setEnabled(true, for: .dholBhangra)
        XCTAssertTrue(sequencer.isEnabled(.dholBhangra))
        XCTAssertFalse(sequencer.isEnabled(.houseBeat))
        XCTAssertTrue(sequencer.anyEnabled)
        sequencer.setEnabled(false, for: .dholBhangra)
        XCTAssertFalse(sequencer.anyEnabled)

        sequencer.bpm = 400
        XCTAssertEqual(sequencer.bpm, 200)
        sequencer.bpm = 20
        XCTAssertEqual(sequencer.bpm, 60)
        sequencer.bpm = .nan
        XCTAssertEqual(sequencer.bpm, 120)
    }

    func testAllLoopsTogetherStayFiniteAndUnderFullScale() throws {
        let (left, right) = try render(loops: PadLoop.allCases, bpm: 128, seconds: 2)
        let peak = (left + right).reduce(Float(0)) { max($0, abs($1)) }
        XCTAssertTrue((left + right).allSatisfy(\.isFinite))
        XCTAssertLessThanOrEqual(peak, 1.0, "Soft clip must keep the loop bus under full scale")
        XCTAssertGreaterThan(peak, 0.2, "Loops should be clearly audible")
    }

    func testDownbeatStartsImmediatelyAndSilenceWhenOff() throws {
        let (left, _) = try render(loops: [.houseBeat], bpm: 120, seconds: 0.25)
        XCTAssertGreaterThan(left.prefix(64).reduce(Float(0)) { max($0, abs($1)) }, 0,
                             "First kick lands on the first rendered frames")

        let (silentLeft, silentRight) = try render(loops: [], bpm: 120, seconds: 0.25)
        XCTAssertTrue(silentLeft.allSatisfy { $0 == 0 } && silentRight.allSatisfy { $0 == 0 })
    }

    /// Drives the sequencer's source node through an offline engine.
    private func render(loops: [PadLoop], bpm: Double, seconds: Double) throws -> ([Float], [Float]) {
        let engine = AVAudioEngine()
        let sequencer = LoopSequencer(format: format)
        engine.attach(sequencer.node)
        engine.connect(sequencer.node, to: engine.mainMixerNode, format: format)
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 512)
        sequencer.bpm = bpm
        for loop in loops { sequencer.setEnabled(true, for: loop) }
        sequencer.restartPattern()
        try engine.start()
        defer { engine.stop() }

        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 512))
        let total = Int(seconds * format.sampleRate)
        var left: [Float] = [], right: [Float] = []
        while left.count < total {
            let status = try engine.renderOffline(AVAudioFrameCount(min(512, total - left.count)), to: buffer)
            XCTAssertEqual(status, .success)
            let channels = try XCTUnwrap(buffer.floatChannelData)
            let frames = Int(buffer.frameLength)
            left.append(contentsOf: UnsafeBufferPointer(start: channels[0], count: frames))
            right.append(contentsOf: UnsafeBufferPointer(start: channels[1], count: frames))
        }
        return (left, right)
    }
}
