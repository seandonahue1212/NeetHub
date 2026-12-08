import XCTest
@testable import LeetBoardCore

final class HistoryTests: XCTestCase {
    let east = TimeZone(identifier: "America/New_York")!
    let now = ISO8601DateFormatter().date(from: "2026-12-06T18:00:00Z")!

    func testNewUserRepository() throws {
        XCTAssertEqual(try Repository.fromSetup(" sample ").name, "sample/neetcode-submissions")
        XCTAssertEqual(try Repository.fromSetup("https://github.com/example/my-solves").name, "example/my-solves")
        XCTAssertThrowsError(try Repository.fromSetup("https://example.org/owner/name"))
        XCTAssertThrowsError(try Repository.fromSetup(""))
    }

    func testRealSubmissionFormat() throws {
        let row = try HistoricalSolve(problem: "https://neetcode.io/problems/two-integer-sum/history?list=neetcode150&submissionIndex=3",
                                      date: "01/22/2025 13:07", now: now, zone: east)
        XCTAssertEqual(row.slug, "two-integer-sum")
        XCTAssertEqual(row.day, "2025-01-22")
        XCTAssertEqual(row.timestamp, ISO8601DateFormatter().date(from:"2025-01-22T18:07:00Z"))
        XCTAssertThrowsError(try HistoricalSolve(problem: "https://notneetcode.io/problems/a", date: "2026-04-04", now: now))
        XCTAssertThrowsError(try HistoricalSolve(problem: "Two Sum", date: "2026-04-04", now: now))
    }

    func testDateOnlyRemainsLocalWhenTravelling() throws {
        let dateOnly = try HistoricalSolve(problem: "two-integer-sum", date: "2026-03-08", now: now, zone: east)
        XCTAssertNil(dateOnly.timestamp)
        let saved = try JSONDecoder().decode(HistoricalSolve.self, from: JSONEncoder().encode(dateOnly))
        for zone in [east, TimeZone(identifier:"Asia/Tokyo")!, TimeZone(identifier:"Pacific/Honolulu")!] {
            XCTAssertEqual(HistoricalSolve.dayString(try XCTUnwrap(saved.solve(zone: zone)).date, zone: zone), "2026-03-08")
        }
    }

    func testRejectsGuessesAndImpossibleDates() {
        for date in ["2026-02-29", "12/32/2025", "2026-04-31", "last month", "2026-12-07",
                     "2026-12-06T19:00:00Z", "2026-12-06T15:00:00", "03/08/2026 02:15", "12/01/2026 33:95",
                     "2025-02-29T01:00:00Z"] {
            XCTAssertThrowsError(try HistoricalSolve(problem: "a", date: date, now: now, zone: east), date)
        }
    }

    func testImportMergesByLocalDayWithGitHubAndPreservesEarliestTime() {
        let csv = """
        slug,date,status
        two-integer-sum,2026-12-06,Accepted
        two-integer-sum,2026-12-05,Accepted
        two-integer-sum,2026-12-06T02:15:00Z,accepted
        two-integer-sum,2026-12-05T18:30:00-05:00,Accepted
        binary-search\t2026-10-01\tAccepted
        bad-problem,2026-09-04,Wrong Answer
        another,2026-11-31,Accepted
        invalid
        """
        let preview = ImportPlan(text: csv, existing: [Solve("two-integer-sum", now)], now: now, zone: east)
        XCTAssertEqual(preview.rows.count, 2)
        XCTAssertEqual(preview.skipped.count, 3)
        XCTAssertEqual(preview.duplicates, 3)
        XCTAssertEqual(preview.rows[0].timestamp, ISO8601DateFormatter().date(from: "2026-12-05T23:30:00Z"))
        let again = ImportPlan(text: csv, existing: preview.rows.compactMap { $0.solve(zone: east) } + [Solve("two-integer-sum", now)], now: now, zone: east)
        XCTAssertTrue(again.rows.isEmpty)
    }

    func testUnconfirmedAndFailedResultsNeverReachTheCalendar() throws {
        let input = """
        missing,2026-12-06
        blank,2026-12-06,
        wrong,2026-12-06,Wrong Answer
        timeout,2026-12-06,Time Limit Exceeded
        false-prefix,2026-12-06,Not Accepted
        accepted-solve,2026-12-06,Accepted
        """
        let plan = ImportPlan(text: input, existing: [], now: now, zone: east)
        XCTAssertEqual(plan.skipped.count, 5)
        let calendar = HistoricalSolve.calendar(east)
        let month = Month(plan.rows.compactMap { $0.solve(zone: east) }, now: now, calendar: calendar)
        XCTAssertEqual(month.today.problems, ["accepted-solve"])
        XCTAssertEqual(month.wideDays.last?.count, 1)
        XCTAssertEqual(month.contributionDays.last?.count, 1)
        let old = try JSONDecoder().decode(HistoricalSolve.self, from: Data(#"{"slug":"old","day":"2026-12-06"}"#.utf8))
        XCTAssertNil(old.solve())
    }

    func testGitHubNeedsAConfirmedFilterWithACutoff() {
        let earlier = Solve("earlier-attempt", now.addingTimeInterval(-1))
        let accepted = Solve("accepted", now)
        let cache = History(solves: [earlier, accepted], synced: now, ignoredImports: false)
        XCTAssertEqual(cache.acceptedCommits(since: nil), [])
        XCTAssertEqual(cache.acceptedCommits(since: now), [accepted])
        XCTAssertEqual(cache.acceptedCommits(since: now.addingTimeInterval(1)), [])
    }
}
