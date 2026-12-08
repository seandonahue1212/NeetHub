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

/// GitHub-style weeks run down columns, with no cells after today.
struct ContributionGrid: View {
    let month: Month
    let tinted: Bool
    var wide = false
    var stale = false
    private var days: [Day] { wide ? month.wideDays : month.contributionDays }
    private var columns: Int { wide ? Month.mediumWeeks : Month.smallWeeks }
    @Environment(\.displayScale) private var scale

    private static let opacity = [0.10, 0.25, 0.50, 0.75, 1.0]
    static let background = Color(white: 11.0 / 255)
    private static let gray = [21, 37, 64, 90, 117]

    var body: some View {
        GeometryReader { proxy in
            // Keep squares the same size in both families. Distribute the extra width
            // across the gaps so the first and last weeks align with the inset.
            let size = proxy.size
            let cell = min(size.height / 8.5, size.width / (CGFloat(columns) * 1.2 - 0.2))
            let xPitch = (size.width - cell) / CGFloat(columns - 1)
            let yPitch = (size.height - cell) / 6
            let side = snap(cell)
            ZStack(alignment: .topLeading) {
                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                    let level = min(day.count, 4)
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(tinted ? Color.white : Color(white: Double(Self.gray[level]) / 255))
                        // Tinted Home Screens replace opaque colors. Encode intensity in alpha.
                        .opacity(tinted ? Self.opacity[level] : 1)
                        .frame(width: side, height: side)
                        .offset(x: snap(CGFloat(index / 7) * xPitch),
                                y: snap(CGFloat(index % 7) * yPitch))
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .circular))
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("LeetBoard. \(days.reduce(0) { $0 + $1.count }) solves in \(days.count) days. \(month.today.count) today. \(stale ? "Sync failed." : "")")
    }

    private func snap(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
}
