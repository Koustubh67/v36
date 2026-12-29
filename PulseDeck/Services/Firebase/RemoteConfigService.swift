import Foundation
import Observation
import FirebaseRemoteConfig

/// Wraps Firebase Remote Config: in-app defaults, fetch-and-activate at launch, and
/// real-time updates while the app is open.
@MainActor
@Observable
final class RemoteConfigService {
    enum Source: String {
        case defaults = "Built-in defaults"
        case cached = "Cached remote values"
        case remote = "Live from Firebase"
    }

    private(set) var config: AppConfig = .defaults
    private(set) var source: Source = .defaults
    private(set) var lastFetchDate: Date?

    @ObservationIgnored private let remoteConfig: RemoteConfig?
    @ObservationIgnored private var updateListener: ConfigUpdateListenerRegistration?

    init() {
        guard FirebaseBootstrap.isConfigured else {
            remoteConfig = nil
            return
        }
        let instance = RemoteConfig.remoteConfig()
        let settings = RemoteConfigSettings()
        #if DEBUG
        settings.minimumFetchInterval = 0
        #else
        settings.minimumFetchInterval = 3600
        #endif
        settings.fetchTimeout = 5
        instance.configSettings = settings
        instance.setDefaults(AppConfig.defaults.remoteConfigDefaults)
        remoteConfig = instance

        // Values activated on a previous launch are available immediately.
        lastFetchDate = instance.lastFetchTime
        apply(from: instance, source: instance.lastFetchTime == nil ? .defaults : .cached)
    }

    var isAvailable: Bool { remoteConfig != nil }

    /// Fetches and activates the latest template. Failures keep the current values.
    func fetchAndActivate() async {
        guard let remoteConfig else { return }
        do {
            _ = try await remoteConfig.fetchAndActivate()
            lastFetchDate = remoteConfig.lastFetchTime ?? Date()
            apply(from: remoteConfig, source: .remote)
        } catch {
            AppLog.firebase.error("Remote Config fetch failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Listens for template publishes and activates them immediately (real-time Remote Config).
    func startRealtimeUpdates() {
        guard let remoteConfig, updateListener == nil else { return }
        updateListener = remoteConfig.addOnConfigUpdateListener { [weak self] _, error in
            guard error == nil else { return }
            remoteConfig.activate { _, _ in
                Task { @MainActor [weak self] in
                    guard let self, let instance = self.remoteConfig else { return }
                    self.lastFetchDate = Date()
                    self.apply(from: instance, source: .remote)
                }
            }
        }
    }

    func stopRealtimeUpdates() {
        updateListener?.remove()
        updateListener = nil
    }

    private func apply(from instance: RemoteConfig, source: Source) {
        let resolved = AppConfig.resolve(
            string: { key in
                let value: String? = instance.configValue(forKey: key.rawValue).stringValue
                return value
            },
            number: { key in instance.configValue(forKey: key.rawValue).numberValue.doubleValue },
            bool: { key in instance.configValue(forKey: key.rawValue).boolValue }
        )
        if resolved != config { config = resolved }
        self.source = source
    }

    deinit {
        updateListener?.remove()
    }
}
