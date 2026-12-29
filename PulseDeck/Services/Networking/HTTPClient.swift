import Foundation

enum APIError: LocalizedError, Equatable {
    case invalidURL
    case invalidResponse
    case http(Int)
    case decoding
    case offline
    case timedOut
    case unavailable

    var errorDescription: String? {
        switch self {
        case .offline: "You're offline. Check your connection and try again."
        case .timedOut: "The music service took too long to respond."
        case .http(429): "Too many requests — please wait a moment."
        case .http(let code) where code >= 500: "The music service is having trouble right now."
        case .http: "Couldn't load music right now."
        case .decoding, .invalidResponse: "Got an unexpected response from the music service."
        case .invalidURL: "The music service is misconfigured."
        case .unavailable: "This track isn't available to stream."
        }
    }

    /// Converts transport errors into safe, user-facing cases.
    static func map(_ error: Error) -> Error {
        if error is APIError || error is CancellationError { return error }
        guard let urlError = error as? URLError else { return error }
        switch urlError.code {
        case .cancelled: return CancellationError()
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            return APIError.offline
        case .timedOut: return APIError.timedOut
        default: return APIError.invalidResponse
        }
    }
}

/// Minimal JSON-over-HTTPS client. Uses an ephemeral session, so no responses, cookies or
/// credentials are written to disk.
struct HTTPClient: Sendable {
    let session: URLSession

    static func makeDefault() -> HTTPClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.httpAdditionalHeaders = ["Accept": "application/json"]
        return HTTPClient(session: URLSession(configuration: configuration))
    }

    /// Audius sometimes answers with a 5xx or drops a request under load. Retrying a
    /// couple of times quietly turns most of those into normal results.
    func get<T: Decodable>(_ url: URL, as type: T.Type) async throws -> T {
        let delays: [UInt64] = [400_000_000, 1_200_000_000]
        var attempt = 0
        while true {
            do {
                return try await getOnce(url, as: type)
            } catch {
                guard attempt < delays.count, Self.isWorthRetrying(error) else { throw error }
                try await Task.sleep(nanoseconds: delays[attempt])
                attempt += 1
            }
        }
    }

    nonisolated static func isWorthRetrying(_ error: Error) -> Bool {
        switch error as? APIError {
        case .http(let code): return code >= 500 || code == 429
        case .timedOut, .invalidResponse: return true
        default: return false
        }
    }

    private func getOnce<T: Decodable>(_ url: URL, as type: T.Type) async throws -> T {
        guard url.scheme == "https" else { throw APIError.invalidURL }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(from: url)
        } catch {
            throw APIError.map(error)
        }
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            AppLog.network.error("HTTP \(http.statusCode, privacy: .public) for \(url.path, privacy: .public)")
            throw APIError.http(http.statusCode)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decoding
        }
    }
}
