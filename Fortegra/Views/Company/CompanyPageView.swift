import SwiftUI
import WebKit

/// The company's website with browsing controls.
struct CompanyPageView: View {
    @State var viewModel: CompanyPageViewModel
    @Environment(\.openURL) private var openURL

    init(viewModel: CompanyPageViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    init(onClose: @escaping () -> Void) {
        _viewModel = State(initialValue: CompanyPageViewModel(onClose: onClose))
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                WebCanvas(webView: viewModel.webView)
                    .opacity(viewModel.hasShownPage ? 1 : 0)
                if viewModel.hasFailed {
                    Text("Couldn't open the page. Check your connection, then tap Reload.")
                        .font(Theme.Typography.body(16))
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(32)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            controls
        }
        .background(Theme.Palette.canvas.ignoresSafeArea())
        .task { viewModel.start() }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            key("chevron.left", "Back", enabled: viewModel.canGoBack, action: viewModel.back)
            key("chevron.right", "Forward", enabled: viewModel.canGoForward, action: viewModel.forward)
            key("house", "Home", action: viewModel.home)
            key("arrow.clockwise", "Reload", enabled: !viewModel.isLoading, action: viewModel.reload)
        }
        .padding(.horizontal, Theme.Metrics.gutter)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(Theme.Palette.surface.ignoresSafeArea(edges: .bottom))
    }

    private func key(_ symbol: String, _ name: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .foregroundStyle(enabled ? Theme.Palette.textPrimary : Theme.Palette.textTertiary)
                .frame(maxWidth: .infinity, minHeight: Theme.Metrics.minTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(name)
    }
}

private struct WebCanvas: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}