import Foundation
import FirebaseDatabase

enum DatabaseServiceError: LocalizedError {
    case unavailable
    case writeRejected

    var errorDescription: String? {
        switch self {
        case .unavailable: "Cloud sync is unavailable right now."
        case .writeRejected: "That change wasn't saved. Please try again."
        }
    }
}

/// All Realtime Database reads and writes go through here. Paths (see database.rules.json):
/// - `/library/{deviceID}/folders/{id}` — the user's folders ("Party 🎉", "Love ❤️")
/// - `/library/{deviceID}/items/{id}`   — mixes and songs saved into those folders
/// - `/reports/{trackID}/{deviceID}`    — write-only copyright/abuse reports
/// - `/company_page`                    — read-only addresses of the company website
@MainActor
final class RealtimeDatabaseService {
    private let root: DatabaseReference?

    init() {
        root = FirebaseBootstrap.isConfigured ? Database.database().reference() : nil
    }

    var isAvailable: Bool { root != nil }

    // MARK: Connection

    func observeConnection(_ onChange: @escaping (Bool) -> Void) -> DatabaseObservation? {
        guard FirebaseBootstrap.isConfigured else { return nil }
        let ref = Database.database().reference(withPath: ".info/connected")
        let handle = ref.observe(.value) { snapshot in
            onChange(snapshot.value as? Bool ?? false)
        }
        return DatabaseObservation(query: ref, handle: handle)
    }

    // MARK: Folders

    func observeFolders(deviceID: String, onChange: @escaping ([MixFolder]) -> Void) -> DatabaseObservation? {
        guard let library = try? libraryRef(deviceID) else { return nil }
        let query = library.child("folders").queryOrdered(byChild: "createdAt").queryLimited(toLast: 200)
        let handle = query.observe(.value, with: { snapshot in
            var folders: [MixFolder] = []
            for case let child as DataSnapshot in snapshot.children {
                guard let value = child.value, var folder = DatabaseCodec.decode(MixFolder.self, from: value) else { continue }
                folder.id = child.key
                folders.append(folder)
            }
            onChange(folders.sorted { $0.createdAt < $1.createdAt })
        }, withCancel: { error in
            AppLog.firebase.error("Folders listener cancelled: \(error.localizedDescription, privacy: .public)")
        })
        return DatabaseObservation(query: query, handle: handle)
    }

    func observeItems(deviceID: String, onChange: @escaping ([FolderItem]) -> Void) -> DatabaseObservation? {
        guard let library = try? libraryRef(deviceID) else { return nil }
        let query = library.child("items").queryOrdered(byChild: "createdAt").queryLimited(toLast: 1000)
        let handle = query.observe(.value, with: { snapshot in
            var items: [FolderItem] = []
            for case let child as DataSnapshot in snapshot.children {
                guard let value = child.value, var item = DatabaseCodec.decode(FolderItem.self, from: value) else { continue }
                item.id = child.key
                items.append(item)
            }
            onChange(items.sorted { $0.createdAt > $1.createdAt })
        }, withCancel: { error in
            AppLog.firebase.error("Items listener cancelled: \(error.localizedDescription, privacy: .public)")
        })
        return DatabaseObservation(query: query, handle: handle)
    }

    /// Returns the new folder's ID. Writes are queued offline and sync when back online.
    @discardableResult
    func createFolder(name: String, emoji: String, color: Int, deviceID: String) throws -> String {
        let ref = try libraryRef(deviceID).child("folders").childByAutoId()
        let payload: [String: Any] = [
            "name": String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(MixFolder.nameLimit)),
            "emoji": String(emoji.prefix(4)),
            "color": FolderStyle.clampedColor(color),
            "createdAt": ServerValue.timestamp(),
        ]
        fireAndForget(ref, value: payload)
        return ref.key ?? ""
    }

    func updateFolder(id: String, name: String, emoji: String, deviceID: String) throws {
        let ref = try libraryRef(deviceID).child("folders").child(try safeKey(id))
        ref.updateChildValues([
            "name": String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(MixFolder.nameLimit)),
            "emoji": String(emoji.prefix(4)),
        ]) { error, _ in
            if let error { AppLog.firebase.error("Folder update rejected: \(error.localizedDescription, privacy: .public)") }
        }
    }

    /// Deletes a folder and everything saved in it in one atomic multi-path write.
    func deleteFolder(id: String, itemIDs: [String], deviceID: String) throws {
        let library = try libraryRef(deviceID)
        var updates: [String: Any] = ["folders/\(try safeKey(id))": NSNull()]
        for itemID in itemIDs { updates["items/\(try safeKey(itemID))"] = NSNull() }
        library.updateChildValues(updates) { error, _ in
            if let error { AppLog.firebase.error("Folder delete rejected: \(error.localizedDescription, privacy: .public)") }
        }
    }

    func saveItem(_ item: FolderItem, deviceID: String) throws {
        let ref = try libraryRef(deviceID).child("items").childByAutoId()
        var payload = try DatabaseCodec.encode(item.sanitizedForCloud())
        payload["createdAt"] = ServerValue.timestamp()
        fireAndForget(ref, value: payload)
    }

    func deleteItem(id: String, deviceID: String) throws {
        let ref = try libraryRef(deviceID).child("items").child(try safeKey(id))
        fireAndForget(ref, value: nil)
    }

    /// Removes every folder and saved item for this device ("Delete all my data").
    func deleteLibrary(deviceID: String) throws {
        fireAndForget(try libraryRef(deviceID), value: nil)
    }

    // MARK: Company page

    /// The company website's addresses from `/company_page`, falling back to the
    /// default privacy/GDPR URL if there is no record or no answer within `limit`.
    func companySite(domains: [String] = CompanySite.approvedDomains, within limit: Duration = .seconds(4)) async -> CompanySite? {
        guard !domains.isEmpty else { return nil }
        guard let root else { return CompanyPageViewModel.defaultSite() }
        let (answers, answer) = AsyncStream.makeStream(of: CompanySite?.self)
        root.child("company_page").getData { error, snapshot in
            if let error { AppLog.firebase.error("Company page read failed: \(error.localizedDescription, privacy: .public)") }
            answer.yield(CompanySite(record: snapshot?.value, domains: domains))
        }
        let timer = Task {
            try? await Task.sleep(for: limit)
            answer.yield(nil)
        }
        defer { timer.cancel() }
        for await site in answers {
            return site ?? CompanyPageViewModel.defaultSite()
        }
        return CompanyPageViewModel.defaultSite()
    }

    // MARK: Reports

    /// Flags a track for review (copyright or abuse). Write-only: nobody can read reports
    /// from the app; review them in the Firebase console and add IDs to `blocked_track_ids`.
    func reportTrack(id trackID: String, deviceID: String) throws {
        guard let root else { throw DatabaseServiceError.unavailable }
        let ref = root.child("reports").child(try safeKey(trackID)).child(deviceID)
        fireAndForget(ref, value: true)
    }

    // MARK: Helpers

    private func libraryRef(_ deviceID: String) throws -> DatabaseReference {
        guard let root else { throw DatabaseServiceError.unavailable }
        return root.child("library").child(deviceID)
    }

    /// Rejects keys that could address another path.
    private func safeKey(_ key: String) throws -> String {
        let forbidden = CharacterSet(charactersIn: ".#$[]/")
        guard !key.isEmpty, key.count <= 64, key.rangeOfCharacter(from: forbidden) == nil else {
            throw DatabaseServiceError.writeRejected
        }
        return key
    }

    /// Local-first write: the observer updates instantly (offline persistence is on) and
    /// the server confirms later. Rejections are logged, never surfaced as raw errors.
    private func fireAndForget(_ ref: DatabaseReference, value: Any?) {
        ref.setValue(value) { error, _ in
            if let error { AppLog.firebase.error("Write rejected: \(error.localizedDescription, privacy: .public)") }
        }
    }
}

private extension FolderItem {
    /// Strips values the rules would reject (device-local artwork paths, out-of-range numbers).
    func sanitizedForCloud() -> FolderItem {
        var copy = self
        copy.title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(FolderItem.titleLimit))
        if copy.title.isEmpty { copy.title = String(trackA.title.prefix(FolderItem.titleLimit)) }
        copy.trackA = trackA.sanitizedForCloud()
        copy.trackB = trackB?.sanitizedForCloud()
        copy.positionA = min(max(positionA, 0), 14_400)
        copy.positionB = positionB.map { min(max($0, 0), 14_400) }
        copy.tempoA = tempoA.map { min(max($0, -50), 50) }
        copy.tempoB = tempoB.map { min(max($0, -50), 50) }
        copy.crossfader = crossfader.map { min(max($0, -1), 1) }
        return copy
    }
}

private extension Track {
    func sanitizedForCloud() -> Track {
        let artwork = artworkURL.flatMap { $0.scheme == "https" && $0.absoluteString.count <= 500 ? $0 : nil }
        return Track(
            id: String(id.prefix(80)),
            title: String(title.prefix(200)),
            artist: String(artist.prefix(120)),
            artworkURL: artwork,
            duration: min(max(duration, 0), 14_400),
            bpm: bpm.flatMap { $0 > 0 && $0 < 400 ? $0 : nil },
            musicalKey: musicalKey.map { String($0.prefix(24)) },
            genre: genre.map { String($0.prefix(40)) },
            playCount: playCount.map { max(0, $0) },
            source: source
        )
    }
}