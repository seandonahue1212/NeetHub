import SwiftUI
import UniformTypeIdentifiers
import WidgetKit

struct HistoryHub: View {
    let account: Connection
    let firstRun: Bool
    let signIn: () -> Void
    let changed: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var records: [HistoricalSolve] = []
    @State private var path: [Route] = []
    @State private var message: String?
    @State private var remove: HistoricalSolve?
    @State private var error: String?
    @Environment(\.scenePhase) private var phase
    enum Route: Hashable { case manual, paste, archive, widget }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 9) {
                        Label(account.canSync ? "GitHub connected" : "On this iPhone", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.bold()).foregroundStyle(.tint)
                        Text(firstRun ? "Bring in past solves" : "Solve history")
                            .font(.system(.title, design: .rounded, weight: .bold))
                        Text(!account.canSync
                             ? "Add accepted solves privately. You can connect GitHub later in Settings."
                             : "New solves sync from GitHub. Add older accepted results here to fill in their original dates.")
                            .font(.callout).foregroundStyle(.secondary)
                    }.padding(.vertical, 5)
                }.listRowBackground(Color.clear).listRowInsets(.init(top: 0, leading: 0, bottom: 0, trailing: 0))
                if let message { Section { Label(message, systemImage: "checkmark.circle.fill").foregroundStyle(.tint) } }
                Section {
                    Button(action: signIn) {
                        Label("Import all from NeetCode", systemImage: "arrow.down.circle")
                            .font(.headline).padding(.vertical, 6)
                    }
                    option(.manual, "Add by date", "Use a problem link and a calendar day", "calendar.badge.plus")
                    option(.paste, "Import a list", "Paste rows or choose a text file", "doc.on.clipboard")
                } footer: {
                    Text("Each problem counts once per day. Imports stay on this device and never upload code.")
                }
                Section {
                    NavigationLink(value: Route.archive) {
                        Label("Imported solves", systemImage: "clock.arrow.circlepath")
                            .badge(records.count)
                    }
                    NavigationLink(value: Route.widget) { Label("Add the widget", systemImage: "square.grid.2x2") }
                }
            }
            .navigationTitle(firstRun ? "Finish setup" : "History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) {
                Button(firstRun && records.isEmpty ? "Skip for now" : "Done") { dismiss() }
            } }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .manual: HistoryEntry(account: account, manual: true, complete: added)
                case .paste: HistoryEntry(account: account, manual: false, complete: added)
                case .archive: archive
                case .widget: WidgetGuide()
                }
            }
            .onAppear { reload() }
            .onChange(of: phase) { _, phase in if phase == .active { reload() } }
            .confirmationDialog("Remove this imported solve?", isPresented: Binding(
                get: { remove != nil }, set: { if !$0 { remove = nil } }
            ), presenting: remove) { row in
                Button("Remove from this iPhone", role: .destructive) {
                    do {
                        try Storage.editImports(account) { rows in rows.removeAll { $0.id == row.id } }
                        reload()
                        WidgetCenter.shared.reloadAllTimelines()
                    } catch { self.error = error.localizedDescription }
                }
            } message: { row in Text(row.slug + " · " + row.day + "\nGitHub history stays unchanged.") }
            .alert("Couldn’t update history", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(error ?? "") }
        }
    }

    private func option(_ route: Route, _ title: String, _ note: String, _ symbol: String) -> some View {
        NavigationLink(value: route) {
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(note).font(.footnote).foregroundStyle(.secondary)
                }.padding(.vertical, 5)
            } icon: { Image(systemName: symbol) }
        }
    }

    private var archive: some View {
        List {
            if records.isEmpty {
                ContentUnavailableView("No imports yet", systemImage: "calendar", description: Text("Solves you add here will appear in this list, including dates older than the widget."))
            } else {
                Section {
                    ForEach(records) { item in
                        HistoryRow(row: item)
                            .swipeActions(allowsFullSwipe: false) {
                                Button("Remove", role: .destructive) { remove = item }
                            }
                    }
                } footer: { Text("To correct a date, swipe left to remove its entry, then add the correct date. Synced GitHub commits stay intact.") }
            }
        }.navigationTitle("Imported solves")
    }

    private func reload() {
        records = Storage.imports(account)
            .map { (date: $0.solve()?.date ?? .distantPast, row: $0) }
            .sorted { $0.date > $1.date }
            .map(\.row)
        changed()
    }
    private func added(_ count: Int) {
        reload()
        message = count == 1 ? "Added 1 solve" : "Added \(count) solves"
        path = []
    }
}

struct SafariGuide: View {
    var localOnly = false

    private var page: URL {
        let path = localOnly ? "activity/" + HistoricalSolve.dayString(.now, zone: TimeZone(secondsFromGMT: 0)!)
                             : "profile/github"
        return URL(string: "https://neetcode.io/" + path)!
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text(localOnly ? "Import your history" : "Set up once")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text(localOnly ? "Bring all your past accepted solves to this iPhone in one import."
                                   : "Import your accepted solves and keep the widget up to date with GitHub.")
                        .foregroundStyle(.secondary)
                }.padding(.vertical, 6)
            }.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            Section {
                Label("Open NeetCode in Safari. Sign in if prompted.", systemImage: "1.circle")
                if !localOnly {
                    Label("Connect GitHub if needed. Under Commit Settings, turn on Auto-commit and choose Accepted Only.", systemImage: "2.circle")
                }
                Label("On this page, tap Share → NeetHub. Look under More if needed. Leave the sheet open while it checks your dates.", systemImage: localOnly ? "2.circle" : "3.circle")
                Label("Confirm the summary once. You can then add the NeetHub widget to your Home Screen.", systemImage: localOnly ? "3.circle" : "4.circle")
            } footer: {
                if !localOnly {
                    Text("NeetCode publishes new solution code to a public GitHub repository. Skip Sync All Now. NeetHub imports past dates privately.")
                }
            }
            Section {
                Link(destination: page) {
                    Text(localOnly ? "Open Daily Activity" : "Open NeetCode settings")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 30)
                }
            } footer: {
                Text("If another browser opens, copy this link into Safari. Sign-in stays with NeetCode. NeetHub reads problem IDs, accepted times and the sync settings you share.")
            }
        }.navigationTitle("NeetCode").navigationBarTitleDisplayMode(.inline)
    }
}

private struct WidgetGuide: View {
    var body: some View {
        List {
            Section {
                Label("Touch and hold an empty area of your Home Screen.", systemImage: "1.circle")
                Label("Tap Edit, then Add Widget, or tap the plus button.", systemImage: "2.circle")
                Label("Search for NeetHub. Pick 7 or 16 weeks and tap Add Widget.", systemImage: "3.circle")
            }
        }.navigationTitle("Add the widget").navigationBarTitleDisplayMode(.inline)
    }
}

private struct HistoryEntry: View {
    let account: Connection
    let manual: Bool
    let complete: (Int) -> Void
    @State private var source = ""
    @State private var day = Date.now
    @State private var accepted = false
    @State private var plan: ImportPlan?
    @State private var reviewing = false
    @State private var files = false
    @State private var error: String?
    @FocusState private var editing: Bool

    var body: some View {
        Form {
            if manual {
                Section {
                    TextField("Paste a problem URL or ID", text: $source)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().focused($editing)
                    DatePicker("Accepted on", selection: $day, in: ...Date.now, displayedComponents: .date)
                    Toggle("NeetCode marked this Accepted", isOn: $accepted)
                } header: { Text("Accepted submission") } footer: {
                    Text("For Two Sum, paste its NeetCode link or enter two-integer-sum. Use the ID in the URL so the same solve from GitHub won’t count twice.")
                }
            } else {
                Section {
                    TextEditor(text: $source).focused($editing).frame(height: 145)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .font(.system(.callout, design: .monospaced)).accessibilityLabel("Accepted submissions")
                    Button("Choose a file", systemImage: "doc") { files = true }
                } header: { Text("Paste accepted solves") } footer: {
                    Text("Each row needs a problem URL or ID, a date, and the verdict Accepted. Separate fields with commas or tabs. Missing and other verdicts are skipped.")
                }
                Section("Examples") {
                    Text("binary-search,2025-08-14,Accepted\ntwo-integer-sum,2025-08-15T20:12:00Z,Accepted")
                        .font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                    Text("Dates can use YYYY-MM-DD, a timestamp with a time zone, or NeetCode’s MM/DD/YYYY HH:mm in your iPhone’s time zone.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let error { Text(error).foregroundStyle(.red) }
            Section {
                Button("Review dates") {
                    editing = false
                    error = nil
                    let text: String
                    if manual {
                        guard let slug = HistoricalSolve.problem(source) else { error = HistoricalSolve.Issue.problem.rawValue; return }
                        guard accepted else { return }
                        text = slug + "," + HistoricalSolve.dayString(day) + ",Accepted"
                    } else { text = source }
                    guard text.utf8.count <= 1_000_000, text.split(whereSeparator: \.isNewline).count <= 5000 else {
                        error = "Import up to 5,000 rows or 1 MB at a time."; return
                    }
                    plan = ImportPlan(text: text, existing: Storage.history(account)?.solves ?? [])
                    reviewing = true
                }.disabled((manual && !accepted) || source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .navigationTitle(manual ? "Add by date" : "Import a list").navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { editing = false } } }
        .navigationDestination(isPresented: $reviewing) {
            if let plan { ImportReview(account: account, plan: plan, done: complete) }
        }
        .fileImporter(isPresented: $files, allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText]) { selection in
            do {
                let url = try selection.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let file = try FileHandle(forReadingFrom: url)
                defer { try? file.close() }
                let data = try file.read(upToCount: 1_000_001) ?? Data()
                guard data.count <= 1_000_000, let raw = String(data: data, encoding: .utf8) else {
                    error = "Choose a UTF-8 text file up to 1 MB."; return
                }
                source = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\u{feff}"))
                error = nil
            } catch { if (error as? CocoaError)?.code != .userCancelled { self.error = error.localizedDescription } }
        }
    }
}
