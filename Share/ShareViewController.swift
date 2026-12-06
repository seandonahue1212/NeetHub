import SwiftUI
import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        let type = UTType.propertyList.identifier
        guard let provider = items.flatMap({ $0.attachments ?? [] }).first(where: { $0.hasItemConformingToTypeIdentifier(type) })
        else { display(nil); return }
        provider.loadItem(forTypeIdentifier: type, options: nil) { [weak self] item, _ in
            let output = (item as? NSDictionary)?[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any]
            let slug = output?["slug"] as? String ?? ""
            let dates = output?["dates"] as? [String] ?? []
            let text = dates.prefix(1000).compactMap { value -> String? in
                guard HistoricalSolve.problem(slug) == slug, value.count < 40,
                      value.rangeOfCharacter(from: .newlines) == nil, !value.contains(",") else { return nil }
                return slug + "," + value + ",Accepted"
            }.joined(separator: "\n")
            Task { @MainActor in self?.display(text) }
        }
    }

    private func display(_ text: String?) {
        let controller = UIHostingController(rootView: SharedHistory(text: text) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        })
        addChild(controller)
        controller.view.frame = view.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(controller.view)
        controller.didMove(toParent: self)
    }
}

private struct SharedHistory: View {
    let text: String?
    let finish: () -> Void
    var body: some View {
        NavigationStack {
            Group {
                if let account = Storage.connection {
                    if let text, !text.isEmpty {
                        ImportReview(account: account,
                                     plan: ImportPlan(text: text, existing: Storage.history(account)?.solves ?? [])) { _ in finish() }
                    } else {
                        ContentUnavailableView("Open an accepted submission", systemImage: "calendar.badge.exclamationmark",
                            description: Text("In Safari, open a problem on NeetCode, tap Submissions, then open an Accepted result with a visible submission date. Share that page again, or enter the date in NeetHub."))
                    }
                } else {
                    ContentUnavailableView("Open NeetHub first", systemImage: "arrow.up.forward.app",
                        description: Text("Choose GitHub sync or on-device tracking, then share the submission again."))
                }
            }.toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", action: finish) } }
        }.tint(Color(red: 0.05, green: 0.50, blue: 0.39))
    }
}
