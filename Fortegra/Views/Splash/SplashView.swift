import SwiftUI

struct SplashView: View {
    @State private var viewModel: SplashViewModel
    let onReady: () -> Void
    let onFinished: () -> Void
    @State private var appeared = false

    init(viewModel: SplashViewModel, onReady: @escaping () -> Void = {}, onFinished: @escaping () -> Void) {
        _viewModel = State(initialValue: viewModel)
        self.onReady = onReady
        self.onFinished = onFinished
    }

    var body: some View {
        ZStack {
            Theme.Palette.canvas.ignoresSafeArea()
            RadialGradient(
                colors: [Theme.Palette.rani.opacity(0.18), Theme.Palette.deckB.opacity(0.05), .clear],
                center: .center, startRadius: 10, endRadius: 380
            )
            .ignoresSafeArea()
            .opacity(appeared ? 1 : 0)
            GrainOverlay().ignoresSafeArea()

            // The logo starts exactly where the launch screen shows it (same size, centre of
            // the full screen) and moves up, so the icon never disappears between the two.
            ZStack {
                FortegraLogo(size: 116, isAnimating: true)
                    .offset(y: appeared ? -46 : 0)
                VStack(spacing: 6) {
                    Text("Fortegra")
                        .font(Theme.Typography.display(36))
                        .tracking(-0.6)
                        .foregroundStyle(Theme.Palette.textPrimary)
                    Text("Your pocket DJ booth")
                        .font(Theme.Typography.body(16))
                        .foregroundStyle(Theme.Palette.textSecondary)
                }
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 72 : 82)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()

            VStack {
                Spacer()
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Theme.Palette.textSecondary)
                    Text(viewModel.statusText)
                        .font(Theme.Typography.label(13))
                        .foregroundStyle(Theme.Palette.textTertiary)
                        .contentTransition(.opacity)
                }
                .padding(.bottom, 48)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Fortegra. \(viewModel.statusText)")
        .task {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.75)) { appeared = true }
            await viewModel.run(onReady: onReady)
            onFinished()
        }
    }
}
