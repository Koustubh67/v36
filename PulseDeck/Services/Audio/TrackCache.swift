import Foundation

/// On-disk cache of streamed tracks so `AVAudioEngine` can run DSP on a local file.
/// Files live in Caches (purgeable, excluded from backup, file-protected) and are
/// evicted least-recently-used once the Remote Config size limit is exceeded.
final class TrackCache: @unchecked Sendable {
    private let fileManager = FileManager.default
    private let directory: URL
    private let session: URLSession
    private static let knownExtensions = ["mp3", "m4a", "wav", "aiff"]

    init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        directory = caches.appendingPathComponent("PulseDeckTracks", isDirectory: true)
        try? fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        )
        var resourceURL = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? resourceURL.setResourceValues(values)

        let configuration = URLSessionConfiguration.default
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 600
        session = URLSession(configuration: configuration)
    }

    func cachedFile(for track: Track) -> URL? {
        let base = baseName(for: track)
        for ext in Self.knownExtensions {
            let url = directory.appendingPathComponent("\(base).\(ext)")
            if fileManager.fileExists(atPath: url.path) {
                touch(url)
                return url
            }
        }
        return nil
    }

    /// Downloads `remote` (following redirects) into the cache and reports progress (0…1).
    func download(from remote: URL, for track: Track, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        if let cached = cachedFile(for: track) { return cached }

        let handle = DownloadHandle()
        let base = baseName(for: track)
        let directory = directory

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
                let task = session.downloadTask(with: remote) { tempURL, response, error in
                    handle.finish()
                    if let error {
                        continuation.resume(throwing: APIError.map(error))
                        return
                    }
                    guard let tempURL, let http = response as? HTTPURLResponse else {
                        continuation.resume(throwing: APIError.invalidResponse)
                        return
                    }
                    guard (200..<300).contains(http.statusCode) else {
                        continuation.resume(throwing: APIError.http(http.statusCode))
                        return
                    }
                    let destination = directory.appendingPathComponent("\(base).\(Self.fileExtension(for: http.mimeType))")
                    do {
                        let manager = FileManager.default
                        if manager.fileExists(atPath: destination.path) {
                            try manager.removeItem(at: destination)
                        }
                        try manager.moveItem(at: tempURL, to: destination)
                        try? manager.setAttributes(
                            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                            ofItemAtPath: destination.path
                        )
                        continuation.resume(returning: destination)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
                handle.start(task: task, progress: progress)
            }
        } onCancel: {
            handle.cancel()
        }
    }

    func totalSizeBytes() -> Int64 {
        files().reduce(0) { $0 + Int64($1.size) }
    }

    /// Deletes least-recently-used files until the cache fits in `limitBytes`.
    func enforceLimit(bytes limitBytes: Int64, protecting protected: Set<URL>) {
        var entries = files().sorted { $0.modified < $1.modified }
        var total = entries.reduce(Int64(0)) { $0 + Int64($1.size) }
        while total > limitBytes, let oldest = entries.first {
            entries.removeFirst()
            guard !protected.contains(oldest.url.standardizedFileURL) else { continue }
            try? fileManager.removeItem(at: oldest.url)
            total -= Int64(oldest.size)
        }
    }

    func clear(protecting protected: Set<URL> = []) {
        for entry in files() where !protected.contains(entry.url.standardizedFileURL) {
            try? fileManager.removeItem(at: entry.url)
        }
    }

    // MARK: Helpers

    private struct Entry {
        let url: URL
        let size: Int
        let modified: Date
    }

    private func files() -> [Entry] {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        let urls = (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys)) ?? []
        return urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
            return Entry(url: url.standardizedFileURL, size: values.fileSize ?? 0, modified: values.contentModificationDate ?? .distantPast)
        }
    }

    private func touch(_ url: URL) {
        try? fileManager.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
    }

    private func baseName(for track: Track) -> String {
        let safe = track.id.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) && $0.isASCII }
        return "\(track.source.rawValue)-\(String(String.UnicodeScalarView(safe)).prefix(64))"
    }

    private static func fileExtension(for mimeType: String?) -> String {
        switch mimeType?.lowercased() {
        case "audio/mp4", "audio/x-m4a", "audio/aac": "m4a"
        case "audio/wav", "audio/x-wav", "audio/wave": "wav"
        case "audio/aiff", "audio/x-aiff": "aiff"
        default: "mp3"
        }
    }
}

/// Holds the in-flight task and its progress observation so both can be torn down from
/// the cancellation handler, the completion handler, or whichever runs first.
private final class DownloadHandle: @unchecked Sendable {
    private let lock = NSLock()
    private var task: URLSessionDownloadTask?
    private var observation: NSKeyValueObservation?
    private var lastReported = -1.0
    private var isCancelled = false

    func start(task: URLSessionDownloadTask, progress: @escaping @Sendable (Double) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        self.task = task
        observation = task.progress.observe(\.fractionCompleted, options: [.new]) { [weak self] value, _ in
            self?.report(value.fractionCompleted, to: progress)
        }
        if isCancelled { task.cancel() } else { task.resume() }
    }

    func cancel() {
        lock.lock()
        isCancelled = true
        let task = task
        lock.unlock()
        task?.cancel()
        finish()
    }

    func finish() {
        lock.lock()
        observation?.invalidate()
        observation = nil
        lock.unlock()
    }

    private func report(_ value: Double, to progress: @Sendable (Double) -> Void) {
        lock.lock()
        let shouldReport = value - lastReported >= 0.02 || value >= 1
        if shouldReport { lastReported = value }
        lock.unlock()
        if shouldReport { progress(value) }
    }
}
