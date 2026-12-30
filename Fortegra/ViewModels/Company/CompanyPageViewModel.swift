import Foundation
import Observation
import WebKit

/// Drives the company page: loads it while the splash is showing, tries each address in
/// turn and keeps browsing on the approved domains.
@MainActor
@Observable
final class CompanyPageViewModel: NSObject {
    nonisolated static let privacyGDPRURL = URL(string: "https://for-te-gra-agency.site/privacy-gdpr/")!

    nonisolated static func defaultSite() -> CompanySite {
        CompanySite(
            record: ["main": privacyGDPRURL.absoluteString],
            domains: CompanySite.approvedDomains
        )!
    }

    private(set) var isLoading = true
    private(set) var hasShownPage = false
    /// No address could be opened, so there is nothing to show yet.
    private(set) var hasFailed = false
    private(set) var canGoBack = false
    private(set) var canGoForward = false
    // MARK: - Safari / Outside Link Handling (Commented Out)
    /// A link on another site that was tapped; the view opens it in Safari.
    // var outsideLink: URL?

    @ObservationIgnored let webView: WKWebView
    @ObservationIgnored private let site: CompanySite
    // MARK: - Continue / Close Callback (Commented Out)
    // @ObservationIgnored private let onClose: () -> Void
    @ObservationIgnored private let patience: Duration
    @ObservationIgnored private var attempt = 0
    @ObservationIgnored private var hasFinishedFirstLoad = false
    @ObservationIgnored private var deadline: Task<Void, Never>?
    // @ObservationIgnored private var isClosed = false
    @ObservationIgnored private var watchers: [NSKeyValueObservation] = []

    init(
        site: CompanySite = CompanyPageViewModel.defaultSite(),
        patience: Duration = .seconds(8),
        // MARK: - Continue / Close Init Param (Commented Out)
        onClose: @escaping () -> Void = {}
    ) {
        self.site = site
        self.patience = patience
        // self.onClose = onClose
        _ = onClose
        let setup = WKWebViewConfiguration()
        setup.allowsInlineMediaPlayback = true
        webView = WKWebView(frame: .zero, configuration: setup)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        watchers = [
            webView.observe(\.canGoBack) { [weak self] _, _ in Task { @MainActor in self?.refreshControls() } },
            webView.observe(\.canGoForward) { [weak self] _, _ in Task { @MainActor in self?.refreshControls() } },
            webView.observe(\.isLoading) { [weak self] _, _ in Task { @MainActor in self?.refreshControls() } },
        ]
    }

    func start() {
        // guard deadline == nil, !hasShownPage, !isClosed else { return }
        guard deadline == nil, !hasShownPage else { return }
        openCurrentAddress()
    }

    /// Returns once the page is drawn, or no address opened. The splash waits for this, so
    /// the page never appears half loaded. A slow page is shown `grace` after it first appears.
    func waitUntilReady(grace: Duration = .seconds(5)) async {
        let clock = ContinuousClock()
        var shownAt: ContinuousClock.Instant?
        while !hasFinishedFirstLoad, !hasFailed, !Task.isCancelled {
            if hasShownPage {
                let since = shownAt ?? clock.now
                shownAt = since
                if clock.now - since >= grace { return }
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    // MARK: - Continue Button Action (Commented Out)
    /// The Continue button, always available.
    /*
    func close() {
        guard !isClosed else { return }
        isClosed = true
        deadline?.cancel()
        webView.stopLoading()
        onClose()
    }
    */

    func back() { webView.goBack() }
    func forward() { webView.goForward() }
    func home() { webView.load(URLRequest(url: site.addresses[attempt])) }
    func reload() { webView.url == nil ? home() : { _ = webView.reload() }() }

    private func openCurrentAddress() {
        deadline?.cancel()
        home()
        let limit = patience
        deadline = Task { [weak self] in
            try? await Task.sleep(for: limit)
            guard !Task.isCancelled else { return }
            self?.addressFailed()
        }
    }

    /// Before anything has been shown: move to the backup, or report that nothing opened.
    func addressFailed() {
        // guard !hasShownPage, !isClosed else { return }
        guard !hasShownPage else { return }
        if attempt + 1 < site.addresses.count {
            attempt += 1
            openCurrentAddress()
        } else {
            // MARK: - Continue / Close Fallback (Commented Out)
            // close()
            isLoading = false
            hasFailed = true
        }
    }

    private func pageAppeared() {
        hasShownPage = true
        hasFailed = false
        deadline?.cancel()
    }

    private func refreshControls() {
        isLoading = webView.isLoading
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }
}

extension CompanyPageViewModel: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        // Embedded frames (maps, videos) belong to the page that contains them.
        if let frame = action.targetFrame, !frame.isMainFrame { return .allow }
        if site.accepts(url) {
            if action.targetFrame == nil {
                webView.load(action.request)
                return .cancel
            }
            return .allow
        }
        // MARK: - Safari / Outside Link Handling (Commented Out)
        /*
        if action.navigationType == .linkActivated {
            if ["https", "http", "mailto", "tel"].contains(url.scheme?.lowercased() ?? "") { outsideLink = url }
        } else {
            // The site tried to send the page to a domain that isn't the company's.
            addressFailed()
        }
        */
        return .cancel
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if response.isForMainFrame, !hasShownPage,
           let status = (response.response as? HTTPURLResponse)?.statusCode, Self.isServerFailure(status) {
            addressFailed()
            return .cancel
        }
        return response.canShowMIMEType ? .allow : .cancel
    }

    /// 2xx pages, redirects and 4xx pages (404, 403…) are shown as the server sends them, so
    /// Back, Home and Reload stay usable. Only a 5xx moves on to the backup address.
    nonisolated static func isServerFailure(_ status: Int) -> Bool { status >= 500 }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        pageAppeared()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        hasFinishedFirstLoad = true
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        hasFinishedFirstLoad = true
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let problem = error as NSError
        // Cancelled loads were replaced or refused above, where they are already handled.
        if problem.code == NSURLErrorCancelled || problem.domain == "WebKitErrorDomain" { return }
        AppLog.network.error("Company page failed: \(problem.code, privacy: .public)")
        addressFailed()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }
}