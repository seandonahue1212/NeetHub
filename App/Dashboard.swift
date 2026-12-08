import SwiftUI

struct Dashboard: View {
    let month: Month
    let history: History?
    let demo: Bool
    let error: String?
    let busy: Bool
    let localOnly: Bool
    let leetCodeUser: String?
    let leetCode: () -> Void
    let needsConfirmation: Bool
    let configure: () -> Void
    let openHistory: () -> Void
    let refresh: () async -> Void
    @State private var selected: Date?
    @State private var help = false
    private var day: Day { month.days.first { $0.date == selected } ?? month.today }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if needsConfirmation && !demo {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("GitHub counting is paused").font(.headline)
                        Text("Confirm when you enabled Accepted only on NeetCode. Until then, only confirmed imports count.")
                            .font(.callout).foregroundStyle(.secondary)
                        Button("Check sync settings", action: configure)
                    }
                }
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red).font(.callout)
                }
                if !demo && history == nil {
                    if busy { ProgressView("Loading activity…") }
                    else { Button("Retry sync") { Task { await refresh() } } }
                } else {
                    CalendarPanel(month: month, day: day) { selected = $0 }
                    if !demo {
                        VStack(spacing: 4) {
                            Button(action: leetCode) {
                                HStack {
                                    Image(systemName: leetCodeUser == nil ? "plus.circle" : "checkmark.circle.fill")
                                    Text(leetCodeUser.map { "LeetCode · " + $0 } ?? "Connect LeetCode")
                                        .lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption)
                                }.frame(minHeight: 44).contentShape(Rectangle())
                            }
                            Divider()
                            Button("Add past solves", systemImage: "calendar.badge.plus", action: openHistory)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }.font(.headline).padding(.horizontal, 16).padding(.vertical, 4)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 18))
                    }
                    DayList(day: day)
                    if demo {
                        Button("Connect your repository", action: configure)
                            .buttonStyle(.borderedProminent).controlSize(.large)
                    } else if let history {
                        if history.ignoredImports {
                            Text("Bulk imports were excluded because their original solve dates are unavailable.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        if localOnly {
                            Button("Set up GitHub sync", systemImage: "arrow.triangle.2.circlepath", action: configure)
                        } else if !needsConfirmation || leetCodeUser != nil {
                            HStack {
                                Text("Synced \(history.synced, style: .relative) ago")
                                    .font(.footnote).foregroundStyle(.secondary)
                                Spacer()
                                if busy { ProgressView() }
                                else { Button("Refresh", systemImage: "arrow.clockwise") { Task { await refresh() } } }
                            }
                        }
                        Button("Add the Home Screen widget", systemImage: "plus.square.on.square") { help = true }
                            .alert("Add LeetBoard", isPresented: $help) {
                                Button("Done", role: .cancel) {}
                            } message: {
                                Text("Touch and hold an empty area on your Home Screen. Tap Edit, then Add Widget (or tap +). Search for LeetBoard, choose a size and tap Add Widget.")
                            }
                    }
                }
            }.frame(maxWidth: 470).padding(.horizontal, 18).padding(.vertical, 12)
                .frame(maxWidth: .infinity)
        }.refreshable { await refresh() }
    }
}

struct CalendarPanel: View {
    let month: Month
    let day: Day
    let select: (Date) -> Void

    var body: some View {
        VStack(spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(month.total)").font(.system(size: 44, weight: .bold, design: .rounded))
                    Text("Solves in 30 days").font(.subheadline).foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    Label("\(month.streak)-day streak", systemImage: "flame.fill").foregroundStyle(Palette.orange).bold()
                    Text("\(month.active) active days").foregroundStyle(.white.opacity(0.8))
                }.font(.subheadline)
            }
            VStack(spacing: 7) {
                HStack(spacing: 6) {
                    ForEach(1...7, id: \.self) { weekday in
                        Text(Calendar.current.shortStandaloneWeekdaySymbols[weekday % 7])
                            .font(.caption2.bold()).foregroundStyle(.white.opacity(0.7))
                            .frame(maxWidth: .infinity).lineLimit(1).minimumScaleFactor(0.55)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(0..<month.offset, id: \.self) { _ in Color.clear.aspectRatio(1, contentMode: .fit) }
                    ForEach(month.days) { item in
                        Button { select(item.date) } label: {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Palette.tile(item.count)).aspectRatio(1, contentMode: .fit)
                                .overlay {
                                    Text(item.date, format: .dateTime.day())
                                        .font(.system(.footnote, design: .rounded, weight: .semibold))
                                        .foregroundStyle(item.count >= 2 ? Palette.pine : .white)
                                        .minimumScaleFactor(0.6)
                                }
                                .overlay {
                                    if day.date == item.date {
                                        RoundedRectangle(cornerRadius: 10).stroke(.white, lineWidth: 2).padding(-2)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(item.date.formatted(date: .long, time: .omitted)), \(item.count) solves")
                        .accessibilityAddTraits(day.date == item.date ? .isSelected : [])
                    }
                }
            }
            HStack {
                Text(month.days[0].date, format: .dateTime.month().day())
                Text("–")
                Text(month.today.date, format: .dateTime.month().day())
                Spacer()
                Text("0")
                HStack(spacing: 3) {
                    ForEach(0...4, id: \.self) { level in
                        RoundedRectangle(cornerRadius: 3).fill(Palette.tile(level)).frame(width: 12, height: 12)
                    }
                }
                Text("4+")
            }.font(.caption).foregroundStyle(.white.opacity(0.8))
        }.padding(18).foregroundStyle(.white).background(Palette.pine, in: .rect(cornerRadius: 26))
    }
}

struct DayList: View {
    let day: Day
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(day.date, format: .dateTime.weekday(.wide).month().day())
                    .font(.system(.title3, design: .rounded, weight: .bold))
                Spacer()
                Text(day.count == 1 ? "1 solve" : "\(day.count) solves").font(.subheadline).foregroundStyle(.secondary)
            }
            if day.problems.isEmpty {
                Text("No accepted solves for this day.").foregroundStyle(.secondary)
            }
            ForEach(day.entries, id: \.self) { problem in
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                    Text(problem.slug.replacingOccurrences(of: "-", with: " ").capitalized)
                    Spacer()
                    Text(problem.platform.rawValue).font(.caption.bold()).foregroundStyle(.secondary)
                }
            }
        }.padding(.horizontal, 4)
    }
}
