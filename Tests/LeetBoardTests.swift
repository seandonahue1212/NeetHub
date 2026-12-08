import XCTest
@testable import LeetBoardCore

final class LeetBoardTests: XCTestCase {
    var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        return cal
    }
    func date(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }
    let repo = try! Repository("owner/solutions")
    func testWidgetRefreshCadence() {
        let now = date("2026-12-06T17:00:00Z")
        func delay(_ ages: [TimeInterval], failed: Bool = false) -> TimeInterval {
            let solves = ages.map { Solve("binary-search", now.addingTimeInterval(-$0)) }
            let cache = History(solves: solves, synced: now, ignoredImports: false)
            return RefreshPolicy.delay(for: cache, now: now, failed: failed)
        }
        XCTAssertEqual(delay([]), 900)
        XCTAssertEqual(delay([0]), 300)
        XCTAssertEqual(delay([7200, 3599]), 300)
        XCTAssertEqual(delay([3600]), 900)
        XCTAssertEqual(delay([-10]), 900)
        XCTAssertEqual(delay([30], failed: true), 1800)
        XCTAssertEqual(RefreshPolicy.delay(for: nil, now: now, failed: true), 1800)
    }

    func testWidgetReusesCacheAfterTapAndForegroundChecksSooner() {
        let now = date("2026-12-06T17:00:00Z")
        let cache = History(solves: [], synced: now, ignoredImports: false)
        XCTAssertTrue(RefreshPolicy.needsSync(nil, at: now, after: 60))
        XCTAssertFalse(RefreshPolicy.needsSync(cache, at: now.addingTimeInterval(2), after: 3))
        XCTAssertTrue(RefreshPolicy.needsSync(cache, at: now.addingTimeInterval(3), after: 3))
        XCTAssertFalse(RefreshPolicy.needsSync(cache, at: now.addingTimeInterval(15), after: RefreshPolicy.widgetCooldown))
        XCTAssertTrue(RefreshPolicy.needsSync(cache, at: now.addingTimeInterval(15), after: RefreshPolicy.foregroundCooldown))
        XCTAssertTrue(RefreshPolicy.needsSync(cache, at: now.addingTimeInterval(60), after: RefreshPolicy.widgetCooldown))
        XCTAssertTrue(RefreshPolicy.needsSync(cache, at: now.addingTimeInterval(-1), after: 60))
    }

    func testParsing() throws {
        let now = Date.now
        XCTAssertEqual(Solve(message: "Add: meeting-schedule-ii - submission-20", date: now)?.slug, "meeting-schedule-ii")
        for bad in ["Bulk sync: 53 submissions", "Initialize NeetCode solutions repository",
                    "Add: abc - submission-0 extra", "Remove: a - submission-1", "Add: a - submission-X"] {
            XCTAssertNil(Solve(message: bad, date: now))
        }
    }
    func testRepositoryValidation() throws {
        XCTAssertEqual(try Repository(" https://github.com/owner/solutions.git "), repo)
        for bad in ["https://evil.test/a/b", "bad/..", "owner/a?b", "abc", "a/b/c", "x/t#k", "a/b%20"] {
            XCTAssertThrowsError(try Repository(bad))
        }
    }
    func testLocalDaysAndDST() {
        let now = date("2026-03-09T04:30:00Z")
        let month = Month([Solve("a", now), Solve("a", now), Solve("b", now),
                           Solve("a", date("2026-03-09T03:59:59Z")), Solve("a",date("2026-03-08T05:01:00Z")),
                           Solve("b", date("2026-03-08T04:59:59Z")), Solve("future",now.addingTimeInterval(100))],
                          now: now, calendar: calendar)
        XCTAssertEqual(month.days.count, 30)
        XCTAssertEqual(month.today.problems, ["a","b"])
        XCTAssertEqual(month.streak, 3)
        XCTAssertEqual(month.total, 4)
        XCTAssertEqual(month.active, 3)
        XCTAssertEqual(month.days.first?.date, date("2026-02-08T05:00:00Z"))
        XCTAssertEqual(month.rows, 6)
        XCTAssertEqual(month.offset, 6)
    }
    func testContributionGridMatchesSundayReference() {
        let now = date("2026-12-06T17:19:00Z")
        let first = date("2026-10-25T04:00:00Z")
        let month = Month([Solve("old", first), Solve("earlier", first.addingTimeInterval(-1)),
                           Solve("today", now), Solve("today", now)], now: now, calendar: calendar)
        XCTAssertEqual(month.contributionDays.count, 43)
        XCTAssertEqual(month.contributionDays.first?.date, first)
        XCTAssertEqual(month.contributionDays.first?.problems, ["old"])
        XCTAssertEqual(month.contributionDays[42].problems, ["today"])
        XCTAssertEqual(month.total, 1)
        XCTAssertEqual(month.days.count, 30)
        for (index, day) in month.contributionDays.enumerated() {
            XCTAssertEqual(calendar.component(.weekday, from: day.date), index % 7 + 1)
        }
    }

    func testSaturdayFillsGridAndSundayRollsToNewColumn() {
        let saturday = date("2026-03-08T04:59:59Z")
        let before = Month([], now: saturday, calendar: calendar)
        let after = Month([], now: saturday.addingTimeInterval(1), calendar: calendar)
        XCTAssertEqual(before.contributionDays.count, 49)
        XCTAssertEqual(after.contributionDays.count, 43)
        XCTAssertEqual(before.contributionDays[7].date, after.contributionDays[0].date)
        XCTAssertEqual(before.today.date, after.contributionDays[41].date)
    }

    func testMediumGridSpansSixteenSundayFirstWeeks() {
        let now = date("2026-12-06T17:45:00Z")
        let first = date("2026-08-23T04:00:00Z")
        let month = Month([Solve("first", first), Solve("before", first.addingTimeInterval(-1)),
                           Solve("today", now)], now: now, calendar: calendar)
        XCTAssertEqual(month.wideDays.count, 106)
        XCTAssertEqual(month.wideDays.first?.date, first)
        XCTAssertEqual(month.wideDays.first?.problems, ["first"])
        XCTAssertEqual(month.wideDays[105].problems, ["today"])
        XCTAssertEqual(month.total, 1)
        XCTAssertEqual(month.wideDays.dropFirst(63).map(\.date), month.contributionDays.map(\.date))
        let saturday = Month([], now: date("2026-12-05T22:00:00Z"), calendar: calendar)
        XCTAssertEqual(saturday.wideDays.count, 112)
        XCTAssertEqual(saturday.wideDays[7].date, month.wideDays[0].date)
    }

    func testWindowAndGraceDay() {
        let now = date("2026-11-02T23:00:00Z")
        let solves = (1...35).map { Solve("same", calendar.date(byAdding: .day, value: -$0, to: now)!) }
        let month = Month(solves, now: now, calendar: calendar)
        XCTAssertEqual(month.total, 29)
        XCTAssertEqual(month.streak, 35)
        XCTAssertEqual(Month(Array(solves.dropFirst()), now: now, calendar: calendar).streak, 0)
        XCTAssertEqual(Month([], now: now).total, 0)
    }

    func record(_ message: String, _ time: Date) -> String {
        let stamp = ISO8601DateFormatter().string(from: time)
        return #"{"commit":{"message":"\#(message)","author":{"date":"\#(stamp)"}}}"#
    }
    func response(_ request: URLRequest, _ body: String, status: Int = 200) -> (Data,URLResponse) {
        (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
    func testPaginationAndImport() async throws {
        let now = date("2026-03-09T15:00:00Z")
        var pages = 0
        let client = GitHub { request in
            pages += 1
            XCTAssertEqual(request.url?.host,"api.github.com")
            XCTAssertEqual(request.url?.path,"/repos/owner/solutions/commits")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"),"Bearer fixture")
            XCTAssertTrue(request.url!.absoluteString.hasSuffix("&page=\(pages)"))
            let row = self.record("Add: binary-search - submission-5",now)
            let rows = pages == 1 ? Array(repeating: row, count: 100) : [self.record("Bulk sync: 53 submissions", now)]
            return self.response(request, "[" + rows.joined(separator: ",") + "]")
        }
        let result = try await client.fetch(repo, token: "fixture", now: now)
        XCTAssertEqual(pages, 2)
        XCTAssertTrue(result.ignoredImports)
        XCTAssertEqual(Month(result.solves, now: now).total, 1)
    }
    func testLongStreakFetch() async throws {
        let now = date("2026-11-02T17:00:00Z")
        var calls = 0
        let client = GitHub { request in
            calls += 1
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            let range: Range<Int>
            switch calls {
            case 1: range = 0..<100
            case 2: range = 100..<112
            default: range = 112..<115
            }
            let rows = range.map { i in
                self.record("Add: binary-search - submission-5",self.calendar.date(byAdding: .day,value: -i,to: now)!)
            }
            return self.response(request, "[" + rows.joined(separator: ",") + "]")
        }
        let data = try await client.fetch(repo, token: nil, now: now, calendar: calendar)
        XCTAssertEqual(calls,3)
        XCTAssertEqual(Month(data.solves, now: now, calendar: calendar).streak,115)
    }
    func testNetworkErrors() async throws {
        for code in [401,403,404,429,500,200] {
            let client = GitHub { request in self.response(request,"invalid",status:code) }
            do {
                _ = try await client.fetch(repo,token:nil)
                XCTFail("Should fail for \(code)")
            } catch { XCTAssertTrue(error is SyncError) }
        }
    }

    func testStreakContinuesPastWidgetWindowAcrossPlatforms() async throws {
        let now = date("2026-11-02T17:00:00Z")
        let previous = (0..<112).map { Solve("two-sum", calendar.date(byAdding: .day, value: -$0, to: now)!, platform: .leetCode) }
        var calls = 0
        let client = GitHub { request in
            calls += 1
            let row = self.record("Add: binary-search - submission-1", self.calendar.date(byAdding: .day, value: -112, to: now)!)
            return self.response(request, calls == 1 ? "[]" : "[" + row + "]")
        }
        let data = try await client.fetch(repo, token: nil, now: now, calendar: calendar, otherSolves: previous)
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(Month(data.solves + previous, now: now, calendar: calendar).streak, 113)
    }
}
