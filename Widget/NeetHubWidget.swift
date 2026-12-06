import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
    let date: Date
    let month: Month?
    var stale = false
    var localOnly = false
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, month: .sample()) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        if let account = Storage.connection, let cached = Storage.history(account) {
            completion(Entry(date: .now, month: Month(cached.solves), localOnly: !account.canSync))
        } else {
            completion(context.isPreview ? placeholder(in: context) : Entry(date: .now, month: nil))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        Task {
            guard let account = Storage.connection else {
                completion(Timeline(entries: [Entry(date: .now, month: nil)], policy: .never))
                return
            }
            var cache = Storage.history(account)
            var stale = false
            if account.canSync, RefreshPolicy.needsSync(cache, at: .now, after: RefreshPolicy.widgetCooldown) {
                do { cache = try await Storage.refresh(account) } catch { stale = true }
            }
            guard Storage.connection == account else {
                completion(Timeline(entries: [Entry(date: .now, month: nil)], policy: .after(.now.addingTimeInterval(300))))
                return
            }
            let now = Date.now
            let midnight = Calendar.current.dateInterval(of: .day, for: now)!.end
            let entries = [now, midnight].map { date in
                Entry(date: date, month: cache.map { Month($0.solves, now: date) }, stale: stale, localOnly: !account.canSync)
            }
            let delay = RefreshPolicy.delay(for: cache, now: now, failed: stale)
            completion(Timeline(entries: entries, policy: .after(!account.canSync ? midnight : now.addingTimeInterval(delay))))
        }
    }
}

struct WidgetContent: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.widgetContentMargins) private var margins
    let entry: Entry

    var body: some View {
        Group {
            if let month = entry.month {
                let grid = ContributionGrid(month: month, tinted: renderingMode != .fullColor,
                                            wide: family == .systemMedium, stale: entry.stale)
                Group {
                    if entry.localOnly {
                        grid
                    } else {
                        Button(intent: RefreshNeetHubIntent()) { grid.contentShape(Rectangle()) }
                            .buttonStyle(.plain)
                            .accessibilityHint("Refreshes your NeetCode activity from GitHub.")
                    }
                }.padding(16)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Mark().frame(width: 32)
                    Text("NeetHub").font(.headline)
                    Text(entry.stale ? "Open the app to retry sync." : "Open NeetHub to get started.")
                        .font(.caption)
                }.foregroundStyle(.white).padding(margins)
            }
        }.containerBackground(for: .widget) {
            ContributionGrid.background
        }
    }
}

@main
struct NeetHubWidget: Widget {
    var body: some WidgetConfiguration {
        // Stable kind keeps installed widgets in place across app renames.
        StaticConfiguration(kind: "SolveGrid.Activity", provider: Provider()) { WidgetContent(entry: $0) }
            .contentMarginsDisabled()
            .configurationDisplayName("NeetHub")
            .description("Track your accepted solves. With GitHub connected, tap to refresh.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#Preview(as: .systemSmall) {
    NeetHubWidget()
} timeline: {
    Entry(date: .now, month: .sample())
}

#Preview(as: .systemMedium) {
    NeetHubWidget()
} timeline: {
    Entry(date: .now, month: .sample())
    Entry(date: .now, month: nil)
}
