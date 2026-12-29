import Foundation
import Observation

/// Live, app-wide view of the user's folders and what's saved in them. One pair of
/// Realtime Database listeners for the whole app; writes are local-first (offline
/// persistence), so the UI updates instantly and syncs when a connection is available.
@MainActor
@Observable
final class FolderStore {
    private(set) var folders: [MixFolder] = []
    private(set) var items: [FolderItem] = []
    private(set) var hasLoaded = false

    @ObservationIgnored private let database: RealtimeDatabaseService
    @ObservationIgnored private var deviceID: String
    @ObservationIgnored private var folderObservation: DatabaseObservation?
    @ObservationIgnored private var itemObservation: DatabaseObservation?

    init(database: RealtimeDatabaseService, deviceID: String) {
        self.database = database
        self.deviceID = deviceID
    }

    var isAvailable: Bool { database.isAvailable }

    /// Attaches the listeners once. Safe to call repeatedly.
    func start() {
        guard folderObservation == nil, database.isAvailable else {
            if !database.isAvailable { hasLoaded = true }
            return
        }
        folderObservation = database.observeFolders(deviceID: deviceID) { [weak self] folders in
            self?.folders = folders
            self?.hasLoaded = true
        }
        itemObservation = database.observeItems(deviceID: deviceID) { [weak self] items in
            self?.items = items
        }
    }

    /// Deletes this device's folders and saved items (cloud and offline copy), detaches the
    /// listeners and switches to `newDeviceID`. Call `start()` again to listen afresh.
    func eraseEverything(thenUse newDeviceID: String) {
        try? database.deleteLibrary(deviceID: deviceID)
        folderObservation?.cancel()
        itemObservation?.cancel()
        folderObservation = nil
        itemObservation = nil
        folders = []
        items = []
        hasLoaded = false
        deviceID = newDeviceID
    }

    func items(in folder: MixFolder) -> [FolderItem] {
        items.filter { $0.folderId == folder.id }
    }

    func count(in folder: MixFolder, kind: FolderItem.Kind) -> Int {
        items.lazy.filter { $0.folderId == folder.id && $0.kind == kind }.count
    }

    func folder(id: String) -> MixFolder? {
        folders.first { $0.id == id }
    }

    // MARK: Writes

    @discardableResult
    func createFolder(name: String, emoji: String, color: Int) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return try? database.createFolder(name: trimmed, emoji: emoji, color: color, deviceID: deviceID)
    }

    func renameFolder(_ folder: MixFolder, name: String, emoji: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try? database.updateFolder(id: folder.id, name: trimmed, emoji: emoji, deviceID: deviceID)
    }

    func deleteFolder(_ folder: MixFolder) {
        let itemIDs = items(in: folder).map(\.id)
        try? database.deleteFolder(id: folder.id, itemIDs: itemIDs, deviceID: deviceID)
    }

    func save(_ item: FolderItem) -> Bool {
        do {
            try database.saveItem(item, deviceID: deviceID)
            return true
        } catch {
            return false
        }
    }

    func delete(_ item: FolderItem) {
        try? database.deleteItem(id: item.id, deviceID: deviceID)
    }

    func contains(trackID: String, in folder: MixFolder) -> Bool {
        items.contains { $0.folderId == folder.id && $0.kind == .song && $0.trackA.id == trackID }
    }
}
