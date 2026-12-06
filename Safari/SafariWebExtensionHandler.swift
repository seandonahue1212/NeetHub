import SafariServices
import WidgetKit

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let input = (context.inputItems.first as? NSExtensionItem)?.userInfo
        let message = input?[SFExtensionMessageKey] as? [String: Any] ?? [:]
        let profile = (input?[SFExtensionProfileKey] as? UUID)?.uuidString ?? "default"
        Task {
            let reply = NSExtensionItem()
            do {
                reply.userInfo = [SFExtensionMessageKey: try await handle(message, profile: profile)]
            } catch {
                reply.userInfo = [SFExtensionMessageKey: ["error": error.localizedDescription]]
            }
            context.completeRequest(returningItems: [reply])
        }
    }

    private func handle(_ message: [String: Any], profile: String) async throws -> [String: Any] {
        let account = Storage.connection
        guard let tab = message["tab"] as? String, !tab.isEmpty,
              let action = message["action"] as? String,
              var request = Storage.safariRequest,
              request.authorize(tab: profile + "/" + tab, marker: message["marker"] as? String,
                                account: account?.id) else { return ["active": false] }

        if action == "check" {
            if request != Storage.safariRequest { try Storage.saveRequest(request) }
            return ["active": true, "request": request.id.uuidString,
                    "local": account?.localOnly == true, "requiresRepo": account?.localOnly == false]
        }
        guard action == "save", request == Storage.safariRequest,
              message["request"] as? String == request.id.uuidString,
              let data = message["report"] as? [String: Any] else { return ["active": false] }
        let report = try ActivityReport(data)
        guard account?.localOnly != true || report.repository == nil else {
            throw ActivityReport.Failure.differentAccount
        }
        try await Storage.importActivity(report, expected: account, request: request)
        Storage.endRequest(request.id)
        WidgetCenter.shared.reloadAllTimelines()
        return ["saved": report.rows.count, "sync": Storage.connection?.canSync == true]
    }
}
