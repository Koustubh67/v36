import SwiftUI

struct MainTabView: View {
    let container: AppContainer
    @State private var viewModel: MainViewModel
    @State private var decksViewModel: DecksViewModel
    @State private var exploreViewModel: ExploreViewModel
    @State private var foldersViewModel: FoldersViewModel
    @State private var settingsViewModel: SettingsViewModel

    init(container: AppContainer, onDataErased: @escaping () -> Void) {
        self.container = container
        _viewModel = State(initialValue: MainViewModel(
            navigation: container.navigation,
            remoteConfig: container.remoteConfig,
            connection: container.connection
        ))
        _decksViewModel = State(initialValue: DecksViewModel(
            mixer: container.mixer,
            loader: container.loader,
            remoteConfig: container.remoteConfig,
            navigation: container.navigation,
            preferences: container.preferences
        ))
        _exploreViewModel = State(initialValue: Self.makeExplore(container))
        _foldersViewModel = State(initialValue: FoldersViewModel(
            store: container.folders,
            localLibrary: container.localLibrary,
            loader: container.loader,
            navigation: container.navigation
        ))
        _settingsViewModel = State(initialValue: SettingsViewModel(
            data: container.appData,
            localLibrary: container.localLibrary,
            preferences: container.preferences,
            navigation: container.navigation,
            onDataErased: onDataErased
        ))
    }

    var body: some View {
        @Bindable var navigation = viewModel.navigation

        TabView(selection: $navigation.selectedTab) {
            DecksView(
                viewModel: decksViewModel,
                makePicker: { _ in Self.makeExplore(container) },
                makeSave: { SaveToFolderViewModel(content: .currentMix, store: container.folders, loader: container.loader, navigation: container.navigation) },
                maintenanceMessage: viewModel.maintenanceMessage,
                isCloudLive: viewModel.isCloudLive
            )
            .tabItem { Label("Decks", systemImage: "opticaldisc.fill") }
            .tag(MainTab.decks)

            NavigationStack {
                ExploreView(viewModel: exploreViewModel, makeSaveSong: { track in
                    SaveToFolderViewModel(content: .song(track), store: container.folders, loader: container.loader, navigation: container.navigation)
                })
            }
            .tabItem { Label("Explore", systemImage: "sparkle.magnifyingglass") }
            .tag(MainTab.explore)

            FoldersView(viewModel: foldersViewModel)
                .tabItem { Label("Folders", systemImage: "folder.fill") }
                .tag(MainTab.folders)

            SettingsView(viewModel: settingsViewModel)
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(MainTab.settings)
        }
        .tint(Theme.Palette.action)
        .sensoryFeedback(.selection, trigger: navigation.selectedTab)
        .overlay(alignment: .top) {
            if let toast = navigation.toast {
                ToastView(toast: toast)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture { navigation.dismissToast() }
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: navigation.toast)
        .task { container.folders.start() }
    }

    private static func makeExplore(_ container: AppContainer) -> ExploreViewModel {
        ExploreViewModel(
            catalog: container.catalog,
            preferences: container.preferences,
            remoteConfig: container.remoteConfig,
            database: container.database,
            navigation: container.navigation,
            loader: container.loader,
            mixer: container.mixer,
            localLibrary: container.localLibrary
        )
    }
}
