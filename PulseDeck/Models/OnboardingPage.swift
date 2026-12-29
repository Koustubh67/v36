import Foundation

struct OnboardingPage: Identifiable, Hashable, Sendable {
    enum Hero: Hashable, Sendable { case decks, pads, folders }
    enum Accent: Hashable, Sendable { case deckA, marigold, rani }

    let id: Int
    let eyebrow: String
    let title: String
    let message: String
    let highlights: [String]
    let hero: Hero
    let accent: Accent

    static let all: [OnboardingPage] = [
        OnboardingPage(
            id: 0,
            eyebrow: "TWO DECKS",
            title: "Two songs.\nOne mix.",
            message: "Put a song on each record, press play, and slide the crossfader between them. Touch a record to hold it and turn it to scratch — just like a real DJ.",
            highlights: ["Records you can really scratch", "One-tap Sync matches the beat", "Listen to any song before you mix"],
            hero: .decks,
            accent: .deckA
        ),
        OnboardingPage(
            id: 1,
            eyebrow: "SOUND PADS",
            title: "Add desi\nflavour.",
            message: "Tap tabla, dhol, air horn and drum pads on the beat, or switch on a tabla theka or bhangra loop that follows the song's tempo.",
            highlights: ["Tabla, dhol, ghungroo & more", "Loops that lock to the beat", "Made in-app, free to use"],
            hero: .pads,
            accent: .marigold
        ),
        OnboardingPage(
            id: 2,
            eyebrow: "YOUR FOLDERS",
            title: "Save every\nvibe.",
            message: "Keep your mixes and favourite songs in folders like Party, Love or Workout, and open them on any day to pick up where you left off.",
            highlights: ["Party 🎉 Love ❤️ Workout 💪", "Import songs you own", "No sign-up — just mix"],
            hero: .folders,
            accent: .rani
        ),
    ]
}
