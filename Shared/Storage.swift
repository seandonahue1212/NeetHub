import AppIntents
import Foundation
import Security

struct Connection: Codable, Equatable {
    let id: UUID
    let repo: Repository
    let usesToken: Bool
    var acceptedSince: Date?
    var lastBackfill: Date?
    var leetCodeUser: String?
    var canRefresh: Bool { canSync || leetCodeUser != nil }
    var canSync: Bool { !localOnly && acceptedSince != nil }
    var localOnly: Bool { repo == .onDevice }
    var archive: String { id.uuidString + "-history.json" }
}

enum Storage {
    static let group = Bundle.main.object(forInfoDictionaryKey: "SharedGroup") as! String
    static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    }

    static func read<T: Decodable>(_ file: String) -> T? {
        guard let url = folder?.appendingPathComponent(file),
              let bytes = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: bytes)
    }

    private static func write<T: Encodable>(_ item: T, file: String) throws {
        guard let url = folder?.appendingPathComponent(file) else { throw SyncError.storage }
        try JSONEncoder().encode(item).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static var connection: Connection? { read("connection.json") }
    static func imports(_ account: Connection) -> [HistoricalSolve] { read(account.archive) ?? [] }

    // The network cache can be replaced at any time. Keep personal history separate.
    static func history(_ account: Connection) -> History? {
        guard let remote: History = read(account.id.uuidString) else { return nil }
        let local = imports(account).compactMap { $0.solve() }
        let feed = leetCode(account)
        let last = feed?.synced ?? (account.leetCodeUser == nil ? remote.synced : .distantPast)
        let combined = remote.acceptedCommits(since: account.acceptedSince) + local + (feed?.solves ?? [])
        return History(solves: combined, synced: account.canSync ? min(remote.synced, last) : last,
                       ignoredImports: remote.ignoredImports)
    }

    static func startLocal() throws {
        guard connection == nil else { throw SyncError.storage }
        try connect(.onDevice, token: nil, history: History(solves: [], synced: .now, ignoredImports: false))
    }

    static func editImports(_ account: Connection, change: (inout [HistoricalSolve]) -> Void) throws {
        guard let url = folder?.appendingPathComponent(account.archive) else { throw SyncError.storage }
        var failure: NSError?
        var result: Result<Void, Error>?
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &failure) { _ in
            result = Result {
                guard connection == account else { throw SyncError.storage }
                var rows: [HistoricalSolve] = []
                if FileManager.default.fileExists(atPath: url.path) {
                    rows = try JSONDecoder().decode([HistoricalSolve].self, from: Data(contentsOf: url))
                }
                change(&rows)
                try write(rows, file: account.archive)
            }
        }
        if let failure { throw failure }
        guard let result else { throw SyncError.storage }
        try result.get()
    }

    static func add(_ candidates: [HistoricalSolve], to account: Connection) throws -> Int {
        var added = 0
        try editImports(account) { rows in
            let remote: History? = read(account.id.uuidString)
            let solves = (remote?.acceptedCommits(since: account.acceptedSince) ?? []) + rows.compactMap { $0.solve() } + (leetCode(account)?.solves ?? [])
            var known = Set(solves.map { $0.problem.key + "|" + HistoricalSolve.dayString($0.date) })
            for row in candidates {
                guard let solve = row.solve(), solve.date <= Date.now else { continue }
                let key = row.key + "|" + HistoricalSolve.dayString(solve.date)
                if known.insert(key).inserted { rows.append(row); added += 1 }
            }
        }
        return added
    }

    private static func query(_ account: Connection) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         // Preserve previously saved GitHub credentials across app renames.
         kSecAttrService as String: "SolveGrid.GitHub",
         kSecAttrAccount as String: account.id.uuidString,
         kSecAttrAccessGroup as String: group]
    }

    static func token(_ account: Connection) throws -> String? {
        guard account.usesToken else { return nil }
        var q = query(account)
        q[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let bytes = result as? Data else { throw SyncError.credentials }
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func clear(_ account: Connection) {
        SecItemDelete(query(account) as CFDictionary)
        if let url = folder?.appendingPathComponent(account.id.uuidString) {
            try? FileManager.default.removeItem(at: url)
            if let folder { try? FileManager.default.removeItem(at: folder.appendingPathComponent(account.archive)) }
        }
    }

    static func importActivity(_ report: ActivityReport, expected: Connection?, request: SafariRequest? = nil) async throws {
        // Never move a scan into a different connected account.
        let repo = report.repository ?? .onDevice
        if let old = expected, !old.localOnly, old.repo.name.lowercased() != repo.name.lowercased() {
            throw ActivityReport.Failure.differentAccount
        }
        let secret = try expected.flatMap { try token($0) }
        let history: History
        if repo == .onDevice {
            history = History(solves: [], synced: .now, ignoredImports: false)
        } else {
            history = try await GitHub().fetch(repo, token: secret)
        }
        try Task.checkCancellation()
        if let request, safariRequest != request || request.expires <= Date.now { throw CancellationError() }
        guard connection == expected else { throw ActivityReport.Failure.differentAccount }
        try connect(repo, token: secret, history: history,
                    acceptedSince: report.repository == nil ? nil : (expected?.acceptedSince ?? report.start), report: report)
    }

    static func connect(_ repo: Repository, token: String?, history: History,
                        acceptedSince: Date? = nil, report: ActivityReport? = nil) throws {
        let old = connection
        let account = Connection(id: UUID(), repo: repo, usesToken: token != nil, acceptedSince: acceptedSince,
                                 lastBackfill: report?.start ?? (old?.localOnly == true || old?.repo == repo ? old?.lastBackfill : nil),
                                 leetCodeUser: old?.leetCodeUser)
        if let token {
            var q = query(account)
            q[kSecValueData as String] = Data(token.utf8)
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else { throw SyncError.storage }
        }
        do {
            var records: [HistoricalSolve] = []
            if let old, let folder {
                let source = folder.appendingPathComponent(old.archive)
                if FileManager.default.fileExists(atPath: source.path) {
                    records = try JSONDecoder().decode([HistoricalSolve].self, from: Data(contentsOf: source))
                    guard records.isEmpty || old.localOnly || repo == .onDevice || old.repo.name.lowercased() == repo.name.lowercased() else {
                        throw HistoryError.switchAccount
                    }
                }
            }
            if let report { records = report.merging(records) }
            if !records.isEmpty { try write(records, file: account.archive) }
            try write(history, file: account.id.uuidString)
            try write(account, file: "connection.json")
        } catch {
            clear(account)
            throw error
        }
        if let old { clear(old) }
    }

    static func pauseFilter(_ account: Connection) throws {
        guard connection == account else { throw SyncError.storage }
        var updated = account
        updated.acceptedSince = nil
        try write(updated, file: "connection.json")
    }

    static func confirmFilter(_ account: Connection, since date: Date) throws {
        guard connection == account, !account.localOnly, date <= .now else { throw SyncError.storage }
        var updated = account
        updated.acceptedSince = date
        try write(updated, file: "connection.json")
    }

    static func disconnect() throws {
        guard let account = connection, let folder else { throw SyncError.storage }
        if account.leetCodeUser != nil {
            try connect(.onDevice, token: nil, history: History(solves: [], synced: .now, ignoredImports: false))
        } else {
            try FileManager.default.removeItem(at: folder.appendingPathComponent("connection.json"))
            clear(account)
        }
    }

    private static func leetCode(_ account: Connection) -> LeetCodeFeed? {
        guard let name = account.leetCodeUser, let feed: LeetCodeFeed = read("leetcode.json"),
              feed.username == name else { return nil }
        return feed
    }

    static func connectLeetCode(_ feed: LeetCodeFeed, expected: Connection?) throws {
        guard connection == expected, expected?.leetCodeUser == nil else { throw LeetCode.Failure.mismatch }
        if expected == nil { try startLocal() }
        guard var account = connection else { throw SyncError.storage }
        account.leetCodeUser = feed.username
        try write(feed, file: "leetcode.json")
        try write(account, file: "connection.json")
    }

    static func disconnectLeetCode(_ account: Connection) throws {
        guard let folder, account == connection else { throw SyncError.storage }
        var updated = account
        updated.leetCodeUser = nil
        try write(updated, file: "connection.json")
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("leetcode.json"))
    }

    // Serialize read/merge/write across the widget, app and Share sheet. A
    // refresh must never replace the archive with only the most recent page.
    static func mergeLeetCode(_ feed: LeetCodeFeed, for account: Connection) throws {
        guard let url = folder?.appendingPathComponent("leetcode.json") else { throw SyncError.storage }
        var error: NSError?
        var result: Result<Void, Error>?
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &error) { _ in
            result = Result {
                guard account == connection, account.leetCodeUser?.lowercased() == feed.username.lowercased()
                else { throw LeetCode.Failure.mismatch }
                let previous = leetCode(account)
                if previous == nil && FileManager.default.fileExists(atPath: url.path) { throw SyncError.storage }
                try write(try previous?.merging(feed) ?? feed, file: "leetcode.json")
            }
        }
        if let error { throw error }
        guard let result else { throw SyncError.storage }
        try result.get()
    }

    private static func refreshGitHub(_ account: Connection) async throws {
        guard account.canSync else { return }
        let other = imports(account).compactMap { $0.solve() } + (leetCode(account)?.solves ?? [])
        let result = try await GitHub().fetch(account.repo, token: token(account), otherSolves: other,
                                               acceptedSince: account.acceptedSince)
        try Task.checkCancellation()
        guard connection == account else { throw CancellationError() }
        if let cached: History = read(account.id.uuidString), cached.synced > result.synced { return }
        try write(result, file: account.id.uuidString)
    }

    static func refresh(_ account: Connection) async throws -> History {
        async let github: Void = refreshGitHub(account)
        var failure: Error?
        if let name = account.leetCodeUser {
            do {
                let feed = try await LeetCode().fetch(name)
                try Task.checkCancellation()
                try mergeLeetCode(feed, for: account)
            } catch { failure = error }
        }
        do { try await github } catch { failure = error }
        if let failure { throw failure }
        guard account == connection, let cached = history(account) else { throw SyncError.storage }
        return cached
    }
}

// WidgetKit reloads the tapped widget after perform() returns. Finish the write first,
// so the timeline provider can render the fresh cache without a second GitHub call.
struct RefreshLeetBoardIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh LeetBoard"
    static var isDiscoverable: Bool { false }
    static var openAppWhenRun: Bool { false }

    func perform() async throws -> some IntentResult {
        guard let account = Storage.connection else { return .result() }
        if RefreshPolicy.needsSync(Storage.history(account), at: .now, after: 3) {
            _ = try? await Storage.refresh(account)
        }
        return .result()
    }
}

enum HistoryError: LocalizedError {
    case switchAccount
    var errorDescription: String? {
        "You have imported solves in this repository. Remove them or disconnect before switching repositories."
    }
}

extension Storage {
    private static let requestFile = "safari-import.json"
    static var safariRequest: SafariRequest? { read(requestFile) }

    static func saveRequest(_ request: SafariRequest) throws {
        try write(request, file: requestFile)
    }

    static func endRequest(_ id: UUID) {
        guard safariRequest?.id == id, let folder else { return }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(requestFile))
    }
}
