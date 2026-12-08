import SwiftUI

struct Setup: View {
    @Environment(\.dismiss) private var dismiss
    let account: Connection?
    let saved: () -> Void
    @State private var name = ""
    @State private var token = ""
    @State private var busy = false
    @State private var error: String?
    @State private var confirm = false
    @State private var keepToken = false
    @State private var advanced = false
    @State private var confirmed = false
    @State private var cutoff = Date.now

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Connect GitHub on NeetCode, turn on auto-commit and choose Accepted Only.")
                    Link("Open NeetCode settings", destination: URL(string: "https://neetcode.io/profile/github")!)
                    Text("NeetCode’s standard sync publishes your solution code to a public repository. Skip Sync All Now. You can add older dates privately in LeetBoard.")
                        .font(.footnote).foregroundStyle(.secondary)
                } header: { Text("1. Set up future solves") }
                Section {
                    TextField("GitHub username or repo URL", text: $name)
                        .accessibilityLabel("GitHub username or repository")
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onChange(of: name) { _, value in
                            if value != account?.repo.name {
                                keepToken = false
                                if account?.localOnly == false { confirmed = false; cutoff = .now }
                            }
                        }
                    if let repo = try? Repository.fromSetup(name) {
                        Text(repo.name).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                } header: { Text("2. Find your repository") } footer: {
                    Text("Enter your GitHub username to use neetcode-submissions. If you renamed it, paste its GitHub link or enter owner/name.")
                }
                Section {
                    Toggle("I enabled Accepted only", isOn: $confirmed)
                        .onChange(of: confirmed) { _, enabled in
                            if enabled && account?.acceptedSince == nil { cutoff = .now }
                        }
                    if confirmed {
                        DatePicker("Count from", selection: $cutoff, in: ...Date.now)
                    }
                } header: { Text("3. Confirm the filter") } footer: {
                    Text("GitHub omits verdicts. Choose when Accepted only began. Leave the time at now if unsure. Earlier commits are excluded. Turn this off if you switch to all attempts.")
                }
                Section {
                    DisclosureGroup("Private repository", isExpanded: $advanced) {
                        if keepToken {
                            Button("Replace or remove saved token") { keepToken = false }
                        } else {
                            SecureField("Token for private repositories", text: $token)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                        }
                        Link("Create a fine-grained token", destination: URL(string: "https://github.com/settings/personal-access-tokens/new")!)
                    }
                } footer: {
                    if advanced {
                        Text("Public repositories work without a token. For a private one, select just that repository and give Contents read-only access. The token stays in your device’s Keychain.")
                    }
                }
                if let error { Section { Text(error).foregroundStyle(.red) } }
                Section {
                    Button {
                        busy = true
                        Task { await save() }
                    } label: {
                        HStack {
                            if busy { ProgressView() }
                            Text(busy ? "Checking GitHub…" : (account?.localOnly != false ? "Connect and sync" : (confirmed ? "Save and sync" : "Pause GitHub counting")))
                        }.frame(maxWidth: .infinity)
                    }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                           || (!confirmed && (account?.canSync != true || name != account?.repo.name)))
                }
                if let account, !account.localOnly {
                    Section {
                        Button("Disconnect repository", role: .destructive) { confirm = true }
                            .confirmationDialog(account.leetCodeUser != nil ? "Disconnect GitHub? Your LeetCode history and manual imports will stay on this iPhone." : "Disconnect and remove all imported solves, the cached history and token from this iPhone?", isPresented: $confirm, titleVisibility: .visible) {
                                Button("Disconnect", role: .destructive) {
                                    do { try Storage.disconnect(); saved() }
                                    catch { self.error = error.localizedDescription }
                                }
                            }
                    }
                }
            }
            .disabled(busy)
            .interactiveDismissDisabled(busy)
            .navigationTitle("GitHub sync")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(busy) } }
            .onAppear {
                name = account?.repo.name ?? ""
                confirmed = account?.acceptedSince != nil
                cutoff = account?.acceptedSince ?? .now
                advanced = account?.usesToken == true
                keepToken = account?.usesToken == true
            }
        }
    }

    @MainActor private func save() async {
        defer { busy = false }
        error = nil
        do {
            let repo = try Repository.fromSetup(name)
            if !confirmed, let account, account.repo == repo, account.canSync {
                try Storage.pauseFilter(account)
                saved()
                return
            }
            guard confirmed else { return }
            let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
            var secret = trimmed.isEmpty ? nil : trimmed
            if keepToken, let account, repo == account.repo { secret = try Storage.token(account) }
            let result = try await GitHub().fetch(repo, token: secret)
            try Storage.connect(repo, token: secret, history: result, acceptedSince: cutoff)
            token = ""
            saved()
        } catch { self.error = error.localizedDescription }
    }
}
