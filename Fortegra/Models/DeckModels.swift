import Foundation

enum DeckID: String, CaseIterable, Identifiable, Codable, Sendable {
    case a = "A"
    case b = "B"

    var id: String { rawValue }
    var title: String { "Deck \(rawValue)" }
    var other: DeckID { self == .a ? .b : .a }
}

enum DeckLoadState: Equatable, Sendable {
    case empty
    case downloading(Double)
    case preparing
    case ready
    case failed(String)

    var isLoading: Bool {
        switch self {
        case .downloading, .preparing: true
        default: false
        }
    }

    var statusText: String? {
        switch self {
        case .empty: "Empty deck"
        case .downloading(let progress): "Buffering \(Int(progress * 100))%"
        case .preparing: "Preparing…"
        case .ready: nil
        case .failed(let message): message
        }
    }
}

enum MainTab: Hashable, Sendable {
    case decks, explore, folders, settings
}

