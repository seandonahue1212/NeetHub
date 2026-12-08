import SwiftUI
import WidgetKit

@main
struct LeetBoardApp: App {
    var body: some Scene { WindowGroup { RootView() } }
}

struct RootView: View {
    @Environment(\.scenePhase) private var phase
    @State private var connection = Storage.connection
    @State private var history: History?
    @State private var settings = false
    private enum Provider: String, Identifiable {
        case google, github, leetCode
        var id: String { rawValue }
    }
    @State private var guide: Provider?
    @State private var manualSetup = false
    @State private var importAfterHistory: Provider?
    @State private var completed = false
    @State private var historyOpen = false
    @State private var onboarding = false
    @State private var showAfterSetup = false
    #if DEBUG
    @State private var demo = ProcessInfo.processInfo.arguments.contains("-demo")
    #else
    @State private var demo = false
    #endif
    @State private var busy = false
    @State private var attemptedSetup = false
    @State private var error: String?
    @State private var now = Date.now

    var body: some View {
        NavigationStack {
            Group {
                if demo || connection != nil {
                    Dashboard(month: demo ? .sample(now: now) : Month(history?.solves ?? [], now: now),
                              history: history, demo: demo, error: error, busy: busy,
                              localOnly: connection?.canRefresh == false,
                              leetCodeUser: connection?.leetCodeUser, leetCode: { guide = .leetCode },
                              needsConfirmation: connection?.localOnly == false && connection?.canSync == false,
                              configure: { settings = true }, openHistory: { onboarding = false; historyOpen = true }, refresh: { await refresh() })
                        .toolbar {
                            if demo {
                                ToolbarItem(placement: .topBarLeading) {
                                    Button("Exit demo") { demo = false }
                                }
                            }
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("NeetCode sync settings", systemImage: "gearshape") { settings = true }
                            }
                        }
                        .navigationTitle(demo ? "Sample data" : "LeetBoard")
                        .navigationBarTitleDisplayMode(.inline)
                } else if busy {
                    ProgressView("Connecting to GitHub…")
                } else {
                    Welcome(leetCode: { guide = .leetCode }, connect: { guide = $0 ? .google : .github }, local: {
                        do {
                            try Storage.startLocal()
                            connection = Storage.connection
                            history = connection.flatMap(Storage.history)
                            WidgetCenter.shared.reloadAllTimelines()
                            onboarding = true
                            historyOpen = true
                        } catch { self.error = error.localizedDescription }
                    }, preview: { demo = true })
                        .alert("Couldn’t connect", isPresented: Binding(
                            get: { error != nil }, set: { if !$0 { error = nil } }
                        )) { Button("OK", role: .cancel) {} } message: { Text(error ?? "") }
                }
            }
            .sheet(item: $guide, onDismiss: {
                connection = Storage.connection
                history = connection.flatMap(Storage.history)
                now = .now
                if manualSetup { manualSetup = false; settings = true }
            }) { provider in
                if provider == .leetCode {
                    LeetCodeSetup(account: connection) { guide = nil }
                } else if provider == .google {
                    GoogleImport(account: connection) { guide = nil }
                } else {
                    NeetCodeImport(account: connection) {
                        manualSetup = true
                        guide = nil
                    }
                }
            }
            .alert("History imported", isPresented: $completed) {
                Button("Done", role: .cancel) {}
            } message: {
                Text(connection?.canSync == true
                     ? "New accepted solves will sync from GitHub. To add the widget, touch and hold the Home Screen, tap Edit, then Add Widget and search for LeetBoard."
                     : "Your accepted solves are saved on this iPhone.")
            }
            .sheet(isPresented: $historyOpen, onDismiss: {
                if let next = importAfterHistory { importAfterHistory = nil; guide = next }
            }) {
                if let connection {
                    HistoryHub(account: connection, firstRun: onboarding, signIn: { useGoogle in
                        importAfterHistory = useGoogle ? .google : .github
                        historyOpen = false
                    }) {
                        history = Storage.history(connection)
                        now = .now
                    }
                }
            }
            .sheet(isPresented: $settings, onDismiss: {
                if showAfterSetup {
                    showAfterSetup = false
                    onboarding = true
                    historyOpen = true
                }
            }) {
                Setup(account: connection) {
                    showAfterSetup = connection == nil && Storage.connection != nil
                    demo = false
                    error = nil
                    connection = Storage.connection
                    history = connection.flatMap(Storage.history)
                    now = .now
                    WidgetCenter.shared.reloadAllTimelines()
                    settings = false
                }
            }
        }
        .tint(Color.accentColor)
        .task(id: phase) {
            guard phase == .active else { return }
            // The Safari extension can finish setup while LeetBoard is suspended.
            if guide == nil, let latest = Storage.connection, latest != connection {
                completed = latest.lastBackfill != nil && latest.lastBackfill != connection?.lastBackfill
                connection = latest
                settings = false
                guide = nil
                historyOpen = false
                demo = false
                error = nil
            }
            await connectOnFirstLaunch()
            now = .now
            history = connection.flatMap(Storage.history)
            if connection?.canRefresh == true && RefreshPolicy.needsSync(history, at: now, after: RefreshPolicy.foregroundCooldown) {
                await refresh()
            }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(60)) } catch { break }
                now = .now
                if let connection, let latest = Storage.history(connection),
                   latest.synced > (history?.synced ?? .distantPast) {
                    history = latest
                    error = nil
                }
                let delay = RefreshPolicy.delay(for: history, now: now, failed: error != nil)
                if connection?.canRefresh == true && error == nil && RefreshPolicy.needsSync(history, at: now, after: delay) {
                    await refresh()
                }
            }
        }
    }

    // Optional Xcode / devicectl setup. Never replace a connection or accept a token here.
    @MainActor private func connectOnFirstLaunch() async {
        guard !attemptedSetup else { return }
        attemptedSetup = true
        let environment = ProcessInfo.processInfo.environment
        guard let name = environment["LEETBOARD_PUBLIC_REPOSITORY"] ?? environment["NEETHUB_PUBLIC_REPOSITORY"] ?? environment["SOLVEGRID_PUBLIC_REPOSITORY"] else { return }
        let cutoff = (environment["LEETBOARD_ACCEPTED_SINCE"] ?? environment["NEETHUB_ACCEPTED_SINCE"]).flatMap { ISO8601DateFormatter().date(from: $0) }
            .flatMap { $0 <= Date.now ? $0 : nil }
        if let account = connection {
            let matches = (try? Repository(name)) == account.repo
            if matches, account.acceptedSince == nil, let cutoff {
                do {
                    try Storage.confirmFilter(account, since: cutoff)
                    connection = Storage.connection
                    WidgetCenter.shared.reloadAllTimelines()
                } catch { self.error = error.localizedDescription }
            }
            let cache = connection.flatMap(Storage.history)
            print("LeetBoard existing repository matches: \(matches). Cache verified: \(cache != nil). Filter confirmed: \(connection?.canSync == true).")
            return
        }
        guard !demo, !settings else { return }
        print("LeetBoard verifying public access.")
        busy = true
        defer { busy = false }
        do {
            let repo = try Repository(name)
            let result = try await GitHub().fetch(repo, token: nil)
            try Task.checkCancellation()
            guard Storage.connection == nil else { return }
            try Storage.connect(repo, token: nil, history: result, acceptedSince: cutoff)
            connection = Storage.connection
            history = connection.flatMap(Storage.history)
            WidgetCenter.shared.reloadAllTimelines()
            print("LeetBoard setup completed. Cache verified: \(connection.flatMap(Storage.history) != nil)")
        } catch {
            if Task.isCancelled { attemptedSetup = false }
            else {
                self.error = error.localizedDescription
                print("LeetBoard setup failed: \(error.localizedDescription)")
            }
        }
    }

    @MainActor private func refresh() async {
        guard let account = connection, account.canRefresh, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let updated = try await Storage.refresh(account)
            guard account == connection else { return }
            history = updated
            now = .now
            error = nil
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            if !Task.isCancelled && account == connection {
                history = Storage.history(account)
                self.error = error.localizedDescription
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }
}

struct Welcome: View {
    let leetCode: () -> Void
    let connect: (Bool) -> Void
    let local: () -> Void
    let preview: () -> Void
    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 10) {
                        Mark().frame(width: 27).padding(7).background(Palette.pine, in: .rect(cornerRadius: 12))
                        Text("LeetBoard").font(.system(.title2, design: .rounded, weight: .bold))
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("One calendar for\nevery solve")
                            .font(.system(.largeTitle, design: .rounded, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                        Text("Track accepted problems from LeetCode, NeetCode or both. Each site contributes to the same streak.")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(spacing: 10) {
                        ContributionGrid(month: .sample(), tinted: false, wide: true)
                            .padding(16)
                            .aspectRatio(1034.0 / 488.0, contentMode: .fit)
                            .background(ContributionGrid.background, in: .rect(cornerRadius: 28))
                        Text("Widget preview with sample data").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    VStack(spacing: 10) {
                        Button(action: leetCode) {
                            Text("Connect LeetCode").frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent).controlSize(.large).fontWeight(.semibold)
                        Text("Or sign in to NeetCode with").font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                        HStack {
                            Button { connect(true) } label: { Text("Google").frame(maxWidth: .infinity) }
                            Button { connect(false) } label: { Text("GitHub").frame(maxWidth: .infinity) }
                        }.buttonStyle(.bordered).controlSize(.large).fontWeight(.semibold)
                        HStack {
                            Button("Start offline", action: local)
                            Spacer()
                            Button("Explore sample data", action: preview)
                        }.font(.callout).frame(minHeight: 44)
                    }
                }
                .frame(maxWidth: 440, minHeight: max(0, geo.size.height - 56), alignment: .leading)
                .padding(.horizontal, 24).padding(.vertical, 28).frame(maxWidth: .infinity)
            }
        }
    }
}
