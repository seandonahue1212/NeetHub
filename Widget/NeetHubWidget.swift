import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
    let date: Date
    let month: Month?
    var stale = false
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, month: .sample()) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        if let account = Storage.connection, let cached = Storage.history(account) {
            completion(Entry(date: .now, month: Month(cached.solves)))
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
            if cache == nil || (cache?.synced.timeIntervalSinceNow ?? 0) < -300 {
                do { cache = try await Storage.refresh(account) } catch { stale = true }
            }
            guard Storage.connection == account else {
                completion(Timeline(entries: [Entry(date: .now, month: nil)], policy: .after(.now.addingTimeInterval(300))))
                return
            }
            let now = Date.now
            let midnight = Calendar.current.dateInterval(of: .day, for: now)!.end
            let entries = [now, midnight].map { date in
                Entry(date: date, month: cache.map { Month($0.solves, now: date) }, stale: stale)
            }
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(1800))))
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
                if family == .systemSmall {
                    ContributionGrid(month: month, tinted: renderingMode != .fullColor, stale: entry.stale)
                } else {
                    WidgetFace(month: month, stale: entry.stale).padding(margins)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Mark().frame(width: 32)
                    Text("NeetHub").font(.headline)
                    Text(entry.stale ? "Open the app to retry sync." : "Open the app to connect GitHub.")
                        .font(.caption)
                }.foregroundStyle(.white).padding(margins)
            }
        }.containerBackground(for: .widget) {
            family == .systemSmall ? ContributionGrid.background : Palette.pine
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
            .description("See seven weeks of daily solves or a 30-day summary with your streak.")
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
