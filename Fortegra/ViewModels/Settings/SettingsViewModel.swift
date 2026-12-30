import Foundation
import Observation

/// Settings holds only things about the app itself: learning, storage, your data and version.
@MainActor
@Observable
final class SettingsViewModel {
    private(set) var savedSongsText = "…"
    private(set) var hasSavedSongs = false
    private(set) var hiddenCount = 0
    private(set) var importedCount = 0
    private(set) var isErasing = false

    @ObservationIgnored private let data: AppDataService
    @ObservationIgnored private let localLibrary: LocalMusicLibrary
    @ObservationIgnored private let preferences: PreferencesStoring
    @ObservationIgnored private let navigation: NavigationState
    @ObservationIgnored private let onDataErased: () -> Void

    init(
        data: AppDataService,
        localLibrary: LocalMusicLibrary,
        preferences: PreferencesStoring,
        navigation: NavigationState,
        onDataErased: @escaping () -> Void
    ) {
        self.data = data
        self.localLibrary = localLibrary
        self.preferences = preferences
        self.navigation = navigation
        self.onDataErased = onDataErased
    }

    var appVersionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    // MARK: Intents

    func onAppear() {
        hiddenCount = preferences.reportedTrackIDs.count
        importedCount = localLibrary.tracks.count
        refreshSavedSongs()
    }

    /// Opens the Decks screen with the "How to mix" guide showing.
    func showMixingTips() {
        preferences.hasSeenMixGuide = false
        navigation.pendingGuide = true
        navigation.selectedTab = .decks
    }

    func openMyMusic() {
        navigation.selectedTab = .folders
    }

    func clearHiddenSongs() {
        preferences.clearReported()
        hiddenCount = 0
        navigation.showToast("Hidden songs will show again", style: .success)
    }

    func refreshSavedSongs() {
        Task { [weak self] in
            guard let bytes = await self?.data.savedSongsBytes() else { return }
            self?.savedSongsText = bytes > 0 ? bytes.byteCountText : "0 MB"
            self?.hasSavedSongs = bytes > 0
        }
    }

    /// Removes songs kept for faster replay. Nothing the user made is touched.
    func freeUpSpace() {
        Task { [weak self] in
            guard let self else { return }
            await self.data.freeUpSpace()
            self.refreshSavedSongs()
            self.navigation.showToast("Space freed up", style: .success)
        }
    }

    /// Erases everything, then the app starts again from the welcome screens.
    func deleteAllData() {
        guard !isErasing else { return }
        isErasing = true
        Task { [weak self] in
            guard let self else { return }
            await self.data.eraseEverything()
            self.isErasing = false
            self.onDataErased()
        }
    }
}
