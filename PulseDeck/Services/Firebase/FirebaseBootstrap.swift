import Foundation
import FirebaseCore
import FirebaseAppCheck
import FirebaseDatabase

/// Configures Firebase once at launch. PulseDeck has no sign-in: Realtime Database access
/// is protected by the validation rules in `firebase/database.rules.json` plus App Check.
enum FirebaseBootstrap {
    private(set) static var isConfigured = false

    @MainActor
    static func configure() {
        guard !isConfigured else { return }

        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
              let options = FirebaseOptions(contentsOfFile: path)
        else {
            // The plist is git-ignored. Without it the app still runs on built-in defaults.
            AppLog.firebase.error("GoogleService-Info.plist missing — running with local defaults only.")
            return
        }

        #if DEBUG
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        AppCheck.setAppCheckProviderFactory(DeviceCheckProviderFactory())
        // Keep Firebase's own logging quiet in production builds.
        FirebaseConfiguration.shared.setLoggerLevel(.error)
        #endif

        FirebaseApp.configure(options: options)
        // Must be set before the first database reference is created.
        Database.database().isPersistenceEnabled = true
        isConfigured = true
    }
}
