import SwiftUI
import WidgetKit

struct ImportReview: View {
    let account: Connection
    let plan: ImportPlan
    let done: (Int) -> Void
    @State private var excluded: Set<String> = []
    @State private var error: String?
    private var selected: [HistoricalSolve] { plan.rows.filter { !excluded.contains($0.id) } }

    var body: some View {
        List {
            Section {
                Text(account.localOnly ? "Only on this iPhone" : account.repo.name)
                    .font(.headline)
                Text("Dates use your iPhone’s time zone. Check them before saving. Nothing here is posted to GitHub.")
                    .font(.subheadline).foregroundStyle(.secondary)
                if plan.duplicates > 0 { Text("Duplicates skipped · \(plan.duplicates)") }
                if !plan.skipped.isEmpty {
                    DisclosureGroup("Skipped rows · \(plan.skipped.count)") {
                        ForEach(plan.skipped, id: \.self) { message in Text(message).font(.footnote) }
                    }
                }
            }
            if plan.rows.isEmpty {
                Section { Text("No new accepted solves to add. Check the dates or try another submission.") }
            } else {
                Section("Select accepted solves") {
                    ForEach(plan.rows) { row in
                        Button {
                            if !excluded.insert(row.id).inserted { excluded.remove(row.id) }
                        } label: {
                            HStack {
                                Image(systemName: excluded.contains(row.id) ? "circle" : "checkmark.circle.fill")
                                    .foregroundStyle(.tint)
                                HistoryRow(row: row)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(excluded.contains(row.id) ? "Excluded" : "Included")
                    }
                }
            }
            if let error { Text(error).foregroundStyle(.red) }
        }
        .navigationTitle("Review dates")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if !plan.rows.isEmpty {
                Button {
                    do {
                        let count = try Storage.add(selected, to: account)
                        WidgetCenter.shared.reloadAllTimelines()
                        done(count)
                    } catch { self.error = error.localizedDescription }
                } label: {
                    Text(selected.count == 1 ? "Add 1 solve" : "Add \(selected.count) solves")
                        .frame(maxWidth: .infinity)
                }
                .disabled(selected.isEmpty).buttonStyle(.borderedProminent).controlSize(.large)
                .padding().background(.regularMaterial)
            }
        }
    }
}

struct HistoryRow: View {
    let row: HistoricalSolve
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(row.slug).foregroundStyle(.primary)
            Text(row.platform.rawValue).font(.caption).foregroundStyle(.secondary)
            if row.accepted != true {
                Text(row.day + " · Unconfirmed, excluded").font(.subheadline).foregroundStyle(.secondary)
            } else if let time = row.timestamp {
                Text(time.formatted(date: .abbreviated, time: .standard))
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text(row.day + " · Date only").font(.subheadline).foregroundStyle(.secondary)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3)
    }
}
