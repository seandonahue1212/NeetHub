import Foundation

/// A short-lived request created by the app for one of two separate Safari routes.
struct SafariRequest: Codable, Equatable {
    enum Route: String, Codable { case webExtension, shareSettings, shareActivity }
    let route: Route
    let id: UUID
    let accountID: UUID?
    let expires: Date
    private(set) var tab: String?

    init(accountID: UUID?, route: Route = .webExtension, now: Date = .now) {
        self.route = route
        id = UUID()
        self.accountID = accountID
        expires = now.addingTimeInterval(30 * 60)
    }

    // A distinct page on each attempt prevents Safari from reusing a tab and
    // doing only a fragment change. The request ID stays out of HTTP requests.
    var url: URL {
        if route == .shareSettings { return URL(string: "https://neetcode.io/profile/github#github-integration")! }
        if route == .shareActivity {
            let today = HistoricalSolve.dayString(.now, zone: TimeZone(secondsFromGMT: 0)!)
            return URL(string: "https://neetcode.io/activity/" + today)!
        }
        let attempt = Int(expires.timeIntervalSince1970 * 1000)
        return URL(string: "https://neetcode.io/?leetboard=\(attempt)#leetboard-import=" + id.uuidString)!
    }

    func matchesShare(account: UUID?, hasRepository: Bool, started: Date, now: Date = .now) -> Bool {
        guard accountID == account, now < expires, started >= expires.addingTimeInterval(-1800),
              started <= now else { return false }
        return hasRepository ? route == .shareSettings : route == .shareActivity
    }

    mutating func authorize(tab sender: String, marker: String?, account: UUID?, now: Date = .now) -> Bool {
        guard route == .webExtension, !sender.isEmpty, now < expires, account == accountID else { return false }
        if let marker, marker != id.uuidString { return false }
        if tab == nil {
            guard marker != nil else { return false }
            tab = sender
        }
        return tab == sender
    }
}
