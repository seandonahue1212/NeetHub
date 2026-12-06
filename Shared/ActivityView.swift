import SwiftUI

enum Palette {
    static let pine = Color(red: 0.045, green: 0.15, blue: 0.15)
    static let mint = Color(red: 0.64, green: 0.97, blue: 0.79)
    static let orange = Color(red: 1, green: 0.71, blue: 0.44)
    static let levels = [
        Color(red: 0.125, green: 0.246, blue: 0.245),
        Color(red: 0.11, green: 0.45, blue: 0.39),
        Color(red: 0.12, green: 0.65, blue: 0.51),
        Color(red: 0.28, green: 0.84, blue: 0.62), mint
    ]
    static func tile(_ count: Int) -> Color { levels[min(count, 4)] }
}

struct Mark: View {
    var body: some View {
        Canvas { context, size in
            let unit = size.width / 5
            for (x,y) in [(0,2),(1,3),(2,4),(3,3),(4,2),(4,0),(3,1),(2,2)] {
                let box = CGRect(x: CGFloat(x)*unit, y: CGFloat(y)*unit, width: unit*0.88, height: unit*0.88)
                context.fill(Path(roundedRect: box, cornerRadius: unit*0.22),
                             with: .color(y == 0 || (x == 3 && y == 1) || (x == 2 && y == 2) ? Palette.mint : Palette.levels[2]))
            }
        }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }
}

struct MiniGrid: View {
    let month: Month
    var body: some View {
        GeometryReader { geo in
            let pitch = min(geo.size.width / 7, geo.size.height / CGFloat(month.rows))
            let side = pitch * 0.79
            ZStack(alignment: .topLeading) {
                ForEach(Array(month.days.enumerated()), id: \.element.id) { index, day in
                    let position = index + month.offset
                    RoundedRectangle(cornerRadius: side * 0.23)
                        .fill(Palette.tile(day.count))
                        .overlay {
                            if day.date == month.today.date {
                                RoundedRectangle(cornerRadius: side * 0.25)
                                    .stroke(.white, lineWidth: 1.3).padding(-1)
                            }
                        }
                        .frame(width: side, height: side)
                        .position(x: (CGFloat(position % 7) + 0.5) * pitch,
                                  y: (CGFloat(position / 7) + 0.5) * pitch)
                }
            }
            .frame(width: pitch * 7, height: pitch * CGFloat(month.rows))
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .accessibilityHidden(true)
    }
}

/// GitHub-style weeks run down columns, with no cells after today.
struct ContributionGrid: View {
    let month: Month
    let tinted: Bool
    var stale = false
    @Environment(\.displayScale) private var scale

    private static let opacity = [0.10, 0.25, 0.50, 0.75, 1.0]
    static let background = Color(white: 11.0 / 255)
    private static let gray = [21, 37, 64, 90, 117]

    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width, proxy.size.height)
            // Seven squares separated by six gaps, each a quarter of a square.
            let pitch = width / 6.8
            let side = snap(pitch * 0.8)
            ZStack(alignment: .topLeading) {
                ForEach(Array(month.contributionDays.enumerated()), id: \.element.id) { index, day in
                    let level = min(day.count, 4)
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(tinted ? Color.white : Color(white: Double(Self.gray[level]) / 255))
                        // Tinted Home Screens replace opaque colors. Encode intensity in alpha.
                        .opacity(tinted ? Self.opacity[level] : 1)
                        .frame(width: side, height: side)
                        .offset(x: snap(CGFloat(index / 7) * pitch),
                                y: snap(CGFloat(index % 7) * pitch))
                }
            }
            .frame(width: width, height: width, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .circular))
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .padding(16)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("NeetCode. \(month.contributionDays.reduce(0) { $0 + $1.count }) solves in \(month.contributionDays.count) days. \(month.today.count) today. \(stale ? "Sync failed." : "")")
    }

    private func snap(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
}

struct WidgetFace: View {
    let month: Month
    var stale = false

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Mark().frame(width: 21)
                    Text("NeetCode").font(.system(size: 16, weight: .semibold, design: .rounded))
                }
                Spacer(minLength: 2)
                Text("\(month.total)").font(.system(size: 40, weight: .bold, design: .rounded))
                Text("Solves in 30 days").font(.system(size: 13)).foregroundStyle(.white.opacity(0.78))
                Spacer(minLength: 3)
                Label(stale ? "Check sync" : "\(month.streak)-day streak",
                      systemImage: stale ? "exclamationmark.circle.fill" : "flame.fill")
                    .foregroundStyle(Palette.orange).font(.system(size: 13, weight: .semibold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lineLimit(1).minimumScaleFactor(0.7)
            MiniGrid(month: month).frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("NeetCode. \(month.total) solves in 30 days. \(month.today.count) today. \(month.streak)-day streak. \(stale ? "Sync failed." : "")")
    }
}
