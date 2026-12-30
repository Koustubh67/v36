import SwiftUI

struct RootView: View {
    let container: AppContainer
    @State private var viewModel: RootViewModel
    @State private var siteLookup: Task<CompanySite?, Never>?

    init(container: AppContainer) {
        self.container = container
        _viewModel = State(initialValue: RootViewModel(preferences: container.preferences))
    }

    var body: some View {
        ZStack {
            Theme.Palette.canvas.ignoresSafeArea()

            if viewModel.isMainMounted {
                MainTabView(
                    container: container,
                    onDataErased: { [viewModel] in viewModel.restartFresh() }
                )
                .id(viewModel.session)
                .allowsHitTesting(viewModel.route == .main)
                .accessibilityHidden(viewModel.route != .main)
            }

            if viewModel.route == .onboarding {
                OnboardingView(viewModel: OnboardingViewModel(onFinish: { [viewModel] in viewModel.onboardingFinished() }))
                    .id(viewModel.session)
                    .transition(.opacity)
                    .zIndex(1)
            }

            if case .company(let site) = viewModel.route {
                CompanyPageView(viewModel: CompanyPageViewModel(site: site, onClose: { [viewModel] in viewModel.companyPageFinished() }))
                    // Opaque at once, so nothing underneath shows while the splash fades.
                    .transition(.asymmetric(insertion: .identity, removal: .opacity))
                    .zIndex(1)
            }

            if viewModel.route == .splash {
                SplashView(
                    viewModel: SplashViewModel(remoteConfig: container.remoteConfig, connection: container.connection),
                    onReady: { viewModel.mountMain() },
                    onFinished: {
                        Task {
                            let resolvedSite: CompanySite?
                            if container.remoteConfig.config.companyPageEnabled {
                                resolvedSite = await siteLookup?.value ?? CompanyPageViewModel.defaultSite()
                            } else {
                                resolvedSite = nil
                            }
                            viewModel.splashFinished(companySite: resolvedSite)
                        }
                    }
                )
                .onAppear {
                    // Looked up while the splash animates; it gives up by itself after a few seconds.
                    if siteLookup == nil {
                        siteLookup = Task {
                            await container.database.companySite() ?? CompanyPageViewModel.defaultSite()
                        }
                    }
                }
                .transition(.opacity)
                .zIndex(2)
            }
        }
        .animation(.easeInOut(duration: 0.45), value: viewModel.route)
        .preferredColorScheme(.dark)
        #if DEBUG
        .task(id: viewModel.route) {
            if viewModel.route == .main {
                await DebugAutomation.run(container: container)
                if let delay = DebugAutomation.eraseAfter, ProcessInfo.processInfo.environment["PD_ERASED_ONCE"] == nil {
                    setenv("PD_ERASED_ONCE", "1", 1)
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    await container.appData.eraseEverything()
                    viewModel.restartFresh()
                }
            }
            if viewModel.route == .onboarding, let delay = DebugAutomation.autoFinishOnboardingAfter {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                viewModel.onboardingFinished()
            }
        }
        #endif
    }
}