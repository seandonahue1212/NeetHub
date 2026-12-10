import XCTest
@testable import LeetBoardCore

final class LeetCodeTests: XCTestCase {
    let time = Date(timeIntervalSince1970: 1_780_000_000)
    let zone = TimeZone(identifier: "America/New_York")!

    func testOneProblemPerSitePerDayAcrossAppAndWidgets() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let yesterday = time.addingTimeInterval(-86400)
        let nc = Solve("binary-search", time)
        let lc = Solve("binary-search", time, platform: .leetCode)
        let month = Month([nc, nc, lc, lc, Solve("binary-search", yesterday, platform: .leetCode)],
                          now: time, calendar: calendar)
        XCTAssertEqual(month.today.count, 2)
        XCTAssertEqual(month.total, 3)
        XCTAssertEqual(month.active, 2)
        XCTAssertEqual(month.streak, 2)
        XCTAssertEqual(month.contributionDays.last?.count, 2)
        XCTAssertEqual(month.wideDays.last?.count, 2)
        XCTAssertEqual(Set(month.today.entries.map(\.platform)), [.leetCode, .neetCode])
    }

    func testManualAndRemoteImportsShareKeys() throws {
        let date = HistoricalSolve.dayString(time, zone: zone)
        let list = """
        binary-search,\(date),Accepted
        https://leetcode.com/problems/binary-search/description/,\(date),Accepted
        https://leetcode.com/problems/two-sum/,\(date),Wrong Answer
        """
        let plan = ImportPlan(text: list, existing: [Solve("binary-search", time, platform: .leetCode)], now: time, zone: zone)
        XCTAssertEqual(plan.rows.count, 1)
        XCTAssertEqual(plan.rows.first?.platform, .neetCode)
        XCTAssertEqual(plan.skipped.count, 1)
        XCTAssertEqual(plan.duplicates, 1)
        let all = ImportPlan(text: list, existing: [], now: time, zone: zone)
        XCTAssertEqual(all.rows.last?.platform, .leetCode)
        XCTAssertEqual(all.rows.count, 2)
        XCTAssertEqual(Set(all.rows.map(\.id)).count, 2)
    }

    func testOldArchivesRemainNeetCode() throws {
        let decoder = JSONDecoder()
        let old = try decoder.decode(Solve.self, from: Data(#"{"slug":"two-integer-sum","date":1000}"#.utf8))
        let saved = try decoder.decode(HistoricalSolve.self, from: Data(#"{"slug":"two-integer-sum","day":"2025-01-02","accepted":true}"#.utf8))
        XCTAssertEqual(old.platform, .neetCode)
        XCTAssertEqual(saved.solve()?.platform, .neetCode)
    }

    func testOnlyUsesPublicAcceptedResults() async throws {
        let client = LeetCode { request in
            XCTAssertEqual(request.url?.host, "leetcode.com")
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            let url = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
            let query = url.queryItems?.first { $0.name == "query" }?.value ?? ""
            XCTAssertTrue(query.contains("recentAcSubmissionList"))
            XCTAssertFalse(query.contains("submissionCalendar"))
            let json = #"{"data":{"matchedUser":{"username":"test"},"recentAcSubmissionList":[{"titleSlug":"two-sum","timestamp":"1779999900"}]}}"#
            return (Data(json.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let feed = try await client.fetch("https://leetcode.com/u/test/", now: time)
        XCTAssertEqual(feed.solves, [Solve("two-sum", time.addingTimeInterval(-100), platform: .leetCode)])
        XCTAssertThrowsError(try LeetCode.username("https://leetcode.com.evil/u/example"))
        XCTAssertThrowsError(try LeetCode.username("a/b"))
    }

    func testDistinguishesServiceErrorsFromMissingProfiles() async throws {
        let cases: [(String, LeetCode.Failure)] = [
            (#"{"errors":[{"message":"temporarily unavailable"}],"data":null}"#, .service),
            (#"{"errors":[{"message":"lookup failed"}],"data":{"matchedUser":null}}"#, .service),
            (#"{"data":{"matchedUser":null,"recentAcSubmissionList":[]}}"#, .privateProfile)
        ]
        for (json, expected) in cases {
            let client = LeetCode { request in
                let response = HTTPURLResponse(url: request.url!, statusCode: 200,
                                               httpVersion: nil, headerFields: nil)!
                return (Data(json.utf8), response)
            }
            do {
                _ = try await client.fetch("example", now: time)
                XCTFail("Expected the lookup to fail for: \(json)")
            } catch let error as LeetCode.Failure {
                XCTAssertEqual(error, expected)
            }
        }
    }

    func testRetainsEarlierDatesAndRejectsUnverifiedRows() throws {
        var raw: [String: Any] = ["kind":"leetcode", "username":"example", "complete":true]
        var row = ["titleSlug":"binary-search", "timestamp":"1770000000", "status":"Accepted"]
        raw["submissions"] = [row]
        let saved = try LeetCodeFeed.backfill(raw, for: "example", now: time)
        let next = LeetCodeFeed(username: "example", synced: time, solves: [Solve("two-sum", time, platform: .leetCode)])
        let combined = try saved.merging(next).merging(next)
        XCTAssertEqual(combined.solves.count, 2)
        XCTAssertThrowsError(try LeetCodeFeed.backfill(raw, for: "other", now: time))
        for bad in ["Wrong Answer", "Pending", ""] {
            row["status"] = bad
            raw["submissions"] = [row]
            XCTAssertThrowsError(try LeetCodeFeed.backfill(raw, for: "example", now: time))
        }
        XCTAssertThrowsError(try LeetCode.Row(titleSlug: "a", timestamp: "9999999999").solve(now: time))
        XCTAssertThrowsError(try LeetCode.Row(titleSlug: "a/b", timestamp: "1770000000").solve(now: time))
    }
}
