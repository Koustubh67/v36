import Foundation
import Observation

/// Bootstraps remote configuration while the splash animates. The splash shows for at
/// least `minimumDuration` and never blocks longer than the Remote Config fetch timeout.
@MainActor
@Observable
final class SplashViewModel {
    private(set) var statusText = "Warming up the decks…"
    private(set) var isFinished = false

    @ObservationIgnored private let remoteConfig: RemoteConfigService
    @ObservationIgnored private let connection: ConnectionMonitor
    @ObservationIgnored private let minimumDuration: UInt64
    @ObservationIgnored private let maximumConfigWait: UInt64

    init(remoteConfig: RemoteConfigService, connection: ConnectionMonitor, minimumDuration: TimeInterval = 1.6, maximumConfigWait: TimeInterval = 2.5) {
        self.remoteConfig = remoteConfig
        self.connection = connection
        self.minimumDuration = UInt64(minimumDuration * 1_000_000_000)
        self.maximumConfigWait = UInt64(maximumConfigWait * 1_000_000_000)
    }

    /// - Parameter onReady: called as soon as settings are in, while the splash is still
    ///   showing, so the next screen can be built underneath before the splash fades.
    func run(onReady: () -> Void = {}) async {
        guard !isFinished else { return }
        let minimumDelay = minimumDuration
        let minimumDisplay = Task { try? await Task.sleep(nanoseconds: minimumDelay) }

        connection.start()
        if remoteConfig.isAvailable {
            // Never hold people on the splash for a slow network: wait briefly, and let the
            // fetch finish (and apply) in the background if it takes longer.
            let config = remoteConfig
            let limit = maximumConfigWait
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await config.fetchAndActivate() }
                group.addTask { try? await Task.sleep(nanoseconds: limit) }
                await group.next()
                group.cancelAll()
            }
            remoteConfig.startRealtimeUpdates()
        }
        statusText = "Ready to mix"
        onReady()
        await minimumDisplay.value
        isFinished = true
    }
}
