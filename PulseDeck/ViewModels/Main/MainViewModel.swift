import Foundation
import Observation

@MainActor
@Observable
final class MainViewModel {
    let navigation: NavigationState

    @ObservationIgnored private let remoteConfig: RemoteConfigService
    @ObservationIgnored private let connection: ConnectionMonitor

    init(navigation: NavigationState, remoteConfig: RemoteConfigService, connection: ConnectionMonitor) {
        self.navigation = navigation
        self.remoteConfig = remoteConfig
        self.connection = connection
    }

    var isCloudLive: Bool { connection.isConnected }

    var maintenanceMessage: String? {
        let message = remoteConfig.config.maintenanceMessage
        return message.isEmpty ? nil : message
    }
}
