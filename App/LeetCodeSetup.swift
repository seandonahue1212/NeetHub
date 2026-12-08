import SwiftUI
import WidgetKit

struct LeetCodeSetup: View {
    let account: Connection?
    let completed: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var busy = false
    @State private var error: String?
    @State private var confirming = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                if let account, let user = account.leetCodeUser {
                    Section {
                        Label(user, systemImage: "checkmark.circle.fill").foregroundStyle(.tint)
                        Text("New accepted submissions sync automatically. Each problem counts once per site per day.")
                    } header: { Text("Connected profile") }
                    Section {
                        Text("Sign in to this profile in Safari and open Submissions. Tap Share → LeetBoard, then confirm the import.")
                        Link("Open LeetCode submissions", destination: URL(string: "https://leetcode.com/submissions/")!)
                    } header: { Text("Import older solves") } footer: {
                        Text("LeetBoard reads accepted problem IDs and times. Your solution code stays on LeetCode.")
                    }
                    Button("Disconnect LeetCode", role: .destructive) { confirming = true }
                        .confirmationDialog("Remove this profile and its synced solves from LeetBoard? NeetCode and manual imports will stay.", isPresented: $confirming, titleVisibility: .visible) {
                            Button("Disconnect LeetCode", role: .destructive) {
                                do { try Storage.disconnectLeetCode(account); finish() }
                                catch { self.error = error.localizedDescription }
                            }
                        }
                } else {
                    Section {
                        TextField("Username or profile URL", text: $name)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .focused($focused).submitLabel(.go).onSubmit { connect() }
                    } header: { Text("Public LeetCode profile") } footer: {
                        Text("No password needed. LeetBoard starts with up to 20 recent accepted submissions and keeps the ones it sees. You can import older solves from Safari after connecting.")
                    }
                    Section {
                        Button(action: connect) {
                            HStack {
                                if busy { ProgressView() }
                                Text(busy ? "Checking profile…" : "Connect LeetCode").bold()
                            }.frame(maxWidth: .infinity)
                        }.disabled(busy || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    } footer: {
                        Text("Each accepted problem counts once per site per local day. Solving it on both sites adds two contributions.")
                    }
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("LeetCode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) {
                Button(account?.leetCodeUser == nil ? "Cancel" : "Done") { dismiss() }.disabled(busy)
            } }
            .interactiveDismissDisabled(busy)
        }
    }

    private func connect() {
        guard !busy else { return }
        error = nil
        focused = false
        busy = true
        Task {
            defer { busy = false }
            do {
                let feed = try await LeetCode().fetch(name)
                try Storage.connectLeetCode(feed, expected: account)
                finish()
            } catch { self.error = error.localizedDescription }
        }
    }

    private func finish() {
        WidgetCenter.shared.reloadAllTimelines()
        completed()
    }
}
