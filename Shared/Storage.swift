import AppIntents
import Foundation
import Security

struct Connection: Codable, Equatable {
    let id: UUID
    let repo: Repository
    let usesToken: Bool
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
    static func history(_ account: Connection) -> History? { read(account.id.uuidString) }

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
        }
    }

    static func connect(_ repo: Repository, token: String?, history: History) throws {
        let old = connection
        let account = Connection(id: UUID(), repo: repo, usesToken: token != nil)
        if let token {
            var q = query(account)
            q[kSecValueData as String] = Data(token.utf8)
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else { throw SyncError.storage }
        }
        do {
            try write(history, file: account.id.uuidString)
            try write(account, file: "connection.json")
        } catch {
            clear(account)
            throw error
        }
        if let old { clear(old) }
    }

    static func disconnect() throws {
        guard let account = connection, let folder else { throw SyncError.storage }
        try FileManager.default.removeItem(at: folder.appendingPathComponent("connection.json"))
        clear(account)
    }

    static func refresh(_ account: Connection) async throws -> History {
        let result = try await GitHub().fetch(account.repo, token: token(account))
        try Task.checkCancellation()
        guard connection == account else { throw CancellationError() }
        if let cached = history(account), cached.synced > result.synced { return cached }
        try write(result, file: account.id.uuidString)
        return result
    }
}

// WidgetKit reloads the tapped widget after perform() returns. Finish the write first,
// so the timeline provider can render the fresh cache without a second GitHub call.
struct RefreshNeetHubIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh NeetHub"
    static var isDiscoverable: Bool { false }
    static var openAppWhenRun: Bool { false }

    func perform() async throws -> some IntentResult {
        guard let account = Storage.connection else { return .result() }
        if RefreshPolicy.needsSync(Storage.history(account), at: .now, after: 3) {
            _ = try await Storage.refresh(account)
        }
        return .result()
    }
}
