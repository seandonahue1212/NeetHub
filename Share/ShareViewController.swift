import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WidgetKit

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        let type = UTType.propertyList.identifier
        let provider = items.flatMap { $0.attachments ?? [] }.first { $0.hasItemConformingToTypeIdentifier(type) }
        let controller = UIHostingController(rootView: SharedHistory(provider: provider) { [weak self] in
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
    let provider: NSItemProvider?
    let finish: () -> Void
    @State private var account = Storage.connection
    @State private var report: ActivityReport?
    @State private var individual: ImportPlan?
    @State private var error: String?
    @State private var saving = false
    @State private var saved = false
    @State private var requested = false

    var body: some View {
        NavigationStack {
            Group {
                if saved {
                    ContentUnavailableView("NeetHub is ready", systemImage: "checkmark.circle.fill",
                        description: Text(report?.repository == nil
                            ? "Your accepted history is saved on this iPhone. Open NeetHub to see your calendar."
                            : "Your history is saved. New accepted solves will sync from GitHub. Add the NeetHub widget from your Home Screen."))
                } else if let report {
                    confirmation(report)
                } else if let error {
                    ContentUnavailableView("Couldn’t import", systemImage: "calendar.badge.exclamationmark",
                                           description: Text(error))
                } else if let account, let individual {
                    ImportReview(account: account, plan: individual) { _ in finish() }
                } else {
                    VStack(spacing: 16) {
                        ProgressView()
                        Text("Reading NeetCode activity").font(.headline)
                        Text("Keep this sheet open while NeetHub checks each day for accepted results. Long histories take more time.")
                            .multilineTextAlignment(.center).foregroundStyle(.secondary)
                    }.padding(32)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(saved ? "Done" : "Close") { finish() }.disabled(saving)
                }
            }
            .interactiveDismissDisabled(saving)
        }
        .tint(Color(red: 0.05, green: 0.50, blue: 0.39))
        .onAppear {
            guard !requested else { return }
            guard let provider else { error = "Share the NeetCode website from Safari."; return }
            requested = true
            provider.loadItem(forTypeIdentifier: UTType.propertyList.identifier, options: nil) { item, _ in
                let data = (item as? NSDictionary)?[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any]
                Task { @MainActor in receive(data ?? [:]) }
            }
        }
    }

    @MainActor private func receive(_ data: [String: Any]) {
        do {
            switch data["kind"] as? String {
            case "activity":
                let result = try ActivityReport(data)
                if let account, !account.localOnly, account.repo.name.lowercased() != result.repository?.name.lowercased() {
                    throw ActivityReport.Failure.differentAccount
                }
                report = result
                // Choosing NeetHub in Safari completes an import explicitly started in the app.
                // Keep the review for unrelated shares, empty scans and ambiguous one-day results.
                if let request = Storage.safariRequest, result.days > 1, !result.rows.isEmpty,
                   request.matchesShare(account: account?.id, hasRepository: result.repository != nil,
                                        started: result.start) {
                    save(result, request: request)
                }
            case "error":
                if ["filter","repository"].contains(data["reason"] as? String ?? "") {
                    throw ActivityReport.Failure.filter
                }
                throw ActivityReport.Failure.incomplete
            default:
                guard let account, let slug = data["slug"] as? String, HistoricalSolve.problem(slug) == slug,
                      let dates = data["dates"] as? [String], !dates.isEmpty else {
                    error = "Open NeetCode’s GitHub settings in Safari, sign in and share that page to import all your accepted solves."
                    return
                }
                let text = dates.prefix(1000).compactMap { value -> String? in
                    guard value.count < 40, value.rangeOfCharacter(from: .newlines) == nil,
                          !value.contains(","), !value.contains("\t") else { return nil }
                    return slug + "," + value + ",Accepted"
                }.joined(separator: "\n")
                individual = ImportPlan(text: text, existing: Storage.history(account)?.solves ?? [])
            }
        } catch { self.error = error.localizedDescription }
    }

    @MainActor private func save(_ result: ActivityReport, request: SafariRequest? = nil) {
        guard !saving else { return }
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                try await Storage.importActivity(result, expected: account, request: request)
                if let request { Storage.endRequest(request.id) }
                WidgetCenter.shared.reloadAllTimelines()
                saved = true
                if request != nil { finish() }
            } catch { self.error = error.localizedDescription }
        }
    }

    private func confirmation(_ result: ActivityReport) -> some View {
        List {
            Section {
                Label("Accepted only", systemImage: "checkmark.seal.fill").foregroundStyle(.tint)
                Text(result.rows.count == 1 ? "1 accepted solve" : "\(result.rows.count) accepted solves")
                    .font(.system(.title, design: .rounded, weight: .bold))
                if result.days == 1 {
                    Text("NeetCode listed only today. If you expected older dates, reload the page and share again.")
                } else {
                    Text("Checked \(result.days) UTC dates. Each problem counts once per local day.")
                }
                if let first = result.rows.last, let last = result.rows.first {
                    Text(first.day + " – " + last.day).foregroundStyle(.secondary)
                }
            }
            Section {
                if let repo = result.repository {
                    Label(repo.name, systemImage: "arrow.triangle.2.circlepath")
                    Text("NeetHub will check this repository for new solves. Keep Auto-commit and Accepted Only enabled.")
                } else {
                    Label("On this iPhone only", systemImage: "iphone")
                }
            } footer: {
                Text("Past results stay on your iPhone. Your solution code and GitHub history won’t change.")
            }
            if let error { Text(error).foregroundStyle(.red) }
            Section {
                Button { save(result) } label: {
                    HStack {
                        if saving { ProgressView() }
                        Text(saving ? "Saving…" : (account == nil ? "Finish setup" : "Import history")).bold()
                    }.frame(maxWidth: .infinity)
                }.disabled(saving)
            }
        }.navigationTitle("NeetHub").navigationBarTitleDisplayMode(.inline)
    }
}
