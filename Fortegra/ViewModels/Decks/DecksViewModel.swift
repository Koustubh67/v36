import Foundation
import Observation

/// The home screen: two decks with the crossfader between them and a tabbed control
/// panel underneath (cues, loops, FX, sound pads, mixer). Thin intent layer over
/// `MixerEngine` / `DeckController`.
@MainActor
@Observable
final class DecksViewModel {
    enum Panel: String, CaseIterable, Identifiable {
        case sounds, cues, loops, fx, mixer

        var id: String { rawValue }
        var title: String {
            switch self {
            case .sounds: "Sounds"
            case .cues: "Cues"
            case .loops: "Loops"
            case .fx: "FX"
            case .mixer: "EQ"
            }
        }
    }

    let mixer: MixerEngine
    var panel: Panel = .sounds
    /// Deck waiting for a song from the picker sheet.
    var pickerTarget: DeckID?
    var isSavePresented = false
    var isGuidePresented = false
    private(set) var showsGuideBanner: Bool

    @ObservationIgnored private let remoteConfig: RemoteConfigService
    @ObservationIgnored private let navigation: NavigationState
    @ObservationIgnored private let preferences: PreferencesStoring
    @ObservationIgnored let loader: DeckLoader

    init(mixer: MixerEngine, loader: DeckLoader, remoteConfig: RemoteConfigService, navigation: NavigationState, preferences: PreferencesStoring) {
        self.mixer = mixer
        self.loader = loader
        self.remoteConfig = remoteConfig
        self.navigation = navigation
        self.preferences = preferences
        showsGuideBanner = !preferences.hasSeenMixGuide
    }

    // MARK: State

    var config: AppConfig { remoteConfig.config }
    var tempoRange: Double { config.tempoRangePercent }
    var soundPadsEnabled: Bool { config.soundPadsEnabled }
    var hotCueCount: Int { DeckController.hotCueCount }
    var loopSizes: [Double] { DeckController.loopSizes }
    var masterBPM: Double? { mixer.masterBPM }
    var hasAnyTrack: Bool { mixer.deckA.track != nil || mixer.deckB.track != nil }

    func deck(_ id: DeckID) -> DeckController { mixer.deck(id) }

    func sliderRange(for id: DeckID) -> Double {
        max(tempoRange, abs(deck(id).tempoPercent).rounded(.up))
    }

    // MARK: Transport

    func togglePlay(_ id: DeckID) {
        let target = deck(id)
        if target.track == nil {
            pickerTarget = id
        } else if target.showsPlaying {
            target.pause()
        } else {
            loader.preview.stop()
            // If the other song is playing and this deck can't be heard, blend into it.
            if mixer.playSmoothly(id) {
                navigation.showToast("Switching to \(id.title) smoothly…", style: .info)
            }
        }
    }

    func cue(_ id: DeckID) { deck(id).cueTapped() }
    func seek(_ id: DeckID, fraction: Double) { deck(id).seek(fraction: fraction) }
    func jog(_ id: DeckID, degrees: Double) { deck(id).jog(degrees: degrees) }
    func endJog(_ id: DeckID) { deck(id).endJog() }
    /// Touching the crossfader always wins over an automatic blend.
    func setCrossfader(_ value: Double) {
        mixer.cancelTransition()
        mixer.setCrossfader(value)
    }
    func chooseSong(for id: DeckID) { pickerTarget = id }

    func load(_ track: Track, into id: DeckID) {
        loader.load(track, into: id, announce: false)
        pickerTarget = nil
    }

    func sync(_ id: DeckID) {
        let other = deck(id.other)
        guard let target = other.effectiveBPM else {
            navigation.showToast("Load a song on \(other.id.title) first", style: .info)
            return
        }
        guard deck(id).track?.bpm != nil else {
            navigation.showToast("This song has no tempo info to sync", style: .error)
            return
        }
        deck(id).sync(toBPM: target)
    }

    // MARK: Cues, loops, FX, EQ

    func hotCue(_ id: DeckID, index: Int) {
        guard deck(id).isReady else {
            navigation.showToast("Add a song to \(id.title) first", style: .info)
            return
        }
        deck(id).hotCueTapped(index)
    }

    func clearHotCue(_ id: DeckID, index: Int) { deck(id).clearHotCue(index) }
    func toggleLoop(_ id: DeckID, beats: Double) { deck(id).toggleLoop(beats: beats) }
    func setTempo(_ id: DeckID, percent: Double) { deck(id).setTempo(percent: percent) }
    func resetTempo(_ id: DeckID) { deck(id).setTempo(percent: 0) }
    func toggleKeyLock(_ id: DeckID) { deck(id).toggleKeyLock() }
    func setEQ(_ id: DeckID, band: DeckController.EQBand, value: Double) { deck(id).setEQ(band, value: value) }
    func setFilter(_ id: DeckID, value: Double) { deck(id).setFilter(value) }
    func setVolume(_ id: DeckID, value: Double) { deck(id).setVolume(value) }
    func toggleEcho(_ id: DeckID) { deck(id).toggleEcho() }
    func toggleReverb(_ id: DeckID) { deck(id).toggleReverb() }

    // MARK: Sounds

    func triggerPad(_ sound: PadSound) { mixer.triggerPad(sound) }
    func toggleRhythm(_ loop: PadLoop) {
        loader.preview.stop()
        mixer.toggleLoop(loop)
    }
    func isRhythmOn(_ loop: PadLoop) -> Bool { mixer.activeLoops.contains(loop) }
    func setPadLevel(_ value: Double) { mixer.setPadLevel(value) }
    func setLoopLevel(_ value: Double) { mixer.setLoopLevel(value) }

    // MARK: Save & guide

    func presentSave() {
        guard hasAnyTrack else {
            navigation.showToast("Add a song first, then save your mix", style: .info)
            return
        }
        isSavePresented = true
    }

    /// Re-reads the "seen the guide" flag (Settings can reset it) and opens the guide if
    /// Settings asked for it.
    func onAppear() {
        showsGuideBanner = !preferences.hasSeenMixGuide
        if navigation.pendingGuide {
            navigation.pendingGuide = false
            isGuidePresented = true
        }
    }

    func presentGuide() {
        isGuidePresented = true
        dismissGuideBanner()
    }

    func dismissGuideBanner() {
        showsGuideBanner = false
        preferences.hasSeenMixGuide = true
    }
}
