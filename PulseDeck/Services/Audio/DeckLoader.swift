import Foundation

/// The one place songs get put on decks — from Explore, a folder, or the deck picker — so
/// "recently played", toasts and saved-mix restore behave the same everywhere.
@MainActor
final class DeckLoader {
    private let mixer: MixerEngine
    private let preferences: PreferencesStoring
    private let navigation: NavigationState
    /// The "listen first" player; anything that goes on a deck stops it.
    let preview: PreviewPlayer

    init(mixer: MixerEngine, preferences: PreferencesStoring, navigation: NavigationState, preview: PreviewPlayer) {
        self.mixer = mixer
        self.preferences = preferences
        self.navigation = navigation
        self.preview = preview
        mixer.onLoadFailed = { [weak navigation] track, _ in
            navigation?.showToast("Couldn't load \(track.title). The current song keeps playing.", style: .error)
        }
    }

    /// Best deck for a one-tap load: an empty deck first, otherwise the one not on air.
    var suggestedDeck: DeckID {
        if mixer.deckA.track == nil { return .a }
        if mixer.deckB.track == nil { return .b }
        return mixer.incomingDeck.id
    }

    func load(_ track: Track, into deck: DeckID, announce: Bool = true) {
        preview.stop()
        mixer.load(track, into: deck)
        preferences.recordPlayed(track)
        if announce { navigation.showToast("\(track.title) → \(deck.title)", style: .success) }
    }

    /// Restores a saved mix (both decks, positions, tempo, crossfader) or a saved song.
    func restore(_ item: FolderItem) {
        preview.stop()
        switch item.kind {
        case .song:
            load(item.trackA, into: suggestedDeck)
        case .mix:
            mixer.load(item.trackA, into: .a, startAt: item.positionA, tempo: item.tempoA)
            preferences.recordPlayed(item.trackA)
            if let trackB = item.trackB {
                mixer.load(trackB, into: .b, startAt: item.positionB ?? 0, tempo: item.tempoB)
                preferences.recordPlayed(trackB)
            }
            if let crossfader = item.crossfader { mixer.setCrossfader(crossfader) }
            navigation.showToast("Mix \"\(item.title)\" loaded", style: .success)
        }
        navigation.selectedTab = .decks
    }

    /// Snapshot of what's on the decks right now, ready to save into a folder.
    func currentMix(title: String, folderID: String) -> FolderItem? {
        let a = mixer.deckA
        let b = mixer.deckB
        guard let first = a.track ?? b.track else { return nil }
        let hasBoth = a.track != nil && b.track != nil
        return FolderItem(
            folderId: folderID,
            kind: hasBoth ? .mix : .song,
            title: title,
            trackA: first,
            trackB: hasBoth ? b.track : nil,
            positionA: a.track != nil ? a.position : b.position,
            positionB: hasBoth ? b.position : nil,
            tempoA: a.track != nil ? a.tempoPercent : b.tempoPercent,
            tempoB: hasBoth ? b.tempoPercent : nil,
            crossfader: hasBoth ? mixer.crossfader : nil
        )
    }

    var defaultMixTitle: String {
        switch (mixer.deckA.track, mixer.deckB.track) {
        case let (a?, b?): "\(a.title.prefix(28)) × \(b.title.prefix(28))"
        case let (a?, nil): String(a.title.prefix(60))
        case let (nil, b?): String(b.title.prefix(60))
        default: "My mix"
        }
    }
}
