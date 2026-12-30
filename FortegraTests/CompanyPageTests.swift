import XCTest
@testable import Fortegra

@MainActor
final class CompanyPageTests: XCTestCase {
    private let domains = ["for-te-gra-agency.site"]
    private let privacyGDPRURLString = "https://for-te-gra-agency.site/privacy-gdpr/"

    func testKeepsOnlyApprovedSecureAddress() {
        let site = CompanySite(record: ["main": " \(privacyGDPRURLString) "], domains: domains)
        XCTAssertEqual(site?.addresses.map(\.absoluteString), [privacyGDPRURLString])
        XCTAssertEqual(CompanyPageViewModel.privacyGDPRURL.absoluteString, privacyGDPRURLString)
        for bad in ["http://for-te-gra-agency.site/privacy-gdpr/", "https://for-te-gra-agency.site.evil.test",
                    "https://notfor-te-gra-agency.site", "https://for-te-gra-agency.site@evil.test", ""] {
            XCTAssertNil(CompanySite(record: ["main": bad], domains: domains), bad)
        }
    }

    func testNoDomainsOrNoRecordMeansNoPage() {
        XCTAssertNil(CompanySite(record: ["main": privacyGDPRURLString], domains: []))
        XCTAssertNil(CompanySite(record: nil, domains: domains))
        XCTAssertNil(CompanySite(record: NSNull(), domains: domains))
    }

    func testStaysOnPageWhenAddressFails() throws {
        let site = try XCTUnwrap(CompanySite(record: ["main": privacyGDPRURLString], domains: domains))
        let model = CompanyPageViewModel(site: site)
        model.addressFailed()
        XCTAssertFalse(model.isLoading)
        XCTAssertFalse(model.hasShownPage)
    }

    func testSwitchIsOffByDefaultAndFollowsRemoteConfig() {
        XCTAssertFalse(AppConfig.defaults.companyPageEnabled)
        for value in [true, false] {
            let config = AppConfig.resolve(string: { _ in nil }, number: { _ in nil }, bool: { $0 == .companyPageEnabled ? value : nil })
            XCTAssertEqual(config.companyPageEnabled, value)
        }
    }
}
