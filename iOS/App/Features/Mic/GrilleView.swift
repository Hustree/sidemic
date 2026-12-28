import SwiftUI

/// The face of the microphone, and the level meter. Voice lights the holes from the centre outward.
/// It redraws only when the level changes, which the view model caps at 20 times a second.
struct GrilleView: View {
    let level: Float
    /// Muting shutters every hole into a flat slot, so the state reads by shape.
    let isShut: Bool
    /// The accent only while audio is really reaching the Mac.
    let isLive: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, size in
            let hole = Tokens.Size.grilleHole
            let lattice = GrilleLattice(size: size)
            let (width, height) = (lattice.width, lattice.height)
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)

            // Room noise sits near 0.2 on the meter scale and should not light anything.
            let strength = CGFloat(min(max((level - 0.2) / 0.65, 0), 1))
            let reach = reduceMotion ? .infinity : strength * hypot(width, height) / 2

            var unlit = Path()
            var lit = Path()
            for point in lattice.points {
                if isShut {
                    unlit.addRoundedRect(
                        in: CGRect(x: point.x - hole * 0.7, y: point.y - 1.5, width: hole * 1.4, height: 3),
                        cornerSize: CGSize(width: 1.5, height: 1.5))
                    continue
                }
                let dot = CGRect(x: point.x - hole / 2, y: point.y - hole / 2, width: hole, height: hole)
                if strength > 0, hypot(point.x - centre.x, point.y - centre.y) <= reach {
                    lit.addEllipse(in: dot)
                } else {
                    unlit.addEllipse(in: dot)
                }
            }
            context.fill(unlit, with: .color(isShut ? theme.grilleShutter : theme.grilleHole))
            if reduceMotion { context.opacity = 0.2 + 0.8 * Double(strength) }
            context.fill(lit, with: .color(isLive ? theme.accent : theme.secondaryText))
        }
        .accessibilityHidden(true)
    }
}

/// Where the holes sit: a hexagonal field centred in the space given.
struct GrilleLattice {
    var points: [CGPoint] = []
    var width: CGFloat = 0
    var height: CGFloat = 0

    init(size: CGSize) {
        let pitch = Tokens.Size.grillePitch
        let hole = Tokens.Size.grilleHole
        let rowHeight = pitch * 0.866
        let columns = Int((size.width - pitch / 2 - hole) / pitch) + 1
        let rows = Int((size.height - hole) / rowHeight) + 1
        guard columns > 1, rows > 1 else { return }
        width = CGFloat(columns - 1) * pitch + pitch / 2
        height = CGFloat(rows - 1) * rowHeight
        let origin = CGPoint(x: (size.width - width) / 2, y: (size.height - height) / 2)
        for row in 0..<rows {
            let inset = row.isMultiple(of: 2) ? 0 : pitch / 2
            for column in 0..<columns {
                points.append(CGPoint(
                    x: origin.x + inset + CGFloat(column) * pitch, y: origin.y + CGFloat(row) * rowHeight))
            }
        }
    }
}
