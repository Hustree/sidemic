import SwiftUI

/// The first thing a new user sees. Ink only: nothing here says the mic is on.
struct SplashView: View {
    let name: String
    let advance: () -> Void
    /// Holds one frame, for screenshots and review.
    var frozenAt: TimeInterval?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.theme) private var theme
    @State private var start = Date()
    @State private var isDone = false
    @State private var wordmark = CGRect.zero
    @State private var instruction = CGRect.zero

    private static let space = "splash"

    var body: some View {
        TimelineView(.animation(paused: isDone || reduceMotion || frozenAt != nil)) { context in
            let elapsed = frozenAt
                ?? (reduceMotion || isDone ? SplashFrame.duration : context.date.timeIntervalSince(start))
            content(SplashFrame.at(elapsed, letterEnds: Wordmark.letterEnds), elapsed: elapsed)
        }
        .background(theme.primaryBackground.ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture(perform: advance)
        .task {
            try? await Task.sleep(for: .seconds(SplashFrame.duration + 0.1))
            isDone = true
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), Continue")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, advance)
    }

    private func content(_ frame: SplashFrame, elapsed: TimeInterval) -> some View {
        ZStack {
            grille(frame).ignoresSafeArea()
            Wordmark(visibleLetters: frame.letters)
                .foregroundStyle(theme.primaryText)
                .frame(maxWidth: Tokens.Size.wordmark)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { wordmark = $0 }
                .padding(.horizontal, Tokens.Space.margin)
        }
        .overlay(alignment: .bottom) {
            HStack(spacing: Tokens.Space.small) {
                Image(systemName: "hand.tap.fill")
                Text("Tap anywhere to continue")
            }
            .font(.body.weight(.semibold))
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .multilineTextAlignment(.center)
            .foregroundStyle(theme.primaryText)
            .padding(Tokens.Space.compact)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { instruction = $0 }
            .padding(.bottom, Tokens.Space.medium)
            // There from the first frame, as the tap is. It only firms up once.
            .opacity(reduceMotion ? 1 : 0.6 + 0.4 * min(elapsed / 0.6, 1))
        }
        .coordinateSpace(.named(Self.space))
    }

    private func grille(_ frame: SplashFrame) -> some View {
        GeometryReader { proxy in
            // The canvas reaches under the safe areas, so measured text is moved into its space.
            let offset = proxy.frame(in: .named(Self.space)).origin
            // Read here, not inside the canvas, so a new measurement redraws even when the timeline is paused.
            let word = wordmark.offsetBy(dx: -offset.x, dy: -offset.y)
            let hint = instruction.offsetBy(dx: -offset.x, dy: -offset.y)
            Canvas { context, size in
                guard word.width > 0 else { return }
                let pitch = Tokens.Size.grillePitch
                let hole = Tokens.Size.grilleHole
                let band = word.height / 2 + pitch / 2
                var unlit = Path()
                var lit = Path()
                for point in GrilleLattice(size: size).points {
                    // The strip holding the instruction stays plain.
                    if point.y + hole >= hint.minY { continue }
                    let across = Double((point.x - word.minX) / word.width)
                    let rise = abs(point.y - word.midY)
                    if rise <= band && frame.isCleared(across: across) { continue }
                    let dot = CGRect(x: point.x - hole / 2, y: point.y - hole / 2, width: hole, height: hole)
                    let fromCentre = point.x - word.midX
                    if frame.isLit(
                        column: Int((fromCentre / pitch).rounded()),
                        offCentre: Double(abs(fromCentre) / (size.width / 2)),
                        rise: Double(rise), across: across) {
                        lit.addEllipse(in: dot)
                    } else {
                        unlit.addEllipse(in: dot)
                    }
                }
                context.fill(unlit, with: .color(theme.grilleHole))
                context.fill(lit, with: .color(theme.primaryText))
            }
        }
        .accessibilityHidden(true)
    }
}
