import Foundation

/// Country filter on Explore. Audius has no per-country charts, so each country maps to
/// the scenes people there actually search for.
enum ExploreRegion: String, CaseIterable, Identifiable, Sendable {
    case global, india, pakistan, usa, uk, korea, japan, latin, brazil, africa, arabic

    var id: String { rawValue }

    var flag: String {
        switch self {
        case .global: "🌍"
        case .india: "🇮🇳"
        case .pakistan: "🇵🇰"
        case .usa: "🇺🇸"
        case .uk: "🇬🇧"
        case .korea: "🇰🇷"
        case .japan: "🇯🇵"
        case .latin: "🇲🇽"
        case .brazil: "🇧🇷"
        case .africa: "🇳🇬"
        case .arabic: "🇦🇪"
        }
    }

    var title: String {
        switch self {
        case .global: "Global"
        case .india: "India"
        case .pakistan: "Pakistan"
        case .usa: "USA"
        case .uk: "UK"
        case .korea: "Korea"
        case .japan: "Japan"
        case .latin: "Latin America"
        case .brazil: "Brazil"
        case .africa: "Africa"
        case .arabic: "Middle East"
        }
    }

    /// Scene chips shown for this country. Film and Punjabi scenes always come last.
    var scenes: [ExploreScene] {
        switch self {
        case .global: [.edm, .hipHop, .house, .lofi, .afro, .latin, .kpop, .hollywood, .punjabi, .bollywood]
        case .india: [.desiHipHop, .hindiLofi, .garba, .edm, .punjabi, .bollywood]
        case .pakistan: [.studioSessions, .desiHipHop, .qawwali, .punjabi, .bollywood]
        case .usa: [.hipHop, .pop, .edm, .rnb, .country, .hollywood]
        case .uk: [.ukGarage, .drill, .dnb, .house, .pop]
        case .korea: [.kpop, .khiphop, .pop]
        case .japan: [.jpop, .cityPop, .anime, .lofi]
        case .latin: [.latin, .reggaeton, .cumbia, .pop]
        case .brazil: [.funkBR, .bossa, .latin]
        case .africa: [.afro, .amapiano, .dancehall]
        case .arabic: [.arabic, .khaleeji, .edm]
        }
    }

    /// Searches merged for the country's "Top" shelf.
    var topQueries: [String] {
        switch self {
        case .global: []
        default: Array(scenes.prefix(3).map(\.query))
        }
    }
}

/// A style/industry filter ("Bollywood", "Hollywood", "K-Pop"…). Either an Audius genre
/// (exact) or a search query (broad).
enum ExploreScene: String, CaseIterable, Identifiable, Sendable {
    case bollywood, hollywood, punjabi, desiHipHop, hindiLofi, garba, studioSessions, qawwali
    case edm, house, hipHop, pop, rnb, country, lofi
    case ukGarage, drill, dnb
    case kpop, khiphop, jpop, cityPop, anime
    case latin, reggaeton, cumbia, funkBR, bossa
    case afro, amapiano, dancehall, arabic, khaleeji

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bollywood: "Bollywood"
        case .hollywood: "Hollywood"
        case .punjabi: "Punjabi"
        case .desiHipHop: "Desi Hip-Hop"
        case .hindiLofi: "Hindi Lo-Fi"
        case .garba: "Garba"
        case .studioSessions: "Studio Sessions"
        case .qawwali: "Qawwali"
        case .edm: "EDM"
        case .house: "House"
        case .hipHop: "Hip-Hop"
        case .pop: "Pop"
        case .rnb: "R&B"
        case .country: "Country"
        case .lofi: "Lo-Fi"
        case .ukGarage: "UK Garage"
        case .drill: "Drill"
        case .dnb: "Drum & Bass"
        case .kpop: "K-Pop"
        case .khiphop: "K-Hip-Hop"
        case .jpop: "J-Pop"
        case .cityPop: "City Pop"
        case .anime: "Anime"
        case .latin: "Latin"
        case .reggaeton: "Reggaeton"
        case .cumbia: "Cumbia"
        case .funkBR: "Funk Brasil"
        case .bossa: "Bossa Nova"
        case .afro: "Afrobeats"
        case .amapiano: "Amapiano"
        case .dancehall: "Dancehall"
        case .arabic: "Arabic Pop"
        case .khaleeji: "Khaleeji"
        }
    }

    /// Exact Audius genre when one exists — more reliable than search.
    var genre: String? {
        switch self {
        case .edm: "Electronic"
        case .house: "House"
        case .hipHop: "Hip-Hop/Rap"
        case .pop: "Pop"
        case .rnb: "R&B/Soul"
        case .country: "Country"
        case .lofi: "Lo-Fi"
        case .dnb: "Drum & Bass"
        case .latin: "Latin"
        case .dancehall: "Dancehall"
        default: nil
        }
    }

    var query: String {
        switch self {
        case .bollywood: "bollywood"
        case .hollywood: "hollywood"
        case .punjabi: "punjabi"
        case .desiHipHop: "desi hip hop"
        case .hindiLofi: "hindi lofi"
        case .garba: "garba"
        case .studioSessions: "pakistani"
        case .qawwali: "qawwali"
        case .edm: "edm"
        case .house: "house"
        case .hipHop: "hip hop"
        case .pop: "pop"
        case .rnb: "rnb"
        case .country: "country"
        case .lofi: "lofi"
        case .ukGarage: "uk garage"
        case .drill: "drill"
        case .dnb: "drum and bass"
        case .kpop: "kpop"
        case .khiphop: "korean hip hop"
        case .jpop: "jpop"
        case .cityPop: "city pop"
        case .anime: "anime"
        case .latin: "latin"
        case .reggaeton: "reggaeton"
        case .cumbia: "cumbia"
        case .funkBR: "funk brasil"
        case .bossa: "bossa nova"
        case .afro: "afrobeats"
        case .amapiano: "amapiano"
        case .dancehall: "dancehall"
        case .arabic: "arabic"
        case .khaleeji: "khaleeji"
        }
    }
}

/// Curated rows on the Explore home.
enum ExploreShelf: String, CaseIterable, Identifiable, Sendable {
    case trending, reelReady, legends, fresh, recent

    var id: String { rawValue }

    var title: String {
        switch self {
        case .trending: "Trending now"
        case .reelReady: "Reel-ready"
        case .legends: "Most played ever"
        case .fresh: "Fresh finds"
        case .recent: "Jump back in"
        }
    }

    var subtitle: String {
        switch self {
        case .trending: "What everyone's playing this week"
        case .reelReady: "Short, catchy and under 3½ minutes"
        case .legends: "All-time biggest tracks on Audius"
        case .fresh: "Rising artists before they blow up"
        case .recent: "Songs you played lately"
        }
    }
}
