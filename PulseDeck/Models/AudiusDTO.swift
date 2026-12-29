import Foundation

/// `{ "data": [...] }` envelope used by every Audius list endpoint. Items that fail to
/// decode are dropped instead of failing the whole page.
struct AudiusListResponse<Item: Decodable>: Decodable {
    let data: [Item]

    private enum CodingKeys: String, CodingKey { case data }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let lossy = try container.decodeIfPresent([Lossy<Item>].self, forKey: .data) ?? []
        data = lossy.compactMap(\.value)
    }
}

struct Lossy<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
}

/// Subset of the Audius track object PulseDeck needs.
struct AudiusTrackDTO: Decodable {
    struct Artwork: Decodable {
        let small: String?
        let medium: String?
        let large: String?

        private enum CodingKeys: String, CodingKey {
            case small = "150x150"
            case medium = "480x480"
            case large = "1000x1000"
        }
    }

    struct User: Decodable {
        let name: String
        let handle: String?
    }

    let id: String
    let title: String
    let duration: Double
    let genre: String?
    let bpm: Double?
    let musicalKey: String?
    let playCount: Int?
    let isStreamable: Bool
    let isStreamGated: Bool
    let isAvailable: Bool
    let isDeleted: Bool
    let artwork: Artwork?
    let user: User

    private enum CodingKeys: String, CodingKey {
        case id, title, duration, genre, bpm, artwork, user
        case musicalKey = "musical_key"
        case playCount = "play_count"
        case isStreamable = "is_streamable"
        case isStreamGated = "is_stream_gated"
        case isAvailable = "is_available"
        case isDeleted = "is_delete"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        user = try container.decode(User.self, forKey: .user)
        // Optional metadata is decoded leniently: a wrong type means "unknown", not a failure.
        duration = (try? container.decodeIfPresent(Double.self, forKey: .duration)) ?? 0
        genre = try? container.decodeIfPresent(String.self, forKey: .genre)
        bpm = try? container.decodeIfPresent(Double.self, forKey: .bpm)
        musicalKey = try? container.decodeIfPresent(String.self, forKey: .musicalKey)
        playCount = try? container.decodeIfPresent(Int.self, forKey: .playCount)
        isStreamable = (try? container.decodeIfPresent(Bool.self, forKey: .isStreamable)) ?? true
        isStreamGated = (try? container.decodeIfPresent(Bool.self, forKey: .isStreamGated)) ?? false
        isAvailable = (try? container.decodeIfPresent(Bool.self, forKey: .isAvailable)) ?? true
        isDeleted = (try? container.decodeIfPresent(Bool.self, forKey: .isDeleted)) ?? false
        artwork = try? container.decodeIfPresent(Artwork.self, forKey: .artwork)
    }

    /// Public, free-to-stream and not removed.
    var isPlayable: Bool { isStreamable && !isStreamGated && isAvailable && !isDeleted }

    func toDomain() -> Track {
        let art = artwork?.medium ?? artwork?.small ?? artwork?.large
        return Track(
            id: id,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            artist: user.name,
            artworkURL: art.flatMap { URL(string: $0) }.flatMap { $0.scheme == "https" ? $0 : nil },
            duration: duration,
            bpm: bpm.flatMap { $0 > 0 ? $0 : nil },
            musicalKey: musicalKey,
            genre: genre,
            playCount: playCount,
            source: .audiusStream
        )
    }
}
