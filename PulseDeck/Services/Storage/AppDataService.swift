import Foundation

/// The two "clean up" actions in Settings:
/// - Free up space: removes songs kept after playing (they download again when needed).
/// - Delete all my data: removes everything this app stored, on the phone and in the cloud.
@MainActor
final class AppDataService {
    private let mixer: MixerEngine
    private let preview: PreviewPlayer
    private let folders: FolderStore
    private let localLibrary: LocalMusicLibrary
    private let cache: TrackCache
    private let preferences: PreferencesStoring
    private let navigation: NavigationState

    init(
        mixer: MixerEngine,
        preview: PreviewPlayer,
        folders: FolderStore,
        localLibrary: LocalMusicLibrary,
        cache: TrackCache,
        preferences: PreferencesStoring,
        navigation: NavigationState
    ) {
        self.mixer = mixer
        self.preview = preview
        self.folders = folders
        self.localLibrary = localLibrary
        self.cache = cache
        self.preferences = preferences
        self.navigation = navigation
    }

    /// Size of the songs kept after playing.
    func savedSongsBytes() async -> Int64 {
        let cache = cache
        return await Task.detached(priority: .utility) { cache.totalSizeBytes() }.value
    }

    /// Deletes kept songs, except the ones on the decks right now.
    func freeUpSpace() async {
        let cache = cache
        let keep = mixer.loadedFileURLs
        await Task.detached(priority: .utility) { cache.clear(protecting: keep) }.value
        URLCache.shared.removeAllCachedResponses()
    }

    /// Erases folders, saved mixes, imported songs, kept songs and every setting. The next
    /// launch looks like a fresh install, with a brand-new random device ID.
    func eraseEverything() async {
        preview.stop()
        mixer.ejectAll()
        localLibrary.removeAll()
        let cache = cache
        await Task.detached(priority: .userInitiated) { cache.clear() }.value
        URLCache.shared.removeAllCachedResponses()
        preferences.eraseAll()
        // Deletes the old cloud library, then switches to the new ID (read after the erase).
        folders.eraseEverything(thenUse: preferences.deviceID)
        navigation.reset()
    }
}
