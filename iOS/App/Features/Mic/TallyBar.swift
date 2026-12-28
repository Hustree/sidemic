import SwiftUI

/// The tally light beside the state word: solid when live, a hollow outline when muted, otherwise absent.
/// It keeps its space when absent so the word never jumps.
struct TallyBar: View {
    let status: MicViewModel.Status

    @Environment(\.theme) private var theme

    var body: some View {
        let bar = RoundedRectangle(cornerRadius: 3)
        Group {
            switch status {
            case .live: bar.fill(theme.accent)
            case .muted: bar.strokeBorder(theme.primaryText, lineWidth: 2.5)
            default: bar.hidden()
            }
        }
        .frame(width: Tokens.Size.tallyWidth)
        .accessibilityHidden(true)
    }
}
