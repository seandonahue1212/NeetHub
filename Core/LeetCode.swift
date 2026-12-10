import Foundation

/// Only LeetCode's recent *accepted* feed is used. The public calendar includes attempts.
struct LeetCode {
    enum Failure: LocalizedError {
        case username, privateProfile, service, mismatch, incomplete
        var errorDescription: String? {
            switch self {
            case .username: return "Enter a LeetCode username or leetcode.com/u/ profile link."
            case .privateProfile: return "Couldn’t find that public LeetCode profile. Check the username and profile visibility."
            case .service: return "LeetCode couldn’t refresh. Your saved solves are unchanged. Try again later."
            case .mismatch: return "Sign in to the same LeetCode profile you connected in LeetBoard."
            case .incomplete: return "Couldn’t verify your LeetCode history. Sign in at leetcode.com/submissions/ in Safari and share that page again."
            }
        }
    }

    static func username(_ input: String) throws -> String {
        var value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("@") { value.removeFirst() }
        if let url = URL(string: value), url.scheme == "https",
           ["leetcode.com", "www.leetcode.com"].contains(url.host?.lowercased() ?? ""),
           url.pathComponents.count == 3, url.pathComponents[1] == "u" {
            value = url.pathComponents[2]
        }
        guard value.wholeMatch(of: #/[A-Za-z0-9_-]{1,64}/#) != nil else { throw Failure.username }
        return value
    }

    private struct Response: Decodable {
        struct Payload: Decodable {
            struct Profile: Decodable { let username: String }
            let matchedUser: Profile?
            let recentAcSubmissionList: [Row]?
        }
        let data: Payload?
        let errors: [Issue]?
        struct Issue: Decodable { let message: String }
    }

    struct Row: Decodable {
        let titleSlug: String
        let timestamp: String

        func solve(now: Date) throws -> Solve {
            guard HistoricalSolve.problem(titleSlug) == titleSlug.lowercased(),
                  let seconds = Int64(timestamp), seconds >= 946684800,
                  Double(seconds) <= now.timeIntervalSince1970 else { throw Failure.incomplete }
            return Solve(titleSlug.lowercased(), Date(timeIntervalSince1970: Double(seconds)), platform: .leetCode)
        }
    }

    private static let session = URLSession(configuration: .ephemeral)
    let transport: GitHub.Transport
    init(transport: @escaping GitHub.Transport = { try await LeetCode.session.data(for: $0) }) {
        self.transport = transport
    }

    func fetch(_ input: String, now: Date = .now) async throws -> LeetCodeFeed {
        let name = try Self.username(input)
        let query = """
        query activity($username: String!) {
          matchedUser(username: $username) { username }
          recentAcSubmissionList(username: $username, limit: 20) { titleSlug timestamp }
        }
        """
        var endpoint = URLComponents(string: "https://leetcode.com/graphql/")!
        let params = try JSONEncoder().encode(["username": name])
        endpoint.queryItems = [URLQueryItem(name: "query", value: query),
                               URLQueryItem(name: "variables", value: String(decoding: params, as: UTF8.self))]
        guard let url = endpoint.url else { throw Failure.username }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (bytes, response) = try await transport(request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let result = try? JSONDecoder().decode(Response.self, from: bytes) else { throw Failure.service }
        guard result.errors?.isEmpty != false, let data = result.data else { throw Failure.service }
        guard let user = data.matchedUser?.username else { throw Failure.privateProfile }
        guard user.lowercased() == name.lowercased(),
              let rows = data.recentAcSubmissionList else { throw Failure.service }
        return LeetCodeFeed(username: user, synced: now, solves: try rows.map { try $0.solve(now: now) })
    }
}

struct LeetCodeFeed: Codable, Equatable {
    let username: String
    let synced: Date
    let solves: [Solve]

    func merging(_ update: LeetCodeFeed) throws -> LeetCodeFeed {
        guard username.lowercased() == update.username.lowercased() else { throw LeetCode.Failure.mismatch }
        let unique = Set(solves + update.solves)
        return LeetCodeFeed(username: username, synced: max(synced, update.synced),
                            solves: unique.sorted { ($0.date, $0.slug) > ($1.date, $1.slug) })
    }

    static func backfill(_ raw: [String: Any], for name: String, now: Date = .now) throws -> LeetCodeFeed {
        guard let user = raw["username"] as? String, user.lowercased() == name.lowercased() else {
            throw LeetCode.Failure.mismatch
        }
        guard raw["kind"] as? String == "leetcode", raw["complete"] as? Bool == true,
              let rows = raw["submissions"] as? [[String: String]], rows.count <= 100_000 else {
            throw LeetCode.Failure.incomplete
        }
        let solves = try rows.map { row -> Solve in
            guard row["status"] == "Accepted", let slug = row["titleSlug"], let stamp = row["timestamp"]
            else { throw LeetCode.Failure.incomplete }
            return try LeetCode.Row(titleSlug: slug, timestamp: stamp).solve(now: now)
        }
        return LeetCodeFeed(username: name, synced: now, solves: solves)
    }
}
