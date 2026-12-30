import Foundation

/// Composition root: builds every service once and hands them to view models.
@MainActor
final class AppContainer {
    let preferences: PreferencesStoring
    let remoteConfig: RemoteConfigService
    let database: RealtimeDatabaseService
    let connection: ConnectionMonitor
    let catalog: MusicCatalogProviding
    let trackCache: TrackCache
    let localLibrary: LocalMusicLibrary
    let folders: FolderStore
    let mixer: MixerEngine
    let navigation: NavigationState
    let preview: PreviewPlayer
    let loader: DeckLoader
    let appData: AppDataService

    init() {
        AudioSessionManager.configure()

        let preferences = PreferencesStore()
        let remoteConfig = RemoteConfigService()
        let database = RealtimeDatabaseService()
        let cache = TrackCache()
        let localLibrary = LocalMusicLibrary()
        let configProvider: () -> AppConfig = { [weak remoteConfig] in remoteConfig?.config ?? .defaults }
        let catalog = AudiusAPI(http: .makeDefault(), configProvider: configProvider)
        let repository = TrackRepository(catalog: catalog, cache: cache, localLibrary: localLibrary, configProvider: configProvider)

        self.preferences = preferences
        self.remoteConfig = remoteConfig
        self.database = database
        self.connection = ConnectionMonitor(database: database)
        self.catalog = catalog
        self.trackCache = cache
        self.localLibrary = localLibrary
        let folders = FolderStore(database: database, deviceID: preferences.deviceID)
        self.folders = folders
        let mixer = MixerEngine(resolver: repository)
        let navigation = NavigationState()
        let preview = PreviewPlayer(catalog: catalog, localLibrary: localLibrary, mixer: mixer)
        self.mixer = mixer
        self.navigation = navigation
        self.preview = preview
        self.loader = DeckLoader(mixer: mixer, preferences: preferences, navigation: navigation, preview: preview)
        self.appData = AppDataService(
            mixer: mixer,
            preview: preview,
            folders: folders,
            localLibrary: localLibrary,
            cache: cache,
            preferences: preferences,
            navigation: navigation
        )
    }
}
