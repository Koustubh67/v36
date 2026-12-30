#if DEBUG
import Foundation

/// Debug-only launch hooks for screenshots and smoke tests. This file is compiled out of
/// Release builds entirely.
///
/// Environment variables (pass with `SIMCTL_CHILD_` prefix via `simctl launch`):
/// - `PD_START_TAB` = explore | folders | settings
/// - `PD_DEMO_FOLDERS=1` creates three starter folders if there are none
/// - `PD_DEMO_PADS=1` switches on the tabla loop once Deck A plays
/// - `PD_DEMO_AUTOLOAD=1` loads two trending tracks into Deck A and B
/// - `PD_DEMO_PLAY=1` starts Deck A once it is ready
/// - `PD_DEMO_BLEND=1` presses Play on Deck B a few seconds later (smooth hand-off)
/// - `PD_DEMO_SWAP=1` puts a third song on playing Deck A 5 s after it starts
/// - `PD_DEMO_PREVIEW=1` starts a "listen first" preview of the top trending song
/// - `PD_FOLDER_ROUTE` = mymusic | first opens that screen inside the Folders tab
@MainActor
enum DebugAutomation {
    private static var environment: [String: String] { ProcessInfo.processInfo.environment }

    /// `PD_ONBOARDING_PAGE` = 0…2 opens onboarding on that page.
    static var initialOnboardingPage: Int? {
        environment["PD_ONBOARDING_PAGE"].flatMap(Int.init)
    }

    static var folderRoute: String? { environment["PD_FOLDER_ROUTE"] }

    /// `PD_AUTOFINISH_ONBOARDING` = seconds: finishes onboarding exactly like "Start Mixing".
    static var autoFinishOnboardingAfter: Double? {
        environment["PD_AUTOFINISH_ONBOARDING"].flatMap(Double.init)
    }

    /// `PD_SWITCH_REGION` = india | usa | … switches Explore's country after 6 s, like a tap.
    static var switchRegion: ExploreRegion? {
        environment["PD_SWITCH_REGION"].flatMap(ExploreRegion.init(rawValue:))
    }

    /// `PD_OPEN_PICKER` = a | b opens the "add a song" sheet for that deck.
    static var openPicker: DeckID? {
        environment["PD_OPEN_PICKER"].flatMap { DeckID(rawValue: $0.uppercased()) }
    }

    /// `PD_DEMO_ERASE` = seconds: runs "Delete all my data" once the main screen is up.
    static var eraseAfter: Double? {
        environment["PD_DEMO_ERASE"].flatMap(Double.init)
    }

    static func run(container: AppContainer) async {
        switch environment["PD_START_TAB"] {
        case "explore": container.navigation.selectedTab = .explore
        case "folders": container.navigation.selectedTab = .folders
        case "settings": container.navigation.selectedTab = .settings
        default: break
        }
        if environment["PD_DEMO_FOLDERS"] == "1", container.folders.isAvailable {
            container.folders.start()
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if container.folders.folders.isEmpty {
                for preset in FolderStyle.presets.prefix(3) {
                    _ = container.folders.createFolder(name: preset.name, emoji: preset.emoji, color: preset.color)
                }
            }
        }

        if environment["PD_DEMO_PREVIEW"] == "1",
           let tracks = try? await container.catalog.trending(genre: nil), let first = tracks.first {
            container.preview.toggle(first)
            // `PD_DEMO_PREVIEW_NEXT=1`: tap a second song 8 s later, like switching in Explore.
            if environment["PD_DEMO_PREVIEW_NEXT"] == "1", tracks.count > 1 {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                container.preview.toggle(tracks[1])
            }
        }
        guard environment["PD_DEMO_AUTOLOAD"] == "1" else { return }
        do {
            let tracks = try await container.catalog.trending(genre: environment["PD_DEMO_GENRE"] ?? "House")
            let candidates = tracks.filter { $0.bpm != nil && $0.duration < 420 }
            guard candidates.count >= 2 else { return }
            let mixer = container.mixer
            mixer.load(candidates[0], into: .a)
            mixer.load(candidates[1], into: .b)

            guard environment["PD_DEMO_PLAY"] == "1" else { return }
            try await waitUntil { mixer.deckA.isReady && !mixer.deckA.peaks.isEmpty }
            mixer.deckA.play()
            if let raw = environment["PD_DEMO_PADS"], raw == "1" {
                mixer.toggleLoop(.tablaTheka)
            }
            // Change the song on the playing deck, like picking a new one from Explore.
            if environment["PD_DEMO_SWAP"] == "1", candidates.count >= 3 {
                try await Task.sleep(nanoseconds: 5_000_000_000)
                container.loader.load(candidates[2], into: .a)
            }

            guard environment["PD_DEMO_BLEND"] == "1" else { return }
            try await waitUntil { mixer.deckB.isReady && !mixer.deckB.peaks.isEmpty }
            try await Task.sleep(nanoseconds: 4_000_000_000)
            mixer.playSmoothly(.b)
        } catch {
            AppLog.app.error("Debug autoload failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func waitUntil(timeout: TimeInterval = 90, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            guard Date() < deadline else { return }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
    }
}
#endif
