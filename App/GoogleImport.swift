import SafariServices
import SwiftUI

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
    private var identifier: String { (Bundle.main.bundleIdentifier ?? "") + ".safari" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Image(systemName: "safari").font(.system(size: 42)).foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Import with Google").font(.system(.largeTitle, design: .rounded, weight: .bold))
                        Text("Sign in to NeetCode in Safari. NeetHub saves accepted solves on this iPhone automatically.")
                            .foregroundStyle(.secondary)
                    }
                    step(enabled == true ? "checkmark.circle.fill" : "1.circle",
                         enabled == true ? "NeetHub Import is on" : "Turn on NeetHub Import",
                         "Allow access to neetcode.io in Safari’s extension settings. You can turn it off after the import.")
                    if enabled != true {
                        if #available(iOS 26.2, *) {
                            Button("Open extension settings") {
                                openingSettings = true
                                SFSafariSettings.openExtensionsSettings(forIdentifiers: [identifier]) { failure in
                                    if failure != nil { openingSettings = false; error = instructions }
                                }
                            }.buttonStyle(.bordered).controlSize(.large)
                        } else {
                            Text(instructions).font(.callout)
                        }
                    }
                    step("2.circle", "Sign in with Google", "Keep the Safari tab open until NeetHub shows how many solves it saved. If you’re signed in already, the import starts right away.")
                    if let error { Text(error).font(.callout).foregroundStyle(.secondary) }
                    Button(action: start) {
                        Text(request == nil ? "Open NeetCode in Safari" : "Restart import in Safari")
                            .frame(maxWidth: .infinity)
                    }.buttonStyle(.borderedProminent).controlSize(.large).disabled(enabled == false)
                    if request != nil {
                        Text("No progress in Safari? Check that neetcode.io is set to Allow. If another browser opened, copy the full link into Safari.").font(.callout)
                    }
                    Text("NeetHub checks activity only for an import you start. Your Google password stays with Google. Future updates use your existing Accepted Only GitHub sync.")
                        .font(.footnote).foregroundStyle(.secondary)
                }.frame(maxWidth: 520, alignment: .leading).padding(24)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .task(id: phase) {
            guard phase == .active else { return }
            if Storage.connection != account { completed(); return }
            if #available(iOS 26.2, *) {
                let state = try? await SFSafariExtensionManager.stateOfExtension(withIdentifier: identifier)
                guard !Task.isCancelled else { return }
                enabled = state?.isEnabled
                if openingSettings {
                    if enabled == true { start() }
                    else { error = instructions }
                }
                openingSettings = false
            }
        }
        .onDisappear { if let request { Storage.endRequest(request.id) } }
    }

    private var instructions: String { "Go to Settings → Apps → Safari → Extensions → NeetHub Import. On iOS 17, Safari is directly under Settings." }

    private func step(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title2).foregroundStyle(.tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private func start() {
        guard Storage.connection == account else { completed(); return }
        let next = SafariRequest(accountID: account?.id)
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
