import Foundation
import Observation

/// "My Folders": user folders (Party 🎉, Love ❤️…) holding saved mixes and songs, plus
/// "My Music" — songs imported from the Files app.
@MainActor
@Observable
final class FoldersViewModel {
    let store: FolderStore
    let localLibrary: LocalMusicLibrary
    var isCreatePresented = false
    var isImporterPresented = false
    var renamingFolder: MixFolder?
    /// Folder that imported songs go into (nil = My Music only).
    @ObservationIgnored private var importTarget: MixFolder?

    @ObservationIgnored private let loader: DeckLoader
    @ObservationIgnored private let navigation: NavigationState

    init(store: FolderStore, localLibrary: LocalMusicLibrary, loader: DeckLoader, navigation: NavigationState) {
        self.store = store
        self.localLibrary = localLibrary
        self.loader = loader
        self.navigation = navigation
    }

    var folders: [MixFolder] { store.folders }
    var isCloudAvailable: Bool { store.isAvailable }
    var suggestedPresets: [FolderStyle.Preset] {
        let existing = Set(folders.map { $0.name.lowercased() })
        return FolderStyle.presets.filter { !existing.contains($0.name.lowercased()) }
    }

    func onAppear() { store.start() }

    func items(in folder: MixFolder) -> [FolderItem] { store.items(in: folder) }

    func summary(for folder: MixFolder) -> String {
        let mixes = store.count(in: folder, kind: .mix)
        let songs = store.count(in: folder, kind: .song)
        if mixes == 0 && songs == 0 { return "Empty" }
        var parts: [String] = []
        if mixes > 0 { parts.append(mixes == 1 ? "1 mix" : "\(mixes) mixes") }
        if songs > 0 { parts.append(songs == 1 ? "1 song" : "\(songs) songs") }
        return parts.joined(separator: " · ")
    }

    func artwork(for folder: MixFolder) -> [URL] {
        Array(items(in: folder).compactMap { $0.trackA.artworkURL }.prefix(3))
    }

    // MARK: Folder intents

    func createPreset(_ preset: FolderStyle.Preset) {
        if store.createFolder(name: preset.name, emoji: preset.emoji, color: preset.color) != nil {
            navigation.showToast("\(preset.emoji) \(preset.name) folder created", style: .success)
        }
    }

    func createFolder(name: String, emoji: String, color: Int) {
        if store.createFolder(name: name, emoji: emoji, color: color) != nil {
            navigation.showToast("\(emoji) \(name) folder created", style: .success)
        }
    }

    func rename(_ folder: MixFolder, name: String, emoji: String) {
        store.renameFolder(folder, name: name, emoji: emoji)
    }

    func delete(_ folder: MixFolder) {
        store.deleteFolder(folder)
        navigation.showToast("Folder deleted", style: .info)
    }

    // MARK: Item intents

    func open(_ item: FolderItem) { loader.restore(item) }

    func remove(_ item: FolderItem) { store.delete(item) }

    /// Puts a song on a deck and jumps to the Decks screen to start editing.
    func load(_ track: Track, into deck: DeckID) {
        loader.load(track, into: deck)
        navigation.selectedTab = .decks
    }

    func findSongs() { navigation.selectedTab = .explore }

    // MARK: Listen first

    var preview: PreviewPlayer { loader.preview }
    func togglePreview(_ track: Track) { preview.toggle(track) }
    func isPreviewing(_ track: Track) -> Bool { preview.isPreviewing(track) }
    func isPreviewPlaying(_ track: Track) -> Bool { preview.isPreviewing(track) && preview.isPlaying }
    func stopPreview() { preview.stop() }

    // MARK: Import from device

    /// Opens the Files picker; songs land in My Music and, if given, in `folder` too.
    func presentImport(into folder: MixFolder? = nil) {
        importTarget = folder
        isImporterPresented = true
    }

    func handleImport(_ result: Result<[URL], Error>) {
        let target = importTarget
        importTarget = nil
        switch result {
        case .success(let urls):
            Task { [weak self] in
                guard let self else { return }
                let added = await self.localLibrary.importFiles(urls)
                guard !added.isEmpty else {
                    self.navigation.showToast("Couldn't import those files. Try MP3, M4A or WAV under 200 MB.", style: .error)
                    return
                }
                let count = added.count == 1 ? "1 song" : "\(added.count) songs"
                if let target {
                    for track in added {
                        _ = self.store.save(FolderItem(folderId: target.id, kind: .song, title: track.title, trackA: track))
                    }
                    self.navigation.showToast("\(count) added to \(target.emoji) \(target.name)", style: .success)
                } else {
                    self.navigation.showToast("\(count) added to My Music", style: .success)
                }
            }
        case .failure:
            navigation.showToast("Import was cancelled", style: .info)
        }
    }

    func removeLocal(_ track: Track) { localLibrary.remove(track) }
}

/// Backs the "Save to folder" sheet for both the current mix and a single song.
@MainActor
@Observable
final class SaveToFolderViewModel {
    enum Content {
        case currentMix
        case song(Track)
    }

    var title: String
    var selectedFolderID: String?
    var newFolderName = ""
    var newFolderEmoji = "🎉"

    let content: Content
    let store: FolderStore
    @ObservationIgnored private let loader: DeckLoader
    @ObservationIgnored private let navigation: NavigationState

    init(content: Content, store: FolderStore, loader: DeckLoader, navigation: NavigationState) {
        self.content = content
        self.store = store
        self.loader = loader
        self.navigation = navigation
        switch content {
        case .currentMix: title = loader.defaultMixTitle
        case .song(let track): title = track.title
        }
        selectedFolderID = store.folders.last?.id
        store.start()
    }

    var folders: [MixFolder] { store.folders }
    var isMix: Bool { if case .currentMix = content { true } else { false } }
    var headline: String { isMix ? "Save this mix" : "Add to folder" }
    var canSave: Bool {
        selectedFolderID != nil && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func createFolder() {
        let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let id = store.createFolder(name: name, emoji: newFolderEmoji, color: Int.random(in: 0..<FolderStyle.palette.count)) else { return }
        selectedFolderID = id
        newFolderName = ""
    }

    func createPreset(_ preset: FolderStyle.Preset) {
        if let id = store.createFolder(name: preset.name, emoji: preset.emoji, color: preset.color) {
            selectedFolderID = id
        }
    }

    /// Returns true when saved (the sheet then closes).
    func save() -> Bool {
        guard let folderID = selectedFolderID, let folder = store.folder(id: folderID) ?? pendingFolder(folderID) else { return false }
        let item: FolderItem?
        switch content {
        case .currentMix:
            item = loader.currentMix(title: title, folderID: folderID)
        case .song(let track):
            if store.contains(trackID: track.id, in: folder) {
                navigation.showToast("Already in \(folder.emoji) \(folder.name)", style: .info)
                return true
            }
            item = FolderItem(folderId: folderID, kind: .song, title: title, trackA: track)
        }
        guard let item, store.save(item) else {
            navigation.showToast("Couldn't save right now. Please try again.", style: .error)
            return false
        }
        navigation.showToast("Saved to \(folder.emoji) \(folder.name)", style: .success)
        return true
    }

    /// A folder created a moment ago may not have echoed back from the listener yet.
    private func pendingFolder(_ id: String) -> MixFolder? {
        MixFolder(id: id, name: "your folder", emoji: "📁", color: 0)
    }
}
