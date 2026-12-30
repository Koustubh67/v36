import Foundation

/// A catalog of streamable tracks. Implemented by `AudiusAPI`; swap in a mock for previews/tests.
@MainActor
protocol MusicCatalogProviding: AnyObject {
    /// `time`: week | month | year | allTime (nil = Remote Config default).
    func trending(genre: String?, time: String?) async throws -> [Track]
    /// Audius' chart of rising artists with smaller followings.
    func undergroundTrending() async throws -> [Track]
    func search(query: String, popular: Bool) async throws -> [Track]
    func streamURL(for track: Track) -> URL?
}

extension MusicCatalogProviding {
    func trending(genre: String?) async throws -> [Track] { try await trending(genre: genre, time: nil) }
    func search(query: String) async throws -> [Track] { try await search(query: query, popular: false) }
}

/// Audius open API (https://docs.audius.org). Free, keyless, full-length streams of
/// artist-uploaded music. Host and app name come from Remote Config, so nothing
/// secret is compiled into the binary.
@MainActor
final class AudiusAPI: MusicCatalogProviding {
    private let http: HTTPClient
    private let configProvider: () -> AppConfig

    init(http: HTTPClient, configProvider: @escaping () -> AppConfig) {
        self.http = http
        self.configProvider = configProvider
    }

    func trending(genre: String?, time: String?) async throws -> [Track] {
        let config = configProvider()
        let range = time.flatMap { AppConfig.allowedTimeRanges.contains($0) ? $0 : nil } ?? config.trendingTimeRange
        var query = [("time", range), ("limit", "50")]
        if let genre, !genre.isEmpty { query.append(("genre", genre)) }
        let url = try makeURL(path: "/v1/tracks/trending", query: query, config: config)
        let response = try await http.get(url, as: AudiusListResponse<AudiusTrackDTO>.self)
        return filter(response.data, config: config)
    }

    func undergroundTrending() async throws -> [Track] {
        let config = configProvider()
        let url = try makeURL(path: "/v1/tracks/trending/underground", query: [("limit", "50")], config: config)
        let response = try await http.get(url, as: AudiusListResponse<AudiusTrackDTO>.self)
        return filter(response.data, config: config)
    }

    func search(query text: String, popular: Bool) async throws -> [Track] {
        let config = configProvider()
        let trimmed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        guard !trimmed.isEmpty else { return [] }
        var query = [("query", trimmed), ("limit", "50")]
        if popular { query.append(("sort_method", "popular")) }
        let url = try makeURL(path: "/v1/tracks/search", query: query, config: config)
        let response = try await http.get(url, as: AudiusListResponse<AudiusTrackDTO>.self)
        return filter(response.data, config: config)
    }

    /// `…/v1/tracks/{id}/stream` 302-redirects to a short-lived signed MP3 URL. The signed URL
    /// is followed by URLSession and never logged or stored.
    func streamURL(for track: Track) -> URL? {
        guard track.source == .audiusStream,
              let id = track.id.addingPercentEncoding(withAllowedCharacters: .pdQueryValueAllowed)
        else { return nil }
        return try? makeURL(path: "/v1/tracks/\(id)/stream", query: [], config: configProvider())
    }

    // MARK: Helpers

    private func filter(_ items: [AudiusTrackDTO], config: AppConfig) -> [Track] {
        let maxSeconds = Double(config.maxTrackMinutes * 60)
        return items
            .filter { $0.isPlayable && $0.duration >= 20 && $0.duration <= maxSeconds }
            .map { $0.toDomain() }
            .filter { !config.isBlocked($0) }
    }

    private func makeURL(path: String, query: [(String, String)], config: AppConfig) throws -> URL {
        guard var components = URLComponents(url: config.audiusAPIHost, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        components.percentEncodedPath = path
        // Strict encoding: URLComponents leaves `&`, `+` and `=` raw in values, which breaks
        // genres such as "Drum & Bass".
        let items = (query + [("app_name", config.audiusAppName)]).map { name, value in
            URLQueryItem(name: name, value: value.addingPercentEncoding(withAllowedCharacters: .pdQueryValueAllowed))
        }
        components.percentEncodedQueryItems = items
        guard let url = components.url, url.scheme == "https" else { throw APIError.invalidURL }
        return url
    }
}

extension CharacterSet {
    /// RFC 3986 unreserved characters (ASCII only).
    static let pdQueryValueAllowed = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )
}
