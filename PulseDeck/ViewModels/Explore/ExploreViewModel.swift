import Foundation
import Observation

/// Explore: country + scene filters (Bollywood, Hollywood, K-Pop…), curated shelves
/// (Trending, Reel-ready, Most played, Fresh, Jump back in) and search.
@MainActor
@Observable
final class ExploreViewModel {
    enum LoadState: Equatable {
        case idle, loading, loaded
        case failed(String)
    }

    var query = "" {
        didSet { if query != oldValue { scheduleSearch() } }
    }
    private(set) var region: ExploreRegion
    private(set) var scene: ExploreScene?
    private(set) var shelves: [ExploreShelf: [Track]] = [:]
    /// Shelves already fetched this session, so switching back to a country is instant.
    @ObservationIgnored private var shelfCache: [ExploreRegion: [ExploreShelf: [Track]]] = [:]
    private(set) var shelfState: LoadState = .idle
    private(set) var sceneTracks: [Track] = []
    private(set) var sceneState: LoadState = .idle
    private(set) var searchResults: [Track] = []
    private(set) var searchState: LoadState = .idle
    /// Track waiting for the "Add to folder" sheet.
    var folderCandidate: Track?

    @ObservationIgnored private let catalog: MusicCatalogProviding
    @ObservationIgnored private let preferences: PreferencesStoring
    @ObservationIgnored private let remoteConfig: RemoteConfigService
    @ObservationIgnored private let database: RealtimeDatabaseService
    @ObservationIgnored private let navigation: NavigationState
    @ObservationIgnored private let loader: DeckLoader
    @ObservationIgnored let mixer: MixerEngine
    @ObservationIgnored let localLibrary: LocalMusicLibrary
    @ObservationIgnored private var shelfTask: Task<Void, Never>?
    @ObservationIgnored private var sceneTask: Task<Void, Never>?
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    /// Observed, so a reported song disappears from every list immediately.
    private var hidden: Set<String>

    init(
        catalog: MusicCatalogProviding,
        preferences: PreferencesStoring,
        remoteConfig: RemoteConfigService,
        database: RealtimeDatabaseService,
        navigation: NavigationState,
        loader: DeckLoader,
        mixer: MixerEngine,
        localLibrary: LocalMusicLibrary
    ) {
        self.catalog = catalog
        self.preferences = preferences
        self.remoteConfig = remoteConfig
        self.database = database
        self.navigation = navigation
        self.loader = loader
        self.mixer = mixer
        self.localLibrary = localLibrary
        region = preferences.region ?? remoteConfig.config.defaultRegion
        hidden = preferences.reportedTrackIDs
    }

    deinit {
        shelfTask?.cancel()
        sceneTask?.cancel()
        searchTask?.cancel()
    }

    // MARK: Derived

    var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }
    var recentTracks: [Track] { visible(preferences.recentTracks) }
    var myMusic: [Track] { localLibrary.tracks }
    var scenes: [ExploreScene] { region.scenes }

    func tracks(for shelf: ExploreShelf) -> [Track] {
        shelf == .recent ? recentTracks : visible(shelves[shelf] ?? [])
    }

    var visibleSceneTracks: [Track] { visible(sceneTracks) }
    var visibleSearchResults: [Track] { visible(searchResults) }

    func loadedDeck(for track: Track) -> DeckID? {
        if mixer.deckA.track?.id == track.id { return .a }
        if mixer.deckB.track?.id == track.id { return .b }
        return nil
    }

    func isPlaying(_ track: Track) -> Bool {
        (mixer.deckA.track?.id == track.id && mixer.deckA.isPlaying)
            || (mixer.deckB.track?.id == track.id && mixer.deckB.isPlaying)
    }

    var suggestedDeck: DeckID { loader.suggestedDeck }

    // MARK: Intents

    func onAppear() {
        if shelfState == .idle { reloadShelves() }
    }

    func selectRegion(_ newRegion: ExploreRegion) {
        guard newRegion != region else { return }
        region = newRegion
        preferences.region = newRegion
        scene = nil
        sceneTracks = []
        sceneTask?.cancel()
        if let cached = shelfCache[newRegion] {
            shelfTask?.cancel()
            shelves = cached
            shelfState = .loaded
        } else {
            // Clear the old country's songs right away so the change is visible.
            shelves = [:]
            reloadShelves()
        }
    }

    /// Shelf subtitle that says where the songs come from for the chosen country.
    func subtitle(for shelf: ExploreShelf) -> String {
        guard region != .global else { return shelf.subtitle }
        let top = region.scenes.prefix(3).map(\.title)
        let more = region.scenes.dropFirst(3).prefix(2).map(\.title)
        switch shelf {
        case .trending: return "Most popular \(Self.list(top)) songs"
        case .reelReady: return "Short and catchy, under 3½ minutes"
        case .legends: return "The most played \(region.title) picks"
        case .fresh: return more.isEmpty ? shelf.subtitle : "More from \(Self.list(more))"
        case .recent: return shelf.subtitle
        }
    }

    func selectScene(_ newScene: ExploreScene?) {
        guard newScene != scene else {
            scene = nil
            return
        }
        scene = newScene
        sceneTracks = []
        guard let newScene else { return }
        sceneState = .loading
        sceneTask?.cancel()
        sceneTask = Task { [weak self] in
            guard let self else { return }
            do {
                var tracks: [Track] = []
                if let genre = newScene.genre {
                    // Genre charts are exact but sometimes fail or come back thin on Audius;
                    // fall back to a popular search for the same style.
                    tracks = (try? await self.catalog.trending(genre: genre, time: "month")) ?? []
                }
                if tracks.count < 8 {
                    let found = try await self.catalog.search(query: newScene.query, popular: true)
                    tracks = (tracks + found).uniqued()
                }
                guard !Task.isCancelled, self.scene == newScene else { return }
                self.sceneTracks = tracks
                self.sceneState = .loaded
            } catch {
                guard !Task.isCancelled else { return }
                self.sceneState = .failed(error.userMessage)
            }
        }
    }

    func reloadShelves() {
        shelfTask?.cancel()
        shelfState = .loading
        let region = region
        let reelMax = Double(remoteConfig.config.reelMaxSeconds)
        shelfTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await self.fetchShelves(for: region, reelMaxSeconds: reelMax)
                guard !Task.isCancelled, self.region == region else { return }
                self.shelves = result
                self.shelfCache[region] = result
                self.shelfState = .loaded
            } catch {
                guard !Task.isCancelled else { return }
                self.shelfState = .failed(error.userMessage)
            }
        }
    }

    func load(_ track: Track, into deck: DeckID) {
        loader.load(track, into: deck)
    }

    // MARK: Listen first

    var preview: PreviewPlayer { loader.preview }
    func togglePreview(_ track: Track) { preview.toggle(track) }
    func isPreviewing(_ track: Track) -> Bool { preview.isPreviewing(track) }
    func isPreviewPlaying(_ track: Track) -> Bool { preview.isPreviewing(track) && preview.isPlaying }
    func stopPreview() { preview.stop() }

    /// Hides the track everywhere on this device and files a report for review.
    func report(_ track: Track) {
        hidden.insert(track.id)
        preferences.markReported(track.id)
        if track.source == .audiusStream {
            try? database.reportTrack(id: track.id, deviceID: preferences.deviceID)
        }
        navigation.showToast("Thanks — this song is hidden and will be reviewed", style: .success)
    }

    // MARK: Private

    private func visible(_ tracks: [Track]) -> [Track] {
        let config = remoteConfig.config
        return tracks.filter { !hidden.contains($0.id) && !config.isBlocked($0) }
    }

    private func fetchShelves(for region: ExploreRegion, reelMaxSeconds: Double) async throws -> [ExploreShelf: [Track]] {
        if region == .global {
            // Each shelf loads on its own: one slow or failed request no longer blanks the page.
            let catalog = catalog
            async let weekly = Self.attempt { try await catalog.trending(genre: nil, time: "week") }
            async let allTime = Self.attempt { try await catalog.trending(genre: nil, time: "allTime") }
            async let rising = Self.attempt { try await catalog.undergroundTrending() }
            let results = await [weekly, allTime, rising]
            try Task.checkCancellation()
            try Self.throwIfAllFailed(results)
            let legends = (try? results[1].get()) ?? []
            let fresh = (try? results[2].get()) ?? []
            let trending = (try? results[0].get()) ?? legends
            let reels = (trending + legends).uniqued().filter { $0.duration <= reelMaxSeconds }
            return [
                .trending: Array(trending.prefix(20)),
                .reelReady: Array(reels.sorted { ($0.playCount ?? 0) > ($1.playCount ?? 0) }.prefix(16)),
                .legends: Array(legends.prefix(16)),
                .fresh: Array(fresh.prefix(16)),
            ]
        }

        // Regional: Audius has no country charts, so merge the most popular results for
        // the country's main scenes, then slice them different ways.
        // All searches run at the same time; results keep the scene order.
        let queries = region.scenes.prefix(5).map(\.query)
        let catalog = catalog
        let results = await withTaskGroup(of: (Int, Result<[Track], Error>).self) { group -> [Result<[Track], Error>] in
            for (index, query) in queries.enumerated() {
                group.addTask { (index, await Self.attempt { try await catalog.search(query: query, popular: true) }) }
            }
            var ordered = [Result<[Track], Error>](repeating: .success([]), count: queries.count)
            for await (index, result) in group { ordered[index] = result }
            return ordered
        }
        try Task.checkCancellation()
        try Self.throwIfAllFailed(Array(results.prefix(3)))
        let pools = results.prefix(3).compactMap { try? $0.get() }.filter { !$0.isEmpty }
        guard !pools.isEmpty else { throw APIError.http(404) }
        let interleaved = Self.interleave(pools).uniqued()
        let freshPool = results.dropFirst(3).compactMap { try? $0.get() }.flatMap { $0 }
        let byPlays = interleaved.sorted { ($0.playCount ?? 0) > ($1.playCount ?? 0) }
        return [
            .trending: Array(interleaved.prefix(20)),
            .reelReady: Array(byPlays.filter { $0.duration <= reelMaxSeconds }.prefix(16)),
            .legends: Array(byPlays.prefix(16)),
            .fresh: Array(freshPool.uniqued().filter { !interleaved.contains($0) }.prefix(16)),
        ]
    }

    nonisolated private static func attempt(_ operation: () async throws -> [Track]) async -> Result<[Track], Error> {
        do { return .success(try await operation()) } catch { return .failure(error) }
    }

    /// Shows the real reason (offline, service trouble…) only when nothing loaded at all.
    nonisolated private static func throwIfAllFailed(_ results: [Result<[Track], Error>]) throws {
        var firstError: Error?
        for result in results {
            switch result {
            case .success: return
            case .failure(let error): firstError = firstError ?? error
            }
        }
        if let firstError { throw firstError }
    }

    private static func list(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " & " + names[names.count - 1]
        }
    }

    private static func interleave(_ pools: [[Track]]) -> [Track] {
        var result: [Track] = []
        let longest = pools.map(\.count).max() ?? 0
        for index in 0..<longest {
            for pool in pools where index < pool.count { result.append(pool[index]) }
        }
        return result
    }

    private func scheduleSearch() {
        searchTask?.cancel()
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            searchResults = []
            searchState = .idle
            return
        }
        searchState = .loading
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard let self, !Task.isCancelled else { return }
            do {
                let results = try await self.catalog.search(query: text, popular: true)
                guard !Task.isCancelled else { return }
                let local = self.localLibrary.tracks.filter {
                    $0.title.localizedCaseInsensitiveContains(text) || $0.artist.localizedCaseInsensitiveContains(text)
                }
                self.searchResults = local + results
                self.searchState = .loaded
            } catch {
                guard !Task.isCancelled else { return }
                self.searchState = .failed(error.userMessage)
            }
        }
    }
}

extension Array where Element == Track {
    /// Removes duplicate IDs, keeping the first occurrence.
    func uniqued() -> [Track] {
        var seen = Set<String>()
        return filter { seen.insert($0.id).inserted }
    }
}
