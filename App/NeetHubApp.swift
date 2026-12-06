import SwiftUI
import WidgetKit

@main
struct NeetHubApp: App {
    var body: some Scene { WindowGroup { RootView() } }
}

struct RootView: View {
    @Environment(\.scenePhase) private var phase
    @State private var connection = Storage.connection
    @State private var history: History?
    @State private var settings = false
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
                              configure: { settings = true }, refresh: { await refresh() })
                        .toolbar {
                            if demo {
                                ToolbarItem(placement: .topBarLeading) {
                                    Button("Exit demo") { demo = false }
                                }
                            }
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Repository settings", systemImage: "gearshape") { settings = true }
                            }
                        }
                        .navigationTitle(demo ? "Sample data" : "NeetHub")
                        .navigationBarTitleDisplayMode(.inline)
                } else if busy {
                    ProgressView("Connecting to GitHub…")
                } else {
                    Welcome(connect: { settings = true }, preview: { demo = true })
                        .alert("Couldn’t connect", isPresented: Binding(
                            get: { error != nil }, set: { if !$0 { error = nil } }
                        )) { Button("OK", role: .cancel) {} } message: { Text(error ?? "") }
                }
            }
            .sheet(isPresented: $settings) {
                Setup(account: connection) {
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
            await connectOnFirstLaunch()
            now = .now
            history = connection.flatMap(Storage.history)
            if RefreshPolicy.needsSync(history, at: now, after: RefreshPolicy.foregroundCooldown) {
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
                if error == nil && RefreshPolicy.needsSync(history, at: now, after: delay) {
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
        guard let name = environment["NEETHUB_PUBLIC_REPOSITORY"] ?? environment["SOLVEGRID_PUBLIC_REPOSITORY"] else { return }
        if let connection {
            let matches = (try? Repository(name)) == connection.repo
            let cache = Storage.history(connection)
            print("NeetHub existing repository matches: \(matches). Cache verified: \(cache != nil).")
            return
        }
        guard !demo, !settings else { return }
        print("NeetHub verifying public access.")
        busy = true
        defer { busy = false }
        do {
            let repo = try Repository(name)
            let result = try await GitHub().fetch(repo, token: nil)
            try Task.checkCancellation()
            guard Storage.connection == nil else { return }
            try Storage.connect(repo, token: nil, history: result)
            connection = Storage.connection
            history = result
            WidgetCenter.shared.reloadAllTimelines()
            print("NeetHub setup completed. Cache verified: \(connection.flatMap(Storage.history) != nil)")
        } catch {
            if Task.isCancelled { attemptedSetup = false }
            else {
                self.error = error.localizedDescription
                print("NeetHub setup failed: \(error.localizedDescription)")
            }
        }
    }

    @MainActor private func refresh() async {
        guard let account = connection, !busy else { return }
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
            if !Task.isCancelled && account == connection { self.error = error.localizedDescription }
        }
    }
}

struct Welcome: View {
    let connect: () -> Void
    let preview: () -> Void
    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 10) {
                        Mark().frame(width: 27).padding(7).background(Palette.pine, in: .rect(cornerRadius: 12))
                        Text("NeetHub").font(.system(.title2, design: .rounded, weight: .bold))
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Your NeetCode\nactivity at a glance")
                            .font(.system(.largeTitle, design: .rounded, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                        Text("See up to 16 weeks of solves on your Home Screen, updated from GitHub.")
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
                        Button(action: connect) {
                            Text("Connect GitHub repository").frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent).controlSize(.large).fontWeight(.semibold)
                        Button("Explore sample data", action: preview).frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .frame(maxWidth: 440, minHeight: max(0, geo.size.height - 56), alignment: .leading)
                .padding(.horizontal, 24).padding(.vertical, 28).frame(maxWidth: .infinity)
            }
        }
    }
}
