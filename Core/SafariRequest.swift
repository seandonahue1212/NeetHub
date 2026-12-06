import Foundation

/// A short-lived request created by the app. Only the Safari tab opened with
/// this request can resume it through sign-in redirects or save a result.
struct SafariRequest: Codable, Equatable {
    let id: UUID
    let accountID: UUID?
    let expires: Date
    private(set) var tab: String?

    init(accountID: UUID?, now: Date = .now) {
        id = UUID()
        self.accountID = accountID
        expires = now.addingTimeInterval(30 * 60)
    }

    // A distinct page on each attempt prevents Safari from reusing a tab and
    // doing only a fragment change. The request ID stays out of HTTP requests.
    var url: URL {
        let attempt = Int(expires.timeIntervalSince1970 * 1000)
        return URL(string: "https://neetcode.io/?neethub=\(attempt)#neethub-import=" + id.uuidString)!
    }

    mutating func authorize(tab sender: String, marker: String?, account: UUID?, now: Date = .now) -> Bool {
        guard !sender.isEmpty, now < expires, account == accountID else { return false }
        if let marker, marker != id.uuidString { return false }
        if tab == nil {
            guard marker != nil else { return false }
            tab = sender
        }
        return tab == sender
    }
}
