import SwiftUI

@main
struct PulseDeckApp: App {
    private let container: AppContainer

    init() {
        // Firebase must be configured before any service touches it.
        FirebaseBootstrap.configure()
        AppearanceConfigurator.apply()
        container = AppContainer()
    }

    var body: some Scene {
        WindowGroup {
            RootView(container: container)
        }
    }
}
