import Foundation

enum Platform: String, Codable {
    case neetCode = "NeetCode", leetCode = "LeetCode"
}

struct Problem: Hashable {
    let platform: Platform
    let slug: String
    var key: String { platform.rawValue + "|" + slug.lowercased() }
}

struct Solve: Codable, Hashable {
    let slug: String
    let date: Date

    // Legacy caches predate LeetCode support.
    private let source: Platform?
    var platform: Platform { source ?? .neetCode }
    var problem: Problem { Problem(platform: platform, slug: slug.lowercased()) }

    init(_ slug: String, _ date: Date, platform: Platform = .neetCode) {
        source = platform
        self.slug = slug
        self.date = date
    }

    init?(message: String, date: Date) {
        // The sync integration encodes problem IDs but no verdict. Use Accepted only.
        guard let match = message.wholeMatch(of: #/^Add: ([a-zA-Z0-9_-]+) - submission-[0-9]+$/#) else { return nil }
        self.init(String(match.1), date)
    }
}

struct History: Codable {
    let solves: [Solve]
    let synced: Date
    let ignoredImports: Bool

    // NeetCode commits have no verdict. Only use the period covered by a
    // confirmed Accepted only filter, including when reading older caches.
    func acceptedCommits(since start: Date?) -> [Solve] {
        guard let start else { return [] }
        return solves.filter { $0.date >= start }
    }
}

/// WidgetKit treats these as the earliest requested reload times.
enum RefreshPolicy {
    static let foregroundCooldown: TimeInterval = 15
    static let widgetCooldown: TimeInterval = 60
    static let retryDelay: TimeInterval = 30 * 60

    static func delay(for history: History?, now: Date, failed: Bool) -> TimeInterval {
        guard !failed, let history else { return retryDelay }
        let recent = history.solves.contains { solve in
            let age = now.timeIntervalSince(solve.date)
            return age >= 0 && age < 60 * 60
        }
        return recent ? 5 * 60 : 15 * 60
    }

    static func needsSync(_ history: History?, at now: Date, after interval: TimeInterval) -> Bool {
        guard let history else { return true }
        let age = now.timeIntervalSince(history.synced)
        return age < 0 || age >= interval
    }
}

struct Day: Identifiable {
    let date: Date
    var id: Date { date }
    let entries: [Problem]
    var problems: [String] { entries.map(\.slug) }
    var count: Int { entries.count }
}

struct Month {
    let days: [Day]
    // Both widgets end today. The last column starts on Sunday and omits future days.
    static let smallWeeks = 7
    static let mediumWeeks = 16
    static let gridCapacity = mediumWeeks * 7
    let wideDays: [Day]
    let contributionDays: [Day]
    let streak: Int
    var total: Int { days.reduce(0) { $0 + $1.count } }
    var active: Int { days.filter { $0.count > 0 }.count }
    var today: Day { days[29] }
    // Monday-first, with leading blanks to keep weekday alignment.
    let offset: Int
    var rows: Int { (offset + days.count + 6) / 7 }

    init(_ solves: [Solve], now: Date = .now, calendar: Calendar = .current) {
        let end = calendar.startOfDay(for: now)
        func shift(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: end)! }
        var byDate = [Date: Set<Problem>]()
        for solve in solves where solve.date <= now {
            byDate[calendar.startOfDay(for: solve.date), default: []].insert(solve.problem)
        }
        let dayOfWeek = calendar.component(.weekday, from: end) - 1
        let first = -(Self.gridCapacity - 7 + dayOfWeek)
        let grid = (first...0).map { n -> Day in
            let day = shift(n)
            return Day(date: day, entries: byDate[day]?.sorted { ($0.slug, $0.key) < ($1.slug, $1.key) } ?? [])
        }
        wideDays = grid
        contributionDays = Array(grid.dropFirst((Self.mediumWeeks - Self.smallWeeks) * 7))
        let series = Array(grid.suffix(30))
        days = series
        offset = (calendar.component(.weekday, from: series[0].date) + 5) % 7
        // Give the user the rest of today to keep yesterday's streak going.
        var length = 0
        let start = byDate[end] == nil ? -1 : 0
        while byDate[shift(start - length)] != nil { length += 1 }
        streak = length
    }

    static func sample(now: Date = .now) -> Month {
        let pattern = [0,1,2,0,1,3,1,0,0,2,1,4,2,0,1,0,3,1,2,1,0,2,3,0,1,2,1,4,2,3]
        let names = ["two-integer-sum", "binary-search", "anagram-groups", "merge-intervals",
                     "reverse-a-linked-list", "valid-parentheses", "climbing-stairs", "sort-colors"]
        let earlier = (0..<(gridCapacity - pattern.count)).compactMap { index -> Solve? in
            guard (index * 17 + index / 7) % 13 < 4,
                  let date = Calendar.current.date(byAdding: .day, value: index - gridCapacity + 1, to: now)
            else { return nil }
            return Solve(names[index % names.count], date, platform: index.isMultiple(of: 2) ? .leetCode : .neetCode)
        }
        return Month(earlier + pattern.enumerated().flatMap { index, count -> [Solve] in
            let day = Calendar.current.date(byAdding: .day, value: index - 29, to: now)!
            return (0..<count).map { Solve(names[(index + $0) % names.count], day, platform: $0.isMultiple(of: 2) ? .neetCode : .leetCode) }
        }, now: now)
    }
}
