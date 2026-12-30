import Foundation

/// Runtime configuration served by Firebase Remote Config. Built-in defaults keep the app
/// fully working offline or before the first fetch. Every remote value is validated and
/// clamped, so a bad or tampered config can't redirect traffic or break the UI.
struct AppConfig: Equatable, Sendable {
    enum Key: String, CaseIterable, Sendable {
        case audiusAPIHost = "audius_api_host"
        case audiusAppName = "audius_app_name"
        case trendingTimeRange = "trending_time_range"
        case maxTrackMinutes = "max_track_minutes"
        case smartBlendBeats = "smart_blend_beats"
        case tempoRangePercent = "tempo_range_percent"
        case soundPadsEnabled = "feature_sound_pads"
        case defaultRegion = "default_region"
        case reelMaxSeconds = "reel_max_seconds"
        case blockedTerms = "blocked_terms"
        case blockedTrackIDs = "blocked_track_ids"
        case maintenanceMessage = "maintenance_message"
        case cacheLimitMB = "cache_limit_mb"
        case companyPageEnabled = "company_page_enabled"
    }

    var audiusAPIHost: URL
    var audiusAppName: String
    var trendingTimeRange: String
    var maxTrackMinutes: Int
    var smartBlendBeats: Int
    var tempoRangePercent: Double
    var soundPadsEnabled: Bool
    var defaultRegion: ExploreRegion
    var reelMaxSeconds: Int
    /// Lower-cased words/names; any track whose title or artist contains one is hidden.
    var blockedTerms: [String]
    var blockedTrackIDs: Set<String>
    var maintenanceMessage: String
    var cacheLimitMB: Int
    /// Promotion page switch, set in Remote Config. Off until Firebase says otherwise.
    /// The page's address is described in `CompanySite`.
    var companyPageEnabled: Bool

    static let defaults = AppConfig(
        audiusAPIHost: URL(string: "https://api.audius.co")!,
        audiusAppName: "Fortegra",
        trendingTimeRange: "week",
        maxTrackMinutes: 12,
        smartBlendBeats: 16,
        tempoRangePercent: 8,
        soundPadsEnabled: true,
        defaultRegion: .global,
        reelMaxSeconds: 210,
        blockedTerms: [],
        blockedTrackIDs: [],
        maintenanceMessage: "",
        cacheLimitMB: 400,
        companyPageEnabled: false
    )

    /// Audius rejects "year" (HTTP 400), so it isn't offered.
    static let allowedTimeRanges = ["week", "month", "allTime"]
    static let allowedBlendBeats = [8, 16, 32]

    /// Values registered with Remote Config as in-app defaults.
    var remoteConfigDefaults: [String: NSObject] {
        [
            Key.audiusAPIHost.rawValue: audiusAPIHost.absoluteString as NSString,
            Key.audiusAppName.rawValue: audiusAppName as NSString,
            Key.trendingTimeRange.rawValue: trendingTimeRange as NSString,
            Key.maxTrackMinutes.rawValue: NSNumber(value: maxTrackMinutes),
            Key.smartBlendBeats.rawValue: NSNumber(value: smartBlendBeats),
            Key.tempoRangePercent.rawValue: NSNumber(value: tempoRangePercent),
            Key.soundPadsEnabled.rawValue: NSNumber(value: soundPadsEnabled),
            Key.defaultRegion.rawValue: defaultRegion.rawValue as NSString,
            Key.reelMaxSeconds.rawValue: NSNumber(value: reelMaxSeconds),
            Key.blockedTerms.rawValue: blockedTerms.joined(separator: ",") as NSString,
            Key.blockedTrackIDs.rawValue: blockedTrackIDs.sorted().joined(separator: ",") as NSString,
            Key.maintenanceMessage.rawValue: maintenanceMessage as NSString,
            Key.cacheLimitMB.rawValue: NSNumber(value: cacheLimitMB),
            Key.companyPageEnabled.rawValue: NSNumber(value: companyPageEnabled),
        ]
    }

    /// Builds a config from raw provider values, falling back to defaults per key.
    static func resolve(
        string: (Key) -> String?,
        number: (Key) -> Double?,
        bool: (Key) -> Bool?
    ) -> AppConfig {
        var config = AppConfig.defaults
        if let host = string(.audiusAPIHost).flatMap(sanitizedHost) { config.audiusAPIHost = host }
        if let name = string(.audiusAppName).flatMap(sanitizedAppName) { config.audiusAppName = name }
        if let range = string(.trendingTimeRange), allowedTimeRanges.contains(range) { config.trendingTimeRange = range }
        if let minutes = number(.maxTrackMinutes) { config.maxTrackMinutes = Int(min(max(minutes, 2), 90)) }
        if let beats = number(.smartBlendBeats).map({ Int($0) }), allowedBlendBeats.contains(beats) { config.smartBlendBeats = beats }
        if let range = number(.tempoRangePercent) { config.tempoRangePercent = min(max(range, 4), 50) }
        if let enabled = bool(.soundPadsEnabled) { config.soundPadsEnabled = enabled }
        if let raw = string(.defaultRegion), let region = ExploreRegion(rawValue: raw) { config.defaultRegion = region }
        if let seconds = number(.reelMaxSeconds) { config.reelMaxSeconds = Int(min(max(seconds, 60), 300)) }
        if let terms = string(.blockedTerms) { config.blockedTerms = sanitizedList(terms, minLength: 3) }
        if let ids = string(.blockedTrackIDs) { config.blockedTrackIDs = Set(sanitizedList(ids, minLength: 1, lowercase: false)) }
        if let message = string(.maintenanceMessage) {
            config.maintenanceMessage = String(message.trimmingCharacters(in: .whitespacesAndNewlines).prefix(140))
        }
        if let megabytes = number(.cacheLimitMB) { config.cacheLimitMB = Int(min(max(megabytes, 100), 2000)) }
        if let enabled = bool(.companyPageEnabled) { config.companyPageEnabled = enabled }
        return config
    }

    /// True if a track must be hidden (rights complaint, reported upload, …).
    func isBlocked(_ track: Track) -> Bool {
        if blockedTrackIDs.contains(track.id) { return true }
        guard !blockedTerms.isEmpty else { return false }
        let haystack = "\(track.title) \(track.artist)".lowercased()
        return blockedTerms.contains { haystack.contains($0) }
    }

    /// Accepts only `https://audius.co` or `https://*.audius.co`.
    static func sanitizedHost(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme == "https", let host = url.host?.lowercased(),
              host == "audius.co" || host.hasSuffix(".audius.co"),
              url.user == nil, url.password == nil
        else { return nil }
        return url
    }

    /// 1–40 characters of letters, digits, `-` or `_`.
    static func sanitizedAppName(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
        guard (1...40).contains(trimmed.count),
              trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) })
        else { return nil }
        return trimmed
    }

    /// Comma/newline separated list → trimmed, de-duplicated entries (max 500, 60 chars each).
    static func sanitizedList(_ raw: String, minLength: Int, lowercase: Bool = true) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for piece in raw.split(whereSeparator: { $0 == "," || $0 == "\n" }) {
            var entry = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            if lowercase { entry = entry.lowercased() }
            guard entry.count >= minLength, entry.count <= 60, seen.insert(entry).inserted else { continue }
            result.append(entry)
            if result.count == 500 { break }
        }
        return result
    }
}
