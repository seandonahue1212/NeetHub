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

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Link("Open NeetCode GitHub settings", destination: URL(string: "https://neetcode.io/profile/github")!)
                    Text("Enable auto-commit and choose “Accepted only”. Use the repository NeetCode creates for your solutions.")
                    Text("Bulk imports are skipped because they don’t include individual solve dates.")
                        .font(.footnote).foregroundStyle(.secondary)
                } header: { Text("NeetCode sync") }
                Section {
                    TextField("owner/repository", text: $name)
                        .accessibilityLabel("GitHub repository")
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onChange(of: name) { _, value in
                            if value != account?.repo.name { keepToken = false }
                        }
                    if keepToken {
                        Button("Replace or remove saved token") { keepToken = false }
                    } else {
                        SecureField("Token for private repositories", text: $token)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    Link("Create a fine-grained token", destination: URL(string: "https://github.com/settings/personal-access-tokens/new")!)
                } header: { Text("GitHub repository") } footer: {
                    Text("Public repositories work without a token. For a private one, select just that repository and give Contents read-only access. The token stays in your device’s Keychain.")
                }
                if let error { Section { Text(error).foregroundStyle(.red) } }
                Section {
                    Button {
                        busy = true
                        Task { await save() }
                    } label: {
                        HStack {
                            if busy { ProgressView() }
                            Text(busy ? "Checking GitHub…" : (account == nil ? "Connect and sync" : "Save and sync"))
                        }.frame(maxWidth: .infinity)
                    }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if account != nil {
                    Section {
                        Button("Disconnect repository", role: .destructive) { confirm = true }
                            .confirmationDialog("Remove the cached history and token from this device?", isPresented: $confirm, titleVisibility: .visible) {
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
            .navigationTitle("Repository")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(busy) } }
            .onAppear {
                name = account?.repo.name ?? ""
                keepToken = account?.usesToken == true
            }
        }
    }

    @MainActor private func save() async {
        defer { busy = false }
        error = nil
        do {
            let repo = try Repository(name)
            let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
            var secret = trimmed.isEmpty ? nil : trimmed
            if keepToken, let account, repo == account.repo { secret = try Storage.token(account) }
            let result = try await GitHub().fetch(repo, token: secret)
            try Storage.connect(repo, token: secret, history: result)
            token = ""
            saved()
        } catch { self.error = error.localizedDescription }
    }
}
