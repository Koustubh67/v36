import AVFoundation
import XCTest
@testable import PulseDeck

final class AudiusDecodingTests: XCTestCase {
    func testDecodesTracksAndDropsMalformedItems() throws {
        let json = """
        {
          "data": [
            {
              "id": "Zp6ZvE7", "title": " Str8 Mix ", "duration": 190, "genre": "Electronic",
              "bpm": 126, "musical_key": "A minor", "play_count": 42,
              "is_streamable": true, "is_stream_gated": false, "is_available": true, "is_delete": false,
              "artwork": { "150x150": "https://cdn.example/150.jpg", "480x480": "https://cdn.example/480.jpg" },
              "user": { "name": "DJ Test", "handle": "djtest" }
            },
            { "id": "broken" },
            {
              "id": "gated1", "title": "Gated", "duration": 200, "bpm": "not-a-number",
              "is_stream_gated": true, "user": { "name": "Someone" }
            }
          ]
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(AudiusListResponse<AudiusTrackDTO>.self, from: json)
        XCTAssertEqual(response.data.count, 2, "Item missing required fields is dropped, not fatal")

        let first = response.data[0]
        XCTAssertTrue(first.isPlayable)
        let track = first.toDomain()
        XCTAssertEqual(track.title, "Str8 Mix")
        XCTAssertEqual(track.artist, "DJ Test")
        XCTAssertEqual(track.bpm, 126)
        XCTAssertEqual(track.artworkURL?.absoluteString, "https://cdn.example/480.jpg")
        XCTAssertEqual(track.source, .audiusStream)

        let gated = response.data[1]
        XCTAssertNil(gated.bpm, "Wrong-typed optional metadata becomes nil")
        XCTAssertFalse(gated.isPlayable, "Stream-gated tracks are filtered out")
    }
}

final class AppConfigTests: XCTestCase {
    func testOnlyAudiusHTTPSHostsAreAccepted() {
        XCTAssertNotNil(AppConfig.sanitizedHost("https://api.audius.co"))
        XCTAssertNotNil(AppConfig.sanitizedHost("https://discoveryprovider.audius.co"))
        XCTAssertNil(AppConfig.sanitizedHost("http://api.audius.co"), "Plain HTTP rejected")
        XCTAssertNil(AppConfig.sanitizedHost("https://evil.com"))
        XCTAssertNil(AppConfig.sanitizedHost("https://audius.co.evil.com"))
        XCTAssertNil(AppConfig.sanitizedHost("https://user:pass@api.audius.co"))
    }

    func testResolveClampsAndFallsBack() {
        let config = AppConfig.resolve(
            string: { key in
                switch key {
                case .audiusAPIHost: "https://attacker.example"
                case .defaultRegion: "india"
                case .blockedTerms: " Big Label ,big label,ab, Another Artist\nthird one "
                case .blockedTrackIDs: "AbC12, xyz9"
                case .maintenanceMessage: "   "
                default: nil
                }
            },
            number: { key in
                switch key {
                case .tempoRangePercent: 500
                case .smartBlendBeats: 7
                case .reelMaxSeconds: 5
                default: nil
                }
            },
            bool: { _ in nil }
        )
        XCTAssertEqual(config.audiusAPIHost, AppConfig.defaults.audiusAPIHost)
        XCTAssertEqual(config.defaultRegion, .india)
        XCTAssertEqual(config.blockedTerms, ["big label", "another artist", "third one"], "Trimmed, lowercased, de-duplicated, too-short dropped")
        XCTAssertEqual(config.blockedTrackIDs, ["AbC12", "xyz9"], "Track IDs keep their case")
        XCTAssertEqual(config.reelMaxSeconds, 60, "Clamped to 60…300")
        XCTAssertEqual(config.tempoRangePercent, 50)
        XCTAssertEqual(config.smartBlendBeats, AppConfig.defaults.smartBlendBeats)
        XCTAssertEqual(config.maintenanceMessage, "")
    }

    func testUnknownRegionFallsBackToDefault() {
        let config = AppConfig.resolve(
            string: { $0 == .defaultRegion ? "atlantis" : nil },
            number: { _ in nil },
            bool: { _ in nil }
        )
        XCTAssertEqual(config.defaultRegion, AppConfig.defaults.defaultRegion)
    }

    func testBlocklistMatchesTitleArtistAndID() {
        var config = AppConfig.defaults
        config.blockedTerms = ["famous singer"]
        config.blockedTrackIDs = ["bad1"]
        XCTAssertTrue(config.isBlocked(.fixture(id: "ok", title: "Song (Famous Singer cover)")))
        XCTAssertTrue(config.isBlocked(.fixture(id: "ok", artist: "FAMOUS SINGER Official")))
        XCTAssertTrue(config.isBlocked(.fixture(id: "bad1")))
        XCTAssertFalse(config.isBlocked(.fixture(id: "ok", title: "Original Beat", artist: "Indie Producer")))
    }

    func testSanitizedListCapsEntryLength() {
        let long = String(repeating: "x", count: 61)
        XCTAssertEqual(AppConfig.sanitizedList("\(long),fine", minLength: 1), ["fine"])
        XCTAssertEqual(AppConfig.sanitizedList(" , \n ,", minLength: 1), [])
    }
}

final class LibraryModelTests: XCTestCase {
    func testLocalFileNamesCannotEscapeTheFolder() {
        XCTAssertEqual(LocalMusicLibrary.fileName(from: "local-0f8c2a1e-aa.mp3"), "0f8c2a1e-aa.mp3")
        XCTAssertNil(LocalMusicLibrary.fileName(from: "local-../secrets"))
        XCTAssertNil(LocalMusicLibrary.fileName(from: "local-a/b.mp3"))
        XCTAssertNil(LocalMusicLibrary.fileName(from: "local-"))
        XCTAssertNil(LocalMusicLibrary.fileName(from: "audius-123"))
    }

    func testFolderItemRoundTripsWithoutID() throws {
        var item = FolderItem(folderId: "f1", kind: .mix, title: "Sangeet warm-up",
                              trackA: .fixture(id: "a"), trackB: .fixture(id: "b"),
                              positionA: 12, positionB: 30, tempoA: -2, tempoB: 1.5, crossfader: 0.25)
        item.id = "local-only"
        let encoded = try DatabaseCodec.encode(item)
        XCTAssertNil(encoded["id"], "The database key is never written inside the value")
        let decoded = try XCTUnwrap(DatabaseCodec.decode(FolderItem.self, from: encoded))
        XCTAssertEqual(decoded.trackB?.id, "b")
        XCTAssertEqual(decoded.crossfader, 0.25)
        XCTAssertEqual(decoded.subtitle, "Song a × Song b")
    }

    func testFolderColorsAreClamped() {
        XCTAssertEqual(FolderStyle.clampedColor(-3), 0)
        XCTAssertEqual(FolderStyle.clampedColor(99), FolderStyle.palette.count - 1)
        XCTAssertEqual(FolderStyle.palette.count, 6, "Database rules allow colour indices 0…5")
        for preset in FolderStyle.presets {
            XCTAssertLessThanOrEqual(preset.name.count, MixFolder.nameLimit)
        }
    }

    func testEveryRegionHasScenesAndEverySceneHasAQuery() {
        for region in ExploreRegion.allCases {
            XCTAssertFalse(region.scenes.isEmpty, region.rawValue)
            // Global uses the real trending charts; countries use popular searches for their scenes.
            XCTAssertEqual(region.topQueries.isEmpty, region == .global, region.rawValue)
        }
        for scene in ExploreScene.allCases {
            XCTAssertFalse(scene.query.trimmingCharacters(in: .whitespaces).isEmpty, scene.title)
        }
    }

    func testUniquedKeepsFirstOccurrence() {
        let tracks: [Track] = [.fixture(id: "a", title: "First"), .fixture(id: "b"), .fixture(id: "a", title: "Dup")]
        XCTAssertEqual(tracks.uniqued().map(\.title), ["First", "Song b"])
    }
}

final class AudioMathTests: XCTestCase {
    func testCrossfaderIsConstantPower() {
        for value in stride(from: -1.0, through: 1.0, by: 0.1) {
            let gains = MixerEngine.crossfadeGains(for: value)
            XCTAssertEqual(gains.a * gains.a + gains.b * gains.b, 1, accuracy: 0.0001)
        }
        let left = MixerEngine.crossfadeGains(for: -1)
        XCTAssertEqual(left.a, 1, accuracy: 0.0001)
        XCTAssertEqual(left.b, 0, accuracy: 0.0001)
    }

    func testEQAndFilterMapping() {
        XCTAssertEqual(DeckController.eqGain(-1), -30)
        XCTAssertEqual(DeckController.eqGain(1), 6)
        XCTAssertEqual(DeckController.lowPassFrequency(for: 0), 20_000, accuracy: 1)
        XCTAssertEqual(DeckController.lowPassFrequency(for: 1), 200, accuracy: 1)
        XCTAssertEqual(DeckController.highPassFrequency(for: 1), 4_000, accuracy: 1)
    }

    func testMeterLevelMapping() {
        XCTAssertEqual(DeckController.meterLevel(rms: 0), 0)
        XCTAssertEqual(DeckController.meterLevel(rms: 1), 1, accuracy: 0.0001)
        XCTAssertEqual(DeckController.meterLevel(rms: 0.0001), 0, "Below -45 dB reads as silence")
        let mid = DeckController.meterLevel(rms: 0.1) // -20 dB
        XCTAssertEqual(mid, 25.0 / 45.0, accuracy: 0.001)
    }

    func testWaveformResampleKeepsPeaks() {
        let values: [Float] = [0, 0.2, 1, 0.1, 0, 0.5]
        XCTAssertEqual(WaveformMath.resample(values, to: 3), [0.2, 1, 0.5])
        XCTAssertEqual(WaveformMath.resample([], to: 4), [0, 0, 0, 0])
        XCTAssertEqual(WaveformMath.window(values, start: 0.1, length: 0.2, binsPerSecond: 10), [0.2, 1])
    }
}

extension Track {
    static func fixture(id: String, title: String? = nil, artist: String = "Artist") -> Track {
        Track(id: id, title: title ?? "Song \(id)", artist: artist, artworkURL: nil, duration: 180,
              bpm: 120, musicalKey: nil, genre: nil, playCount: nil, source: .audiusStream)
    }
}

final class ScratchTests: XCTestCase {
    /// A 1-second mono ramp 0→1 at 8 kHz (the lowest rate Core Audio writes), so sample
    /// values reveal read position and direction.
    private func makeRampFile() throws -> AVAudioFile {
        let format = AVAudioFormat(standardFormatWithSampleRate: 8_000, channels: 1)!
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ramp-\(UUID().uuidString).caf")
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8_000)!
        buffer.frameLength = 8_000
        for index in 0..<8_000 { buffer.floatChannelData![0][index] = Float(index) / 7_999 }
        do {
            let writer = try AVAudioFile(forWriting: url, settings: format.settings)
            try writer.write(from: buffer)
        }
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return try AVAudioFile(forReading: url)
    }

    func testForwardGrainCoversTheDraggedSliceAtFingerSpeed() throws {
        let reader = try makeRampFile()
        let grain = try XCTUnwrap(DeckController.scratchGrain(reader: reader, from: 0.2, to: 0.4, outputSeconds: 0.1))
        XCTAssertEqual(Int(grain.frameLength), 800, "Output lasts as long as the finger took (0.1 s)")
        let samples = grain.floatChannelData![0]
        XCTAssertEqual(samples[0], 0.2, accuracy: 0.01)
        XCTAssertEqual(samples[799], 0.4, accuracy: 0.01)
        XCTAssertLessThan(samples[0], samples[799], "Forward drag plays forwards")
    }

    func testBackwardGrainPlaysReversed() throws {
        let reader = try makeRampFile()
        let grain = try XCTUnwrap(DeckController.scratchGrain(reader: reader, from: 0.6, to: 0.5, outputSeconds: 0.05))
        let samples = grain.floatChannelData![0]
        let last = Int(grain.frameLength) - 1
        XCTAssertEqual(samples[0], 0.6, accuracy: 0.01)
        XCTAssertEqual(samples[last], 0.5, accuracy: 0.01)
        XCTAssertGreaterThan(samples[0], samples[last], "Backward drag plays in reverse")
    }

    func testFlickIsCappedAtEightTimesSpeed() throws {
        let reader = try makeRampFile()
        let grain = try XCTUnwrap(DeckController.scratchGrain(reader: reader, from: 0, to: 0.9, outputSeconds: 0.02))
        let samples = grain.floatChannelData![0]
        XCTAssertEqual(samples[Int(grain.frameLength) - 1], 0.16, accuracy: 0.01, "0.02 s × 8 = 0.16 s of audio at most")
    }
}

@MainActor
final class PreferencesEraseTests: XCTestCase {
    func testEraseAllForgetsEverythingAndMakesANewDeviceID() throws {
        let suite = "pd.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("keep-me", forKey: "other.app.key")

        let store = PreferencesStore(defaults: defaults)
        store.hasCompletedOnboarding = true
        store.hasSeenMixGuide = true
        store.region = .india
        store.markReported("abc")
        let oldID = store.deviceID

        store.eraseAll()

        XCTAssertFalse(store.hasCompletedOnboarding)
        XCTAssertFalse(store.hasSeenMixGuide)
        XCTAssertNil(store.region)
        XCTAssertTrue(store.reportedTrackIDs.isEmpty)
        XCTAssertNotEqual(store.deviceID, oldID)
        XCTAssertEqual(store.deviceID.count, 36)
        XCTAssertEqual(defaults.string(forKey: "other.app.key"), "keep-me")
    }
}

final class OpenedFileTests: XCTestCase {
    func testOpensAndMeasuresFileOffTheMainThread() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("open-\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 8_000, channels: 1))
        do {
            let file = try AVAudioFile(forWriting: url, settings: format.settings)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_000))
            buffer.frameLength = 4_000
            try file.write(from: buffer)
        }
        let opened = try await DeckController.open(url)
        XCTAssertEqual(opened.length, 4_000)
        XCTAssertEqual(opened.format.sampleRate, 8_000)
    }
}

final class NetworkRetryTests: XCTestCase {
    func testRetriesOnlyTemporaryProblems() {
        XCTAssertTrue(HTTPClient.isWorthRetrying(APIError.http(500)))
        XCTAssertTrue(HTTPClient.isWorthRetrying(APIError.http(503)))
        XCTAssertTrue(HTTPClient.isWorthRetrying(APIError.http(429)))
        XCTAssertTrue(HTTPClient.isWorthRetrying(APIError.timedOut))
        XCTAssertFalse(HTTPClient.isWorthRetrying(APIError.http(400)))
        XCTAssertFalse(HTTPClient.isWorthRetrying(APIError.http(404)))
        XCTAssertFalse(HTTPClient.isWorthRetrying(APIError.offline))
        XCTAssertFalse(HTTPClient.isWorthRetrying(CancellationError()))
    }

    func testYearRangeIsNotOffered() {
        // Audius answers HTTP 400 for time=year.
        XCTAssertFalse(AppConfig.allowedTimeRanges.contains("year"))
    }
}
