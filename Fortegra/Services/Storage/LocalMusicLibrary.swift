import AVFoundation
import Foundation
import Observation

/// Songs the user imported from the Files app (music they own). Files are copied into the
/// app's private Application Support folder — never uploaded, never shared.
@MainActor
@Observable
final class LocalMusicLibrary {
    private(set) var tracks: [Track] = []
    private(set) var isImporting = false

    @ObservationIgnored private let directory: URL
    @ObservationIgnored private let indexURL: URL

    static let supportedExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "caf", "flac"]
    static let maxFileBytes: Int64 = 200 * 1_048_576

    init(fileManager: FileManager = .default) {
        let base = (try? fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? fileManager.temporaryDirectory
        directory = base.appendingPathComponent("ImportedMusic", isDirectory: true)
        indexURL = directory.appendingPathComponent("index.json")
        try? fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        )
        tracks = loadIndex()
    }

    /// Audio file for an imported track, resolved against the current container path.
    func fileURL(for track: Track) -> URL? {
        guard track.source == .local, let name = Self.fileName(from: track.id) else { return nil }
        let url = directory.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Copies the picked files in and reads their tags. Returns the songs that were added.
    @discardableResult
    func importFiles(_ urls: [URL]) async -> [Track] {
        isImporting = true
        defer { isImporting = false }
        var added: [Track] = []
        for source in urls.prefix(50) {
            if let track = await importOne(source) { added.append(track) }
        }
        guard !added.isEmpty else { return [] }
        tracks = added + tracks
        saveIndex()
        return added
    }

    func remove(_ track: Track) {
        if let url = fileURL(for: track) { try? FileManager.default.removeItem(at: url) }
        tracks.removeAll { $0.id == track.id }
        saveIndex()
    }

    /// Deletes every imported song file.
    func removeAll() {
        let fileManager = FileManager.default
        let names = (try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names {
            try? fileManager.removeItem(at: directory.appendingPathComponent(name))
        }
        tracks = []
    }

    // MARK: Private

    private func importOne(_ source: URL) async -> Track? {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }

        let ext = source.pathExtension.lowercased()
        guard Self.supportedExtensions.contains(ext) else { return nil }
        let size = (try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        guard size > 0, size <= Self.maxFileBytes else { return nil }

        let token = UUID().uuidString.lowercased()
        let destination = directory.appendingPathComponent("\(token).\(ext)")
        do {
            try FileManager.default.copyItem(at: source, to: destination)
        } catch {
            AppLog.audio.error("Import copy failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }

        let asset = AVURLAsset(url: destination)
        let duration = (try? await asset.load(.duration)).map(CMTimeGetSeconds) ?? 0
        guard duration.isFinite, duration >= 5 else {
            try? FileManager.default.removeItem(at: destination)
            return nil
        }
        let metadata = (try? await asset.load(.commonMetadata)) ?? []
        let title = await Self.string(for: .commonIdentifierTitle, in: metadata)
            ?? source.deletingPathExtension().lastPathComponent
        let artist = await Self.string(for: .commonIdentifierArtist, in: metadata) ?? "My Music"

        return Track(
            id: "local-\(token).\(ext)",
            title: String(title.prefix(200)),
            artist: String(artist.prefix(120)),
            artworkURL: nil,
            duration: duration,
            bpm: nil,
            musicalKey: nil,
            genre: nil,
            playCount: nil,
            source: .local
        )
    }

    private static func string(for identifier: AVMetadataIdentifier, in items: [AVMetadataItem]) async -> String? {
        guard let item = AVMetadataItem.metadataItems(from: items, filteredByIdentifier: identifier).first,
              let value = try? await item.load(.stringValue)
        else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// `local-<uuid>.<ext>` → `<uuid>.<ext>`; rejects anything that could escape the folder.
    nonisolated static func fileName(from id: String) -> String? {
        guard id.hasPrefix("local-") else { return nil }
        let name = String(id.dropFirst("local-".count))
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-.")
        guard !name.isEmpty, !name.contains(".."), name.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return name
    }

    private func loadIndex() -> [Track] {
        guard let data = try? Data(contentsOf: indexURL),
              let saved = try? JSONDecoder().decode([Track].self, from: data)
        else { return [] }
        return saved.filter { fileURL(for: $0) != nil }
    }

    private func saveIndex() {
        guard let data = try? JSONEncoder().encode(tracks) else { return }
        try? data.write(to: indexURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
