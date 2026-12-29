import Foundation

/// Where a track's audio comes from. Drives the source badge and export eligibility (PRD §1.1).
enum TrackSource: String, Codable, Hashable, Sendable {
    case audiusStream = "audius_stream"
    case beatPack = "beat_pack"
    case local = "local"

    var badgeTitle: String {
        switch self {
        case .audiusStream: "AUDIUS"
        case .beatPack: "BEAT PACK"
        case .local: "MY MUSIC"
        }
    }

    /// Streamed catalog audio is mixed live but never routed into offline export.
    var isExportEligible: Bool { self != .audiusStream }
}

struct Track: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let title: String
    let artist: String
    let artworkURL: URL?
    let duration: TimeInterval
    let bpm: Double?
    let musicalKey: String?
    let genre: String?
    let playCount: Int?
    let source: TrackSource
}

extension Track {
    /// Compact "126 BPM · A minor" style metadata line.
    var metadataLine: String {
        var parts: [String] = []
        if let bpm, bpm > 0 { parts.append("\(Int(bpm.rounded())) BPM") }
        if let musicalKey, !musicalKey.isEmpty { parts.append(musicalKey) }
        parts.append(duration.clockText)
        return parts.joined(separator: " · ")
    }
}
