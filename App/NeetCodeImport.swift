import SwiftUI
import WebKit
import WidgetKit

struct NeetCodeImport: View {
    let account: Connection?
    let manual: () -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var browser = ImportBrowser()
    @State private var safari = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if browser.phase == .signIn || browser.phase == .configure {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(browser.host, systemImage: "lock.fill")
                            .font(.caption.bold()).foregroundStyle(.secondary)
                        if browser.phase == .configure {
                            Text("Enable Auto-commit and Accepted Only for new solves. NeetCode publishes new solutions to GitHub.").font(.callout)
                        } else {
                            Text("Use your NeetCode account’s GitHub sign-in. Accepted solves import automatically.").font(.callout)
                            Button("I use Google", action: { safari = true }).font(.subheadline.bold())
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding()
                    Divider()
                }
                ZStack {
                    BrowserSurface(browser: browser)
                        .opacity(browser.showsPage ? 1 : 0)
                        .accessibilityHidden(!browser.showsPage)
                        .allowsHitTesting(browser.showsPage)
                    if !browser.showsPage { status }
                    else if browser.loading {
                        ProgressView("Loading…").padding()
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                            .allowsHitTesting(false)
                    }
                }
                if browser.popupOpen {
                    Button("Back to NeetCode") { browser.closePopup() }.padding()
                }
            }
            .navigationTitle(browser.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(browser.imported ? "Done" : "Cancel") { dismiss() }
                        .disabled(browser.phase == .saving)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Safari for Google sign-in") { safari = true }
                        Button("Manual setup", action: manual)
                        Button("Restart sign-in") { browser.begin(account) }
                    } label: { Label("More options", systemImage: "ellipsis.circle") }
                    .disabled(browser.phase == .saving || browser.phase == .scanning)
                }
            }
        }
        .interactiveDismissDisabled(browser.phase == .saving)
        .sheet(isPresented: $safari) {
            NavigationStack {
                SafariGuide(localOnly: account?.localOnly == true)
                    .safeAreaInset(edge: .top) {
                        Text("Google requires a separate browser for sign-in. This fallback uses one Safari share.")
                            .font(.callout).padding().frame(maxWidth: .infinity).background(.thinMaterial)
                    }
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { safari = false } } }
            }
        }
        .onChange(of: scenePhase) { _, state in
            if state == .active, safari, Storage.connection != account {
                safari = false
                dismiss()
            }
        }
        .onAppear { browser.begin(account) }
        .onDisappear { browser.stop() }
    }

    @ViewBuilder private var status: some View {
        ScrollView {
            VStack(spacing: 18) {
                switch browser.phase {
                case .complete:
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 52)).foregroundStyle(.tint)
                    Text("History imported").font(.title.bold())
                    Text(browser.summary)
                    if browser.syncing {
                        Text("New accepted solves will sync from GitHub. Keep Accepted Only enabled.")
                    } else {
                        Text("Your history is on this iPhone. Connect GitHub to update the widget after future solves.")
                        Button("Set up future sync") { browser.configure() }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                    }
                    Button("View calendar") { dismiss() }.font(.headline)
                case .failure:
                    Image(systemName: "exclamationmark.circle").font(.largeTitle)
                    Text(browser.imported ? "History saved" : "Import paused").font(.title2.bold())
                    Text(browser.message)
                    Button("Try again") { browser.retry() }.buttonStyle(.borderedProminent)
                    Button("Use Safari instead") { safari = true }
                default:
                    if browser.total > 0 && browser.phase == .scanning {
                        ProgressView(value: Double(browser.index), total: Double(browser.total))
                        Text("Checking date \(browser.index) of \(browser.total)").font(.headline)
                    } else {
                        ProgressView().controlSize(.large)
                        Text(browser.title).font(.headline)
                    }
                    Text("Keep NeetHub open. Only accepted dates and problem IDs are saved.").foregroundStyle(.secondary)
                }
            }.multilineTextAlignment(.center).padding(28).frame(maxWidth: 440)
                .frame(maxWidth: .infinity).padding(.top, 50)
        }
    }
}

private struct BrowserSurface: UIViewRepresentable {
    let browser: ImportBrowser
    func makeUIView(context: Context) -> UIView { browser.container }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

/// NeetCode owns the sign-in UI and any provider popups. The browser session
/// lasts only for this sheet. Never inspect an OAuth page, credentials or cookies.
@MainActor private final class ImportBrowser: NSObject, ObservableObject, WKUIDelegate, WKNavigationDelegate {
    enum Phase { case signIn, checking, configure, scanning, saving, complete, failure }
    @Published private(set) var phase = Phase.signIn
    @Published private(set) var host = "neetcode.io"
    @Published private(set) var loading = true
    @Published private(set) var popupOpen = false
    @Published private(set) var message = ""
    @Published private(set) var index = 0
    @Published private(set) var total = 0
    @Published private(set) var summary = ""
    var imported: Bool { !summary.isEmpty }
    var syncing: Bool { account?.canSync == true }
    var showsPage: Bool { phase == .signIn || phase == .configure || popupOpen }
    var title: String {
        switch phase {
        case .signIn: return "Sign in to NeetCode"
        case .checking: return "Checking your account"
        case .configure: return "GitHub sync"
        case .scanning: return "Importing accepted solves"
        case .saving: return "Saving your calendar"
        case .complete, .failure: return "NeetHub"
        }
    }

    let container = UIView()
    private var main: WKWebView?
    private var popup: WKWebView?
    private var account: Connection?
    private var task: Task<Void, Never>?
    private var script = ""
    private var configuring = false
    private let settings = URL(string: "https://neetcode.io/profile/github#github-integration")!
    private var startPage = URL(string: "https://neetcode.io/")!

    func begin(_ current: Connection?) {
        stop()
        host = "neetcode.io"
        loading = true
        account = current
        summary = ""
        configuring = false
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let web = attach(config)
        main = web
        phase = .signIn
        guard let url = Bundle.main.url(forResource: "History", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8) else {
            fail("The history reader is missing. Reinstall NeetHub and try again.")
            return
        }
        script = source
        web.load(URLRequest(url: startPage))
        watch(web)
    }

    func stop() {
        task?.cancel()
        task = nil
        closePopup()
        main?.stopLoading()
        if phase == .scanning { main?.loadHTMLString("", baseURL: nil) }
        main?.removeFromSuperview()
        main = nil
    }

    func configure() {
        guard let web = main else { return }
        configuring = true
        phase = .configure
        web.load(URLRequest(url: settings))
        watch(web)
    }

    func retry() {
        guard let web = main else { return }
        if configuring { configure(); return }
        phase = .signIn
        web.load(URLRequest(url: startPage))
        watch(web)
    }

    private func attach(_ config: WKWebViewConfiguration) -> WKWebView {
        let web = WKWebView(frame: container.bounds, configuration: config)
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.uiDelegate = self
        web.navigationDelegate = self
        container.addSubview(web)
        return web
    }

    private func isNeetCode(_ url: URL?) -> Bool {
        guard let url, url.scheme == "https", url.port == nil || url.port == 443 else { return false }
        return ["neetcode.io", "www.neetcode.io"].contains(url.host?.lowercased() ?? "")
    }

    private func watch(_ web: WKWebView) {
        task?.cancel()
        task = Task { [weak self] in
            guard let self else { return }
            do { try await self.run(web) }
            catch {
                guard !Task.isCancelled else { return }
                self.fail(error is ActivityReport.Failure || error is SyncError
                          ? error.localizedDescription : "NeetCode didn’t finish loading. Check your connection and try again.")
            }
        }
    }

    private func run(_ web: WKWebView) async throws {
        var openedMenu = false
        var requestedSettings = configuring
        var loadingSince = Date.now
        var previous = ""
        while true {
            try await Task.sleep(for: .milliseconds(500))
            if popup != nil || web.url?.host == "github.com" { loadingSince = .now; continue }
            guard Date.now.timeIntervalSince(loadingSince) < 55 else { throw ActivityReport.Failure.incomplete }
            guard !web.isLoading, isNeetCode(web.url) else { continue }
            let probe = script + """
            const state = NeetHubActivity.accountState(document, new URL(location.href));
            if (state === "login" && showMenu && !document.querySelector("app-sign-in .signin-dropdown")) {
                const signIn = [...document.querySelectorAll("app-sign-in button.signin-link")]
                    .find(el => el.getClientRects().length);
                if (signIn) { signIn.click(); return "opened"; }
            }
            return state;
            """
            let value = try? await web.callAsyncJavaScript(probe, arguments: ["showMenu": !openedMenu],
                                                           in: nil, contentWorld: .defaultClient)
            try Task.checkCancellation()
            guard let state = value as? String else { continue }
            defer { previous = state }
            switch state {
            case "opened", "login":
                openedMenu = openedMenu || state == "opened"
                phase = .signIn
                requestedSettings = false
                loadingSince = .now
            case "signedIn":
                if !requestedSettings {
                    requestedSettings = true
                    phase = .checking
                    loadingSince = .now
                    web.load(URLRequest(url: settings))
                }
            case "local":
                if configuring || account?.localOnly == false {
                    phase = .configure
                    loadingSince = .now
                } else if state == previous {
                    try await scan(web, repo: nil)
                    return
                }
            case let ready where ready.hasPrefix("ready:"):
                guard ready == previous else { continue }
                let repo = try Repository(String(ready.dropFirst(6)))
                if let account, !account.localOnly, account.repo.name.lowercased() != repo.name.lowercased() {
                    throw ActivityReport.Failure.differentAccount
                }
                if configuring && imported {
                    phase = .saving
                    let start = Date.now
                    let history = try await GitHub().fetch(repo, token: nil)
                    try Task.checkCancellation()
                    guard Storage.connection == account else { throw ActivityReport.Failure.differentAccount }
                    try Storage.connect(repo, token: nil, history: history, acceptedSince: start)
                    account = Storage.connection
                    WidgetCenter.shared.reloadAllTimelines()
                    phase = .complete
                } else {
                    try await scan(web, repo: account?.localOnly == true ? nil : repo)
                }
                return
            default: continue
            }
        }
    }

    private func scan(_ web: WKWebView, repo: Repository?) async throws {
        phase = .scanning
        total = 0
        let monitor = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
                guard let self, self.isNeetCode(web.url) else { return }
                if let p = try? await web.evaluateJavaScript("globalThis.neetHubProgress", in: nil,
                                                              contentWorld: .defaultClient) as? [Int], p.count == 2 {
                    self.index = p[0]
                    self.total = p[1]
                }
            }
        }
        defer { monitor.cancel() }
        let body = script + """
        const page = new URL(location.href);
        if (!NeetHubActivity.settingsPage(page) ||
            !["https://neetcode.io","https://www.neetcode.io"].includes(page.origin)) return {};
        return await NeetHubActivity.scan(page, sync, (i,n) => { globalThis.neetHubProgress = [i,n]; });
        """
        let value = try await web.callAsyncJavaScript(body, arguments: ["sync": repo != nil], in: nil, contentWorld: .defaultClient)
        try Task.checkCancellation()
        guard isNeetCode(web.url), let raw = value as? [String: Any] else { throw ActivityReport.Failure.incomplete }
        let report = try ActivityReport(raw)
        guard report.repository == repo else { throw ActivityReport.Failure.differentAccount }
        phase = .saving
        try await Storage.importActivity(report, expected: account)
        account = Storage.connection
        WidgetCenter.shared.reloadAllTimelines()
        summary = report.rows.count == 1 ? "1 accepted solve" : "\(report.rows.count) accepted solves"
        if report.days == 1 { summary += ". NeetCode listed only today." }
        phase = .complete
    }

    private func fail(_ reason: String) {
        closePopup()
        message = reason
        phase = .failure
    }

    func closePopup() {
        popup?.stopLoading()
        popup?.removeFromSuperview()
        popup = nil
        popupOpen = false
        main?.isHidden = false
        loading = main?.isLoading ?? false
        host = main?.url?.host ?? "neetcode.io"
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard webView === main, isNeetCode(webView.url), popup == nil, showsPage else { return nil }
        let child = attach(configuration)
        main?.isHidden = true
        popup = child
        popupOpen = true
        return child
    }

    func webViewDidClose(_ webView: WKWebView) {
        if webView === popup { closePopup() }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard action.targetFrame?.isMainFrame == true, let url = action.request.url else {
            decisionHandler(.allow); return
        }
        if url.absoluteString == "about:blank" { decisionHandler(.allow); return }
        let allowed = isNeetCode(url) || (url.scheme == "https" && (url.port == nil || url.port == 443)
            && ["github.com", "neetcode-dd170.firebaseapp.com"].contains(url.host?.lowercased() ?? ""))
        guard allowed else {
            decisionHandler(.cancel)
            if url.host == "accounts.google.com" {
                task?.cancel()
                fail("Google requires its own browser for sign-in. Use Safari for this account, or try again with GitHub if that’s how you registered.")
            }
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if webView === (popup ?? main) { loading = true }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView === (popup ?? main) { loading = false }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        navigationFailed(webView, error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        navigationFailed(webView, error)
    }

    private func navigationFailed(_ web: WKWebView, _ error: Error) {
        guard web === (popup ?? main), (error as? URLError)?.code != .cancelled,
              (error as NSError).domain != WKError.errorDomain || (error as NSError).code != 102,
              phase != .failure, phase != .complete, phase != .saving else { return }
        task?.cancel()
        fail("The page couldn’t load. Check your internet connection and try again.")
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if webView === popup || popup == nil { host = webView.url?.host ?? "neetcode.io" }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        task?.cancel()
        fail("The sign-in page closed. Please try again.")
    }
}
