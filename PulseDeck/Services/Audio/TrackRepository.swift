import Foundation

/// Resolves a track to a local, engine-readable file.
@MainActor
protocol TrackResolving: AnyObject {
    func localFile(for track: Track, progress: @escaping @Sendable (Double) -> Void) async throws -> URL
}

@MainActor
final class TrackRepository: TrackResolving {
    private let catalog: MusicCatalogProviding
    private let cache: TrackCache
    private let localLibrary: LocalMusicLibrary
    private let configProvider: () -> AppConfig

    init(catalog: MusicCatalogProviding, cache: TrackCache, localLibrary: LocalMusicLibrary, configProvider: @escaping () -> AppConfig) {
        self.catalog = catalog
        self.cache = cache
        self.localLibrary = localLibrary
        self.configProvider = configProvider
    }

    func localFile(for track: Track, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        // Songs the user imported live on the device already.
        if track.source == .local {
            guard let file = localLibrary.fileURL(for: track) else { throw APIError.unavailable }
            progress(1)
            return file
        }
        guard !configProvider().isBlocked(track) else { throw APIError.unavailable }
        if let cached = cache.cachedFile(for: track) { return cached }
        guard let remote = catalog.streamURL(for: track) else { throw APIError.unavailable }
        let file = try await cache.download(from: remote, for: track, progress: progress)
        let limit = Int64(configProvider().cacheLimitMB) * 1_048_576
        let cache = cache
        Task.detached(priority: .utility) {
            cache.enforceLimit(bytes: limit, protecting: [file.standardizedFileURL])
        }
        return file
    }
}
