import SafariServices
import SwiftUI
import WidgetKit

struct GoogleImport: View {
    let account: Connection?
    let completed: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var enabled: Bool?
    @State private var openingSettings = false
    @State private var request: SafariRequest?
    @State private var error: String?
    @State private var setup = false
    @State private var otherOptions = false
    private var identifier: String { (Bundle.main.bundleIdentifier ?? "") + ".safari" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Import with Google").font(.system(.largeTitle, design: .rounded, weight: .bold))
                        if account?.canSync == true {
                            Label("GitHub sync is on", systemImage: "checkmark.circle.fill")
                                .font(.headline).foregroundStyle(.tint)
                            Text("New accepted solves already update your widget. Import once to fill in older dates.")
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Bring in past accepted solves from your NeetCode account. No Safari extension required.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    if enabled == true && request?.route != .shareSettings && request?.route != .shareActivity {
                        step("safari", "Automatic import is available", "LeetBoard Import is already enabled. Sign in with Google if asked, then keep the tab open until you see the saved count.")
                        launchButton(automatic: true)
                        Button("Use one Safari share instead") { start(automatic: false) }
                    } else {
                        step("1.circle", "Open NeetCode in Safari", account?.localOnly == true
                             ? "Sign in with Google if asked. Wait for Daily Activity to load."
                             : "Use Google if asked. Wait for your GitHub repository and Accepted Only to appear.")
                        step("2.circle", "Tap Share → LeetBoard", "One share covers all available dates. Look under More if needed. Keep the sheet open while the import finishes.")
                        launchButton(automatic: false)
                        if account == nil {
                            Button("Use an existing GitHub sync only") { setup = true }
                                .frame(maxWidth: .infinity)
                            Text("With a public sync repository you can skip Safari and sign-in. Only dated commits from your confirmed Accepted Only period count.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if let error { Text(error).font(.callout).foregroundStyle(.secondary) }
                    DisclosureGroup("Other import options", isExpanded: $otherOptions) {
                        VStack(alignment: .leading, spacing: 14) {
                            if account == nil {
                                Text("No GitHub sync? Import privately from Daily Activity using Share → LeetBoard. Connect GitHub later for automatic updates.")
                                Button("Open Daily Activity") { start(automatic: false, local: true) }
                            }
                            Text("To skip the Share sheet, enable LeetBoard Import and allow neetcode.io. You can disable it after importing.")
                            if #available(iOS 26.2, *) {
                                Button("Open extension settings") {
                                    openingSettings = true
                                    SFSafariSettings.openExtensionsSettings(forIdentifiers: [identifier]) { failure in
                                        if failure != nil { openingSettings = false; error = instructions }
                                    }
                                }
                            } else {
                                Text(instructions)
                                Button("Start automatic import") { start(automatic: true) }
                            }
                        }.font(.callout).padding(.top, 10)
                    }
                    Text("Imports stay on this iPhone. LeetBoard never asks for your Google password or publishes your past solutions.")
                        .font(.footnote).foregroundStyle(.secondary)
                }.frame(maxWidth: 520, alignment: .leading).padding(24)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .sheet(isPresented: $setup, onDismiss: {
            if Storage.connection != account { completed() }
        }) {
            Setup(account: account) {
                WidgetCenter.shared.reloadAllTimelines()
                setup = false
            }
        }
        .task(id: phase) {
            guard phase == .active else { return }
            if Storage.connection != account { completed(); return }
            if #available(iOS 26.2, *) {
                let state = try? await SFSafariExtensionManager.stateOfExtension(withIdentifier: identifier)
                guard !Task.isCancelled else { return }
                enabled = state?.isEnabled
                if openingSettings {
                    if enabled == true { start(automatic: true) }
                    else { error = instructions }
                }
                openingSettings = false
            }
        }
        .onDisappear { if let request { Storage.endRequest(request.id) } }
    }

    private var instructions: String { "Go to Settings → Apps → Safari → Extensions → LeetBoard Import. On iOS 17, Safari is directly under Settings." }

    private func step(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title2).foregroundStyle(.tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private func launchButton(automatic: Bool) -> some View {
        Button { start(automatic: automatic) } label: {
            Label(automatic ? "Start automatic import" : "Open NeetCode in Safari", systemImage: "safari")
                .frame(maxWidth: .infinity)
        }.buttonStyle(.borderedProminent).controlSize(.large)
    }

    private func start(automatic: Bool, local: Bool = false) {
        guard Storage.connection == account else { completed(); return }
        let route: SafariRequest.Route = automatic ? .webExtension :
            (local || account?.localOnly == true ? .shareActivity : .shareSettings)
        let next = SafariRequest(accountID: account?.id, route: route)
        do {
            try Storage.saveRequest(next)
            error = nil
            request = next
            openURL(next.url) { opened in
                if !opened { error = "Couldn’t open NeetCode. Check Safari and try again." }
            }
        } catch { self.error = error.localizedDescription }
    }
}
