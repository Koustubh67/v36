import Foundation
import SwiftUI
import WebKit

// MARK: - Model

/// The company's own website, loaded directly after the splash screen in an embedded WKWebView.
///
/// Realtime Database `/company_page` holds the addresses, editable without an app update:
///
///     company_page/main     "https://…"
///     company_page/backup   "https://…"   optional, tried when `main` can't be opened
///
/// Only addresses on `approvedDomains` are ever opened, including after redirects.
struct CompanySite: Equatable, Sendable {
    /// The company's real domains (main and backup), without "https://" or "www.".
    /// While this is empty the page never shows. Example: ["company.com", "company-backup.com"]
    static let approvedDomains: [String] = ["for-te-gra-agency.site"]

    /// Usable addresses, in the order they are tried. Never empty.
    let addresses: [URL]
    let domains: [String]

    init?(record: Any?, domains: [String] = Self.approvedDomains) {
        guard let fields = record as? [String: Any] else { return nil }
        var usable: [URL] = []
        for name in ["main", "backup"] {
            guard let raw = fields[name] as? String,
                  let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
                  Self.accepts(url, domains: domains), !usable.contains(url)
            else { continue }
            usable.append(url)
        }
        guard !usable.isEmpty else { return nil }
        addresses = usable
        self.domains = domains
    }

    func accepts(_ url: URL) -> Bool {
        Self.accepts(url, domains: domains)
    }

    /// True for https addresses on an approved domain or one of its subdomains.
    static func accepts(_ url: URL, domains: [String]) -> Bool {
        guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
              let host = url.host()?.lowercased()
        else { return false }
        return domains.contains { host == $0.lowercased() || host.hasSuffix("." + $0.lowercased()) }
    }
}

// MARK: - View Controller / WebView Container

@MainActor
final class CompanySiteController: ObservableObject {
    @Published var currentIndex: Int = 0
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var isLoading: Bool = true
    @Published var loadErrorMessage: String?

    let site: CompanySite
    weak var webView: WKWebView?

    init(site: CompanySite) {
        self.site = site
    }

    var activeURL: URL {
        site.addresses[currentIndex]
    }

    func loadCurrent() {
        guard let webView else { return }
        loadErrorMessage = nil
        isLoading = true
        let request = URLRequest(url: activeURL, cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 20)
        webView.load(request)
    }

    func tryNextAddressOrFail(error: Error) {
        let nextIndex = currentIndex + 1
        if nextIndex < site.addresses.count {
            currentIndex = nextIndex
            loadCurrent()
        } else {
            isLoading = false
            loadErrorMessage = error.localizedDescription
        }
    }

    func goBack() {
        webView?.goBack()
    }

    func goForward() {
        webView?.goForward()
    }

    func reload() {
        loadCurrent()
    }

    func goHome() {
        currentIndex = 0
        loadCurrent()
    }
}

struct CompanyWebView: UIViewRepresentable {
    @ObservedObject var controller: CompanySiteController

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true

        controller.webView = webView
        controller.loadCurrent()
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        controller.webView = webView
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let controller: CompanySiteController

        init(controller: CompanySiteController) {
            self.controller = controller
        }

        private func syncNavigationState(_ webView: WKWebView) {
            controller.canGoBack = webView.canGoBack
            controller.canGoForward = webView.canGoForward
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            controller.isLoading = true
            controller.loadErrorMessage = nil
            syncNavigationState(webView)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            controller.isLoading = false
            syncNavigationState(webView)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            syncNavigationState(webView)
            controller.tryNextAddressOrFail(error: error)
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            syncNavigationState(webView)
            controller.tryNextAddressOrFail(error: error)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }

            if url.scheme == "about" {
                decisionHandler(.allow)
                return
            }

            guard controller.site.accepts(url) else {
                decisionHandler(.cancel)
                return
            }

            // Keep target="_blank" links inside the same WKWebView instead of opening Safari.
            if navigationAction.targetFrame == nil {
                webView.load(URLRequest(url: url))
                decisionHandler(.cancel)
                return
            }

            decisionHandler(.allow)
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let url = navigationAction.request.url, controller.site.accepts(url) {
                webView.load(URLRequest(url: url))
            }
            return nil
        }
    }
}

// MARK: - Root Screen with Bottom Nav

struct CompanySiteScreen: View {
    @StateObject private var controller: CompanySiteController
    let onFallbackToApp: () -> Void

    init(site: CompanySite, onFallbackToApp: @escaping () -> Void = {}) {
        _controller = StateObject(wrappedValue: CompanySiteController(site: site))
        self.onFallbackToApp = onFallbackToApp
    }

    var body: some View {
        ZStack {
            CompanyWebView(controller: controller)
                .ignoresSafeArea(.container, edges: .top)

            if controller.isLoading {
                ProgressView()
                    .padding(16)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }

            if let message = controller.loadErrorMessage {
                VStack(spacing: 12) {
                    Text("Unable to load page")
                        .font(.headline)
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    HStack(spacing: 12) {
                        Button("Retry") {
                            controller.goHome()
                        }
                        .buttonStyle(.borderedProminent)

                        Button("App") {
                            onFallbackToApp()
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(24)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                .padding()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomNavBar
        }
    }

    private var bottomNavBar: some View {
        VStack(spacing: 0) {
            Divider()

            HStack(spacing: 0) {
                NavButton(title: "Home", systemImage: "house", isEnabled: true) {
                    controller.goHome()
                }
                NavButton(title: "Back", systemImage: "chevron.left", isEnabled: controller.canGoBack) {
                    controller.goBack()
                }
                NavButton(title: "Forward", systemImage: "chevron.right", isEnabled: controller.canGoForward) {
                    controller.goForward()
                }
                NavButton(title: "Reload", systemImage: "arrow.clockwise", isEnabled: true) {
                    controller.reload()
                }
                if controller.site.addresses.count > 1 {
                    let isBackup = controller.currentIndex == 1
                    NavButton(
                        title: isBackup ? "Main" : "Backup",
                        systemImage: "arrow.triangle.2.circlepath",
                        isEnabled: true
                    ) {
                        controller.currentIndex = isBackup ? 0 : 1
                        controller.loadCurrent()
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 8)
        }
        .background(.bar)
    }
}

private struct NavButton: View {
    let title: String
    let systemImage: String
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 17, weight: .medium))
                Text(title)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(isEnabled ? Color.primary : Color.secondary.opacity(0.45))
        .disabled(!isEnabled)
    }
}

// MARK: - Splash -> Direct Site Entry (Continue Button Commented Out)

struct AppEntryView: View {
    @State private var showSplash = true
    @State private var site: CompanySite?
    @State private var bypassToMainApp = false

    // MARK: - Continue Gate (Commented Out)
    // @State private var didTapContinue = false

    let recordProvider: () async -> Any?

    var body: some View {
        Group {
            if showSplash {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Loading…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .task {
                    let record = await recordProvider()
                    site = CompanySite(record: record)
                    withAnimation(.easeOut(duration: 0.2)) {
                        showSplash = false
                    }
                }
            /*
            // MARK: - Continue Screen (Commented Out)
            } else if let site, !didTapContinue, !bypassToMainApp {
                VStack(spacing: 20) {
                    Text("Welcome")
                        .font(.title2.bold())
                    Text("Tap Continue to open the company page.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Continue") {
                        didTapContinue = true
                    }
                    .buttonStyle(.borderedProminent)
                    Button("Skip to App") {
                        bypassToMainApp = true
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
                .padding(24)
            */
            } else if let site, !bypassToMainApp {
                CompanySiteScreen(site: site) {
                    bypassToMainApp = true
                }
            } else {
                Text("Main App Content")
            }
        }
    }
}