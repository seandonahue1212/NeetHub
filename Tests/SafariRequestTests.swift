import XCTest
@testable import LeetBoardCore

final class SafariRequestTests: XCTestCase {
    func testRequiresAppLaunchThenStaysBoundAcrossRedirects() throws {
        let account = UUID()
        var request = SafariRequest(accountID: account)
        XCTAssertEqual(request.url.host, "neetcode.io")
        XCTAssertFalse(request.url.query?.contains(request.id.uuidString) ?? true)
        XCTAssertEqual(request.url.fragment, "leetboard-import=" + request.id.uuidString)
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

    func testOneShareRequiresMatchingSourceAccountAndTime() {
        let now = Date.now
        let account = UUID()
        var repo = SafariRequest(accountID: account, route: .shareSettings, now: now)
        XCTAssertEqual(repo.url.absoluteString, "https://neetcode.io/profile/github#github-integration")
        XCTAssertTrue(repo.matchesShare(account: account, hasRepository: true, started: now))
        XCTAssertFalse(repo.matchesShare(account: account, hasRepository: false, started: now))
        XCTAssertFalse(repo.matchesShare(account: UUID(), hasRepository: true, started: now))
        XCTAssertFalse(repo.matchesShare(account: account, hasRepository: true, started: now.addingTimeInterval(-60)))
        XCTAssertFalse(repo.matchesShare(account: account, hasRepository: true, started: now, now: repo.expires))
        XCTAssertFalse(repo.authorize(tab: "tab", marker: repo.id.uuidString, account: account))
        let local = SafariRequest(accountID: nil, route: .shareActivity, now: now)
        XCTAssertTrue(local.url.path.hasPrefix("/activity/"))
        XCTAssertTrue(local.matchesShare(account: nil, hasRepository: false, started: now))
        XCTAssertFalse(local.matchesShare(account: nil, hasRepository: true, started: now))
        XCTAssertFalse(SafariRequest(accountID: nil, now: now).matchesShare(account: nil, hasRepository: false, started: now))
    }
}
