import SwiftUI

/// The level meter: a field of round holes that light from the centre outwards.
struct Grille: View {
    /// 0 to 1, from real audio.
    let level: Double
    let lit: Color
    let unlit: Color
    var reduceMotion = false

    private static let pitch: CGFloat = 11
    private static let hole: CGFloat = 6

    var body: some View {
        Canvas { context, size in
            let rowHeight = Self.pitch * 0.866
            let rows = Int((size.height - Self.hole) / rowHeight) + 1
            let columns = Int((size.width - Self.hole) / Self.pitch)
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let width = CGFloat(columns) * Self.pitch + Self.pitch / 2
            let height = CGFloat(rows - 1) * rowHeight
            for row in 0..<rows {
                // Alternate rows are offset by half a hole, with one hole fewer, so the field stays symmetrical.
                let offset = row % 2 == 0 ? 0 : Self.pitch / 2
                for column in 0..<(row % 2 == 0 ? columns + 1 : columns) {
                    let point = CGPoint(
                        x: centre.x - width / 2 + Self.pitch / 4 + offset + CGFloat(column) * Self.pitch,
                        y: centre.y - height / 2 + CGFloat(row) * rowHeight)
                    let dot = Path(ellipseIn: CGRect(
                        x: point.x - Self.hole / 2, y: point.y - Self.hole / 2, width: Self.hole, height: Self.hole))
                    context.fill(dot, with: .color(unlit))
                    guard level > 0 else { continue }
                    if reduceMotion {
                        context.opacity = level
                        context.fill(dot, with: .color(lit))
                        context.opacity = 1
                    } else {
                        // A little flatter than an ellipse, so a normal voice reaches the top and bottom rows.
                        let distance = hypot(
                            (point.x - centre.x) / (size.width / 2), 0.7 * (point.y - centre.y) / (size.height / 2))
                        if distance <= level { context.fill(dot, with: .color(lit)) }
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
