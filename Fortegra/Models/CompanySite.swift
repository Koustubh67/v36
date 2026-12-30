import Foundation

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
