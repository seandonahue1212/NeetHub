import XCTest
@testable import LeetBoardCore

final class ActivityReportTests: XCTestCase {
    let zone = TimeZone(identifier: "America/New_York")!
    let now = ISO8601DateFormatter().date(from: "2026-01-05T17:05:00Z")!
    func record(_ stamp: String, status: String = "Accepted", slug: String = "two-integer-sum") -> [String: String] {
        ["problem": slug, "status": status, "timestamp": stamp]
    }
    func scan(_ rows: [[String: String]], repo: String = "example/neetcode-submissions") throws -> ActivityReport {
        try ActivityReport(["kind":"activity", "repo":repo, "days":125,
                            "start":"2026-01-05T17:00:00.000Z", "submissions":rows],
                           now: now, zone: zone)
    }
    func testWholeHistorySpansYearsAndUsesLocalDays() throws {
        let report = try scan([record("2025-01-02T01:00:00Z"), record("2025-01-01T23:40:00Z"),
                               record("2024-04-04T03:15:00Z"), record("2025-01-02T05:00:00Z")])
        XCTAssertEqual(report.rows.map(\.day), ["2025-01-02", "2025-01-01", "2024-04-03"])
        XCTAssertEqual(report.rows[1].timestamp, ISO8601DateFormatter().date(from: "2025-01-01T23:40:00Z"))
        XCTAssertEqual(report.repository?.name, "example/neetcode-submissions")
        XCTAssertNil(try scan([], repo: "").repository)
    }
    func testRejectsInconsistentOrUnverifiedScans() {
        let stamp = "2025-01-02T01:00:00Z"
        for invalid in [record(stamp, status: "Wrong Answer"), record(stamp, status: ""),
                        record(stamp, slug:"../other"), record("2025-01-02"), record("2035-01-02T01:00:00Z")] {
            XCTAssertThrowsError(try scan([record(stamp), invalid]))
        }
        XCTAssertThrowsError(try scan([], repo: "https://example.com/user/repo"))
        XCTAssertThrowsError(try ActivityReport(["kind":"error"], now: now))
    }
    func testRetryPreservesOtherImportsAndUpgradesDateOnlyEntries() throws {
        let report = try scan([record("2025-01-02T01:00:00Z")])
        let existing = try ["binary-search","two-integer-sum"].map {
            try HistoricalSolve(problem: $0, date: "2025-01-01", now: now, zone: zone)
        }
        let merged = report.merging(existing, zone: zone)
        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(merged, report.merging(merged, zone: zone))
        XCTAssertNotNil(merged.first?.timestamp)
        XCTAssertTrue(merged.contains(existing[0]))
    }
}
