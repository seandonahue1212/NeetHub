import AppKit
import WebKit

let settings = """
<div class="commit-toggle-row"><input class="toggle-input" type="checkbox" checked>
<span class="commit-filter-hint">Only accepted submissions will be committed</span>
<div class="commit-status-filter"><a class="dropdown-trigger">Accepted Only</a></div></div>
<div class="repo-display"><a class="repo-link" href="https://github.com/example/neetcode-submissions">Repo</a></div>
"""
let activity = """
<app-activity>
<div class="date-selector"><button class="dropdown-trigger">Date</button><span class="selected-date"></span>
<div class="dropdown-menu"><button class="dropdown-item is-active">Today</button>
<button class="dropdown-item" id="older">Yesterday</button></div></div>
<div class="activity-content">
<div class="stats-summary"><div class="stat-card"><div class="stat-value">2</div></div>
<div class="stat-accepted"><div class="stat-value">1</div></div></div>
<table><tr class="submission-row" id="good"><td class="status-badge accepted">Accepted</td><td class="time-text">11:45 PM</td></tr>
<tr class="submission-row"><td class="status-badge wrong">Wrong Answer</td><td class="time-text">12:01 AM</td></tr></table>
</div></app-activity>
<script>
function update() {
document.querySelector('.selected-date').textContent = new Date(location.pathname.split('/').pop()+'T00:00:00Z').toLocaleDateString('en-US',{ weekday:"long", year:"numeric", month:"long", day:"numeric", timeZone:"UTC" });
}
update();
document.querySelector('#good').onclick = () => window.open('/problems/binary-search/history?submissionIndex=0', '_blank');
document.querySelector('#older').onclick = function () {
document.querySelector('.is-active').classList.remove('is-active');
this.classList.add('is-active');
history.pushState({}, '', '/activity/2024-10-01');
update();
};
</script>
"""
final class Fixtures: NSObject, WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        let url = task.request.url!
        let data = Data((url.path.hasPrefix("/activity/") ? activity : settings).utf8)
        task.didReceive(URLResponse(url: url, mimeType: "text/html", expectedContentLength: data.count, textEncodingName: "utf-8"))
        task.didReceive(data)
        task.didFinish()
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}
@main struct Probe {
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.setURLSchemeHandler(Fixtures(), forURLScheme: "fixture")
        let web = WKWebView(frame: CGRect(x:0, y:0, width:390, height:850), configuration:config)
        let script = try String(contentsOfFile:"Share/History.js", encoding:.utf8)
        web.load(URLRequest(url: URL(string:"fixture://neetcode.io/profile/github")!))
        for _ in 0..<100 {
            try await Task.sleep(for:.milliseconds(100))
            if !web.isLoading { break }
        }
        let code = script + """

        try { return await LeetBoardActivity.scan(new URL(location.href)); }
        catch(e) { return { error:String(e), trace:e.stack, origin:location.origin }; }
        """
        let report = try await web.callAsyncJavaScript(code, arguments:[:], in:nil, contentWorld:.defaultClient)
        guard let values = report as? [String:Any] else { print("No result"); exit(1) }
        if values["error"] != nil { print(values) }
        guard let rows = values["submissions"] as? [[String:String]], rows.count == 2,
              rows[1]["timestamp"] == "2024-10-01T23:45:00Z",
              rows[1]["problem"] == "binary-search", values["days"] as? Int == 2 else { exit(1) }
        print("WebKit scan passed.")
    }
}
