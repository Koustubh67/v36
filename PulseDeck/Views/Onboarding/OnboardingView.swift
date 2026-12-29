import SwiftUI

struct OnboardingView: View {
    @State private var viewModel: OnboardingViewModel

    init(viewModel: OnboardingViewModel) {
        #if DEBUG
        if let page = DebugAutomation.initialOnboardingPage { viewModel.currentIndex = page }
        #endif
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        let accent = viewModel.currentPage.accent.color

        ZStack {
            Theme.Palette.canvas.ignoresSafeArea()
            RadialGradient(colors: [accent.opacity(0.16), .clear], center: .top, startRadius: 20, endRadius: 520)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.5), value: viewModel.currentIndex)
            GrainOverlay().ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Text("\(viewModel.currentIndex + 1) / \(viewModel.pages.count)")
                        .font(Theme.Typography.telemetry(13))
                        .foregroundStyle(Theme.Palette.textTertiary)
                    Spacer()
                    if !viewModel.isLastPage {
                        Button("Skip") { viewModel.skip() }
                            .font(Theme.Typography.label(15))
                            .foregroundStyle(Theme.Palette.textSecondary)
                            .frame(minWidth: Theme.Metrics.minTouch, minHeight: Theme.Metrics.minTouch)
                    }
                }
                .frame(height: Theme.Metrics.minTouch)
                .padding(.horizontal, 24)

                TabView(selection: $viewModel.currentIndex) {
                    ForEach(viewModel.pages) { page in
                        OnboardingPageView(page: page)
                            .tag(page.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                PageIndicator(count: viewModel.pages.count, current: viewModel.currentIndex, tint: accent)
                    .padding(.bottom, 24)

                Button {
                    withAnimation(.easeInOut(duration: 0.35)) { viewModel.advance() }
                } label: {
                    HStack(spacing: 8) {
                        Text(viewModel.primaryButtonTitle)
                        Image(systemName: viewModel.isLastPage ? "play.fill" : "arrow.right")
                    }
                }
                .buttonStyle(PrimaryButtonStyle(tint: accent))
                .padding(.horizontal, 24)

                Text(viewModel.isLastPage ? "No account or sign-in needed." : " ")
                    .font(Theme.Typography.label(12))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .frame(height: 36)
            }
        }
    }
}

private struct PageIndicator: View {
    let count: Int
    let current: Int
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index == current ? tint : Color.white.opacity(0.18))
                    .frame(width: index == current ? 26 : 8, height: 8)
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(current + 1) of \(count)")
    }
}
