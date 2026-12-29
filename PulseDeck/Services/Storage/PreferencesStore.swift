import Foundation

@MainActor
protocol PreferencesStoring: AnyObject {
    var hasCompletedOnboarding: Bool { get set }
    var hasSeenMixGuide: Bool { get set }
    var region: ExploreRegion? { get set }
    /// Most recent first, capped at `PreferencesStore.recentLimit`.
    var recentTracks: [Track] { get }
    func recordPlayed(_ track: Track)
    /// Tracks this user reported; hidden from every list on this device.
    var reportedTrackIDs: Set<String> { get }
    func markReported(_ trackID: String)
    func clearReported()
    /// Random, app-scoped identifier used instead of an account. It's not derived from
    /// hardware and resets on reinstall.
    var deviceID: String { get }
    /// Forgets everything stored on this device, including the device ID.
    func eraseAll()
}

@MainActor
final class PreferencesStore: PreferencesStoring {
    static let recentLimit = 30

    private enum Keys {
        static let onboarding = "pd.onboarding.completed.v2"
        static let mixGuide = "pd.guide.seen.v1"
        static let region = "pd.explore.region"
        static let recent = "pd.recent.tracks.v1"
        static let reported = "pd.reported.ids.v1"
        static let deviceID = "pd.device.id"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var hasCompletedOnboarding: Bool {
        get { defaults.bool(forKey: Keys.onboarding) }
        set { defaults.set(newValue, forKey: Keys.onboarding) }
    }

    var hasSeenMixGuide: Bool {
        get { defaults.bool(forKey: Keys.mixGuide) }
        set { defaults.set(newValue, forKey: Keys.mixGuide) }
    }

    var region: ExploreRegion? {
        get { defaults.string(forKey: Keys.region).flatMap(ExploreRegion.init(rawValue:)) }
        set { defaults.set(newValue?.rawValue, forKey: Keys.region) }
    }

    var recentTracks: [Track] {
        guard let data = defaults.data(forKey: Keys.recent),
              let tracks = try? JSONDecoder().decode([Track].self, from: data)
        else { return [] }
        return tracks
    }

    func recordPlayed(_ track: Track) {
        var tracks = recentTracks.filter { $0.id != track.id }
        tracks.insert(track, at: 0)
        if let data = try? JSONEncoder().encode(Array(tracks.prefix(Self.recentLimit))) {
            defaults.set(data, forKey: Keys.recent)
        }
    }

    var reportedTrackIDs: Set<String> {
        Set(defaults.stringArray(forKey: Keys.reported) ?? [])
    }

    func markReported(_ trackID: String) {
        var ids = reportedTrackIDs
        ids.insert(trackID)
        defaults.set(Array(ids).sorted(), forKey: Keys.reported)
    }

    func clearReported() {
        defaults.removeObject(forKey: Keys.reported)
    }

    func eraseAll() {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("pd.") {
            defaults.removeObject(forKey: key)
        }
    }

    var deviceID: String {
        if let existing = defaults.string(forKey: Keys.deviceID), existing.count == 36 {
            return existing
        }
        let fresh = UUID().uuidString // uppercase, matches the database rules pattern
        defaults.set(fresh, forKey: Keys.deviceID)
        return fresh
    }
}
