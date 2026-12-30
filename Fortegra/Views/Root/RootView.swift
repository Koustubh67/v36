import SwiftUI

struct RootView: View {
    let container: AppContainer
    @State private var viewModel: RootViewModel
    @State private var siteLookup: Task<CompanySite?, Never>?
    /// Created and loaded while the splash is showing.
    @State private var companyPage: CompanyPageViewModel?
    @State private var companyPagePreparation: Task<CompanySite?, Never>?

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

            // Already in place under the splash, so the page is laid out and drawn before it fades.
            if let companyPage, viewModel.route == .splash || isCompanyRoute {
                CompanyPageView(viewModel: companyPage)
                    .allowsHitTesting(isCompanyRoute)
                    .accessibilityHidden(!isCompanyRoute)
                    .transition(.asymmetric(insertion: .identity, removal: .opacity))
                    .zIndex(1)
            }

            if viewModel.route == .splash {
                SplashView(
                    viewModel: SplashViewModel(remoteConfig: container.remoteConfig, connection: container.connection),
                    onReady: {
                        viewModel.mountMain()
                        startCompanyPage()
                    },
                    onFinished: {
                        Task {
                            // Settings may have arrived late, after the splash was ready.
                            startCompanyPage()
                            let site = await companyPagePreparation?.value
                            viewModel.splashFinished(companySite: site)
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

    private var isCompanyRoute: Bool {
        if case .company = viewModel.route { return true }
        return false
    }

    /// Loads the company page behind the splash, once, if it is switched on. The task ends
    /// when the page is ready to be seen.
    private func startCompanyPage() {
        guard companyPagePreparation == nil, container.remoteConfig.config.companyPageEnabled else { return }
        companyPagePreparation = Task {
            let site = await siteLookup?.value ?? CompanyPageViewModel.defaultSite()
            let page = CompanyPageViewModel(site: site, onClose: { [viewModel] in viewModel.companyPageFinished() })
            companyPage = page
            page.start()
            await page.waitUntilReady()
            return site
        }
    }
}
