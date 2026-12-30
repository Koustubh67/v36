import Foundation
import Observation

/// Top-level flow: Splash → Company page (when set up) → Onboarding (first launch only) → Main.
/// The main screen is built underneath as soon as the splash is ready, so the splash and
/// onboarding fade away to a fully drawn screen instead of a blank one.
@MainActor
@Observable
final class RootViewModel {
    enum Route: Equatable {
        case splash, company(CompanySite), onboarding, main
    }

    private(set) var route: Route = .splash
    private(set) var isMainMounted = false
    /// Changes after "Delete all my data" so every screen is rebuilt from scratch.
    private(set) var session = UUID()

    @ObservationIgnored private let preferences: PreferencesStoring

    init(preferences: PreferencesStoring) {
        self.preferences = preferences
    }

    func mountMain() {
        isMainMounted = true
    }

    /// - Parameter companySite: the company page to show first, for everyone, if there is one.
    func splashFinished(companySite: CompanySite? = nil) {
        isMainMounted = true
        if let companySite {
            route = .company(companySite)
        } else {
            companyPageFinished()
        }
    }

    func companyPageFinished() {
        route = preferences.hasCompletedOnboarding ? .main : .onboarding
    }

    func onboardingFinished() {
        preferences.hasCompletedOnboarding = true
        route = .main
    }

    /// After all data is erased: fresh screens, starting with the welcome tour.
    func restartFresh() {
        session = UUID()
        route = .onboarding
    }
}
