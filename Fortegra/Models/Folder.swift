import Foundation

/// A user folder such as "Party 🎉" or "Love ❤️". Stored under the anonymous device ID.
struct MixFolder: Identifiable, Codable, Hashable, Sendable {
    var id: String = ""
    var name: String
    var emoji: String
    /// Index into `FolderStyle.palette`.
    var color: Int
    /// Milliseconds since 1970 (server timestamp).
    var createdAt: Double = 0

    private enum CodingKeys: String, CodingKey { case name, emoji, color, createdAt }

    static let nameLimit = 30
}

/// Something saved into a folder: a two-deck mix, or a single song.
struct FolderItem: Identifiable, Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case mix, song }

    var id: String = ""
    var folderId: String
    var kind: Kind
    var title: String
    var trackA: Track
    var trackB: Track?
    var positionA: Double = 0
    var positionB: Double?
    var tempoA: Double?
    var tempoB: Double?
    var crossfader: Double?
    var createdAt: Double = 0

    private enum CodingKeys: String, CodingKey {
        case folderId, kind, title, trackA, trackB, positionA, positionB, tempoA, tempoB, crossfader, createdAt
    }

    static let titleLimit = 80

    var subtitle: String {
        switch kind {
        case .mix:
            let other = trackB.map { " × \($0.title)" } ?? ""
            return "\(trackA.title)\(other)"
        case .song:
            return trackA.artist
        }
    }
}

/// Visual identity choices offered when creating a folder.
enum FolderStyle {
    static let palette: [UInt32] = [0xD71920, 0xFF7A1A, 0xFFE88A, 0xFFC928, 0xD99A00, 0xD6B88B]

    struct Preset: Identifiable, Hashable {
        let name: String
        let emoji: String
        let color: Int
        var id: String { name }
    }

    /// One-tap starters for beginners.
    static let presets: [Preset] = [
        Preset(name: "Party", emoji: "🎉", color: 0),
        Preset(name: "Love", emoji: "❤️", color: 0),
        Preset(name: "Workout", emoji: "💪", color: 1),
        Preset(name: "Chill", emoji: "🌙", color: 2),
        Preset(name: "Wedding", emoji: "💍", color: 3),
        Preset(name: "Road Trip", emoji: "🚗", color: 4),
    ]

    static let emojis = ["🎉", "❤️", "💪", "🌙", "💍", "🚗", "🔥", "🪔", "🎧", "🕺", "💃", "🌈", "☕️", "🏖️", "🎂", "✨"]

    static func clampedColor(_ index: Int) -> Int { min(max(index, 0), palette.count - 1) }
}
