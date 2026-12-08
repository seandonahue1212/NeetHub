import Foundation

/// A submitted instant or a calendar date as recorded by the user. A day-only
/// record keeps its civil date across time-zone changes, without inventing a time.
struct HistoricalSolve: Codable, Identifiable, Equatable {
    let slug: String
    let day: String
    let timestamp: Date?
    // Missing in earlier archives where an unlabeled row could be imported.
    let accepted: Bool?
    private let source: Platform?
    var platform: Platform { source ?? .neetCode }
    var key: String { Problem(platform: platform, slug: slug).key }
    var id: String { key + "|" + day + "|" + (timestamp.map { String($0.timeIntervalSince1970) } ?? "") }

    static func calendar(_ zone: TimeZone) -> Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = zone
        return result
    }

    static func dayString(_ date: Date, zone: TimeZone = .current) -> String {
        let parts = calendar(zone).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    func solve(zone: TimeZone = .current) -> Solve? {
        guard accepted == true, let date = timestamp ?? Self.localDate(day, zone: zone) else { return nil }
        return Solve(slug, date, platform: platform)
    }

    static func localDate(_ string: String, zone: TimeZone) -> Date? {
        let cal = calendar(zone)
        let parts = string.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (2000...9999).contains(parts[0]), (1...12).contains(parts[1]),
              (1...31).contains(parts[2]),
              let date = cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              dayString(date, zone: zone) == string else { return nil }
        return cal.startOfDay(for: date)
    }

    static func problem(_ input: String) -> String? {
        var value = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let url = URL(string: value), url.scheme == "https" {
            let parts = url.pathComponents
            guard ["neetcode.io", "www.neetcode.io", "leetcode.com", "www.leetcode.com"].contains(url.host ?? ""),
                  parts.count >= 3, parts[1] == "problems" else { return nil }
            value = parts[2]
        }
        guard value.utf8.count <= 150, value.wholeMatch(of: #/[a-z0-9][a-z0-9_-]*/#) != nil else { return nil }
        return value
    }

    enum Issue: String, Error, LocalizedError {
        case problem = "Use a LeetCode or NeetCode problem link, or a NeetCode ID."
        case date = "Use YYYY-MM-DD or an ISO timestamp with a time zone."
        case future = "This date or time is in the future."
        case status = "Skipped a result that wasn’t marked Accepted."
        case format = "Use problem, date and Accepted on each line."
        var errorDescription: String? { rawValue }
    }

    init(problem: String, date text: String, now: Date = .now, zone: TimeZone = .current) throws {
        guard let slug = Self.problem(problem) else { throw Issue.problem }
        let host = URL(string: problem.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased()
        source = ["leetcode.com", "www.leetcode.com"].contains(host ?? "") ? .leetCode : .neetCode
        self.slug = slug
        accepted = true
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var instant: Date?
        var label = value
        if let match = value.wholeMatch(of: #/([0-9]{1,2})\/([0-9]{1,2})\/([0-9]{4})(?: ([0-9]{1,2}):([0-9]{2})(?::([0-9]{2}))?)?/#) {
            label = String(format: "%04d-%02d-%02d", Int(match.3)!, Int(match.1)!, Int(match.2)!)
            if let h = match.4, let m = match.5 {
                let time = String(format: "%02d:%02d:%02d", Int(h)!, Int(m)!, Int(match.6 ?? "0")!)
                let f = DateFormatter()
                f.locale = Locale(identifier: "en_US_POSIX")
                f.calendar = Self.calendar(zone)
                f.timeZone = zone
                f.dateFormat = "yyyy-MM-dd HH:mm:ss"
                let raw = label + " " + time
                guard let parsed = f.date(from: raw), f.string(from: parsed) == raw else { throw Issue.date }
                instant = parsed
            }
        } else if value.contains("T") {
            guard value.wholeMatch(of: #/[0-9]{4}-[0-9]{2}-[0-9]{2}T(?:[01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9](?:\.[0-9]+)?(?:Z|[+-](?:[01][0-9]|2[0-3]):[0-5][0-9])/#) != nil,
                  Self.localDate(String(value.prefix(10)), zone: zone) != nil else { throw Issue.date }
            let iso = ISO8601DateFormatter()
            if value.contains(".") { iso.formatOptions.insert(.withFractionalSeconds) }
            guard let parsed = iso.date(from: value) else { throw Issue.date }
            instant = parsed
            label = Self.dayString(parsed, zone: zone)
        }
        guard let start = Self.localDate(label, zone: zone) else { throw Issue.date }
        guard (instant ?? start) <= now else { throw Issue.future }
        day = label
        timestamp = instant
    }
}

struct ImportPlan {
    var rows: [HistoricalSolve] = []
    var skipped: [String] = []
    var duplicates = 0

    init(text: String, existing: [Solve], now: Date = .now, zone: TimeZone = .current) {
        typealias Row = HistoricalSolve
        var known = Set(existing.map { $0.problem.key + "|" + Row.dayString($0.date, zone: zone) })
        var pending = [String: Int]()
        for (i, line) in text.split(whereSeparator: \.isNewline).enumerated() {
            let fields = line.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "," || $0 == "\t" })
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            if i == 0, ["problem", "slug", "url"].contains(fields[0].lowercased()),
               fields.count > 1, ["date","timestamp"].contains(fields[1].lowercased()) { continue }
            do {
                guard fields.count == 3 else { throw Row.Issue.format }
                if fields[2].lowercased() != "accepted" { throw Row.Issue.status }
                let item = try Row(problem: fields[0], date: fields[1], now: now, zone: zone)
                let key = item.key + "|" + item.day
                if known.insert(key).inserted {
                    pending[key] = rows.count
                    rows.append(item)
                } else {
                    duplicates += 1
                    if let index = pending[key], let time = item.timestamp,
                       time < (rows[index].timestamp ?? .distantFuture) { rows[index] = item }
                }
            } catch { skipped.append("Line \(i + 1) · \(error.localizedDescription)") }
        }
    }
}

/// A single, complete Daily Activity scan. Treat extension input as untrusted.
struct ActivityReport {
    let repository: Repository?
    let start: Date
    let days: Int
    let rows: [HistoricalSolve]

    enum Failure: LocalizedError {
        case incomplete, filter, differentAccount
        var errorDescription: String? {
            switch self {
            case .incomplete: return "Couldn’t verify every activity date. Check your NeetCode sign-in and try again. Your saved history is unchanged."
            case .filter: return "On NeetCode’s GitHub page, connect your account and enable Auto-commit on submission with Accepted Only. Wait for your repository link to appear, then try again."
            case .differentAccount: return "This repository doesn’t match LeetBoard. Switch to the matching NeetCode account before importing."
            }
        }
    }

    init(_ data: [String: Any], now: Date = .now, zone: TimeZone = .current) throws {
        guard data["kind"] as? String == "activity",
              let name = data["repo"] as? String,
              let raw = data["start"] as? String,
              let count = data["days"] as? Int, (1...50_000).contains(count),
              let items = data["submissions"] as? [[String: String]],
              items.count <= 100_000 else { throw Failure.incomplete }
        let iso = ISO8601DateFormatter()
        iso.formatOptions.insert(.withFractionalSeconds)
        guard let began = iso.date(from: raw), began <= now, now.timeIntervalSince(began) < 86400 else {
            throw Failure.incomplete
        }
        start = began
        days = count
        repository = name.isEmpty ? nil : try Repository(name)
        var unique = [String: HistoricalSolve]()
        for item in items {
            guard item["status"] == "Accepted", let slug = item["problem"],
                  HistoricalSolve.problem(slug) == slug.lowercased(),
                  let time = item["timestamp"], time.hasSuffix("Z"),
                  let row = try? HistoricalSolve(problem: slug, date: time, now: now, zone: zone),
                  let timestamp = row.timestamp else { throw Failure.incomplete }
            let key = row.key + "|" + row.day
            if timestamp < (unique[key]?.timestamp ?? .distantFuture) { unique[key] = row }
        }
        rows = unique.values.sorted { ($0.day, $0.slug) > ($1.day, $1.slug) }
    }

    func merging(_ saved: [HistoricalSolve], zone: TimeZone = .current) -> [HistoricalSolve] {
        var keys = Set<String>()
        let confirmed = rows.filter { row in
            guard let solve = row.solve(zone: zone) else { return false }
            return keys.insert(row.key + "|" + HistoricalSolve.dayString(solve.date, zone: zone)).inserted
        }
        return confirmed + saved.filter { row in
            guard let solve = row.solve(zone: zone) else { return true }
            return !keys.contains(row.key + "|" + HistoricalSolve.dayString(solve.date, zone: zone))
        }
    }
}
