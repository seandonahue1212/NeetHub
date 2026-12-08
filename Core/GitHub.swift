import Foundation

enum SyncError: LocalizedError {
    case invalidRepo, credentials, access, missing, limited, service, storage, tooMany
    var errorDescription: String? {
        switch self {
        case .invalidRepo: return "Enter a GitHub username, owner/repository or a full GitHub repository link."
        case .credentials: return "GitHub rejected the token. Check its value and expiration."
        case .access: return "GitHub denied access. Give the token read access to this repository’s contents."
        case .missing: return "Repository unavailable. Check your GitHub username and NeetCode sync settings. If the repository is private, add a read-only token."
        case .limited: return "GitHub’s request limit was reached. Try again later."
        case .service: return "GitHub didn’t return a usable commit history. Try again later."
        case .storage: return "Couldn’t access LeetBoard’s storage. Unlock your iPhone and try again."
        case .tooMany: return "Too many commits to sync safely. Use a dedicated NeetCode repository."
        }
    }
}

struct Repository: Codable, Equatable {
    let name: String
    static let onDevice = Repository()
    private init() { name = "" }

    static func fromSetup(_ input: String) throws -> Repository {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return try Repository(value.contains("/") ? value : value + "/neetcode-submissions")
    }

    init(_ input: String) throws {
        var value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("https://github.com/") { value.removeFirst("https://github.com/".count) }
        if value.hasSuffix("/") { value.removeLast() }
        if value.hasSuffix(".git") { value.removeLast(4) }
        guard value.wholeMatch(of: #/[A-Za-z0-9][A-Za-z0-9-]{0,38}\/[a-zA-Z0-9._-]{1,100}/#) != nil,
              !value.hasSuffix("/."), !value.hasSuffix("/..") else { throw SyncError.invalidRepo }
        name = value
    }
}

struct GitHub {
    struct Record: Decodable {
        struct Commit: Decodable {
            struct Author: Decodable { let date: Date }
            let author: Author
            let message: String
        }
        let commit: Commit
    }

    typealias Transport = (URLRequest) async throws -> (Data, URLResponse)
    private static let session = URLSession(configuration: .ephemeral)
    let transport: Transport

    init(transport: @escaping Transport = { request in
        try await GitHub.session.data(for: request)
    }) { self.transport = transport }

    func fetch(_ repo: Repository, token: String?, now: Date = .now,
               calendar: Calendar = .current, otherSolves: [Solve] = [],
               acceptedSince: Date? = nil) async throws -> History {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var solves = [Solve]()
        var ignored = false
        let iso = ISO8601DateFormatter()
        var end = now
        // Cover the entire small widget. Fetch earlier windows only for an unbroken streak.
        var requests = 0
        while true {
            let start = calendar.date(byAdding: .day, value: 1 - Month.gridCapacity, to: calendar.startOfDay(for: end))!
            var page = 1
            while true {
                try Task.checkCancellation()
                requests += 1
                guard requests <= 50 else { throw SyncError.tooMany }
                var url = URLComponents(string: "https://api.github.com/repos/\(repo.name)/commits")!
                url.queryItems = [
                    URLQueryItem(name: "since", value: iso.string(from: start)),
                    URLQueryItem(name: "until", value: iso.string(from: end)),
                    URLQueryItem(name: "per_page", value: "100"),
                    URLQueryItem(name: "page", value: String(page))
                ]
                var request = URLRequest(url: url.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 18)
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                request.setValue("LeetBoard-iOS", forHTTPHeaderField: "User-Agent")
                if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
                let (data, response) = try await transport(request)
                guard let http = response as? HTTPURLResponse else { throw SyncError.service }
                switch http.statusCode {
                case 200: break
                case 401: throw SyncError.credentials
                case 403 where http.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0": throw SyncError.limited
                case 403: throw SyncError.access
                case 404: throw SyncError.missing
                case 409 where String(decoding: data, as: UTF8.self).contains("Repository is empty"):
                    return History(solves: [], synced: now, ignoredImports: false)
                case 429: throw SyncError.limited
                default: throw SyncError.service
                }
                guard let records = try? decoder.decode([Record].self, from: data) else { throw SyncError.service }
                for record in records {
                    let message = record.commit.message
                    if message.hasPrefix("Bulk sync:") { ignored = true }
                    if let solve = Solve(message: message, date: record.commit.author.date) { solves.append(solve) }
                }
                if records.count < 100 { break }
                page += 1
            }
            // A streak can alternate between LeetCode, imports and GitHub.
            let eligible = solves.filter { $0.date >= (acceptedSince ?? .distantPast) }
            let window = Month(eligible + otherSolves, now: end, calendar: calendar)
            let required = Month.gridCapacity - (end == now && window.today.count == 0 ? 1 : 0)
            if window.streak < required || start <= (acceptedSince ?? .distantPast) { break }
            end = start.addingTimeInterval(-1)
        }
        return History(solves: solves, synced: now, ignoredImports: ignored)
    }
}
