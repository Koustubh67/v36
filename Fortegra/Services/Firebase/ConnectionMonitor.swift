import Foundation
import Observation

/// Publishes whether the Realtime Database socket is connected (drives the "Live" pill).
@MainActor
@Observable
final class ConnectionMonitor {
    private(set) var isConnected = false

    @ObservationIgnored private let database: RealtimeDatabaseService
    @ObservationIgnored private var observation: DatabaseObservation?

    init(database: RealtimeDatabaseService) {
        self.database = database
    }

    var isAvailable: Bool { database.isAvailable }

    func start() {
        guard observation == nil else { return }
        observation = database.observeConnection { [weak self] connected in
            self?.isConnected = connected
        }
    }

    func stop() {
        observation?.cancel()
        observation = nil
    }
}
