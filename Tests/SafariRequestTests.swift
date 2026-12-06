import XCTest
@testable import NeetHubCore

final class SafariRequestTests: XCTestCase {
    func testRequiresAppLaunchThenStaysBoundAcrossRedirects() throws {
        let account = UUID()
        var request = SafariRequest(accountID: account)
        XCTAssertEqual(request.url.host, "neetcode.io")
        XCTAssertFalse(request.url.query?.contains(request.id.uuidString) ?? true)
        XCTAssertEqual(request.url.fragment, "neethub-import=" + request.id.uuidString)
        XCTAssertFalse(request.authorize(tab: "one", marker: nil, account: account))
        XCTAssertFalse(request.authorize(tab: "one", marker: UUID().uuidString, account: account))
        XCTAssertTrue(request.authorize(tab: "one", marker: request.id.uuidString, account: account))
        var resumed = try JSONDecoder().decode(SafariRequest.self, from: JSONEncoder().encode(request))
        XCTAssertFalse(resumed.authorize(tab: "two", marker: request.id.uuidString, account: account))
        XCTAssertFalse(resumed.authorize(tab: "one", marker: nil, account: nil))
        XCTAssertFalse(resumed.authorize(tab: "one", marker: nil, account: UUID()))
        XCTAssertTrue(resumed.authorize(tab: "one", marker: nil, account: account))
    }

    func testFirstRunAndExpiry() {
        let now = Date.now
        var request = SafariRequest(accountID: nil, now: now)
        XCTAssertFalse(request.authorize(tab: "", marker: request.id.uuidString, account: nil))
        XCTAssertTrue(request.authorize(tab: "one", marker: request.id.uuidString, account: nil, now: now))
        XCTAssertFalse(request.authorize(tab: "one", marker: nil, account: nil, now: now.addingTimeInterval(1800)))
    }
}
