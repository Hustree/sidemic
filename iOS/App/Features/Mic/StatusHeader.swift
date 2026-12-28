import SwiftUI

/// Tally bar, state word, an optional line under it, then what to do next.
struct StatusHeader<Subtitle: View>: View {
    let status: MicViewModel.Status
    let text: StatusText
    let spokenName: String
    @ViewBuilder let subtitle: Subtitle

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.compact) {
            HStack(spacing: Tokens.Space.compact) {
                if status == .live || status == .muted {
                    TallyBar(status: status)
                }
                StateWord(text: text.word)
                    .accessibilityLabel("\(text.word), \(spokenName)")
            }
            .fixedSize(horizontal: false, vertical: true)
            subtitle
            Rule()
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.small) {
                if let symbol = text.symbol {
                    icon(symbol)
                }
                Text(text.detail).quiet().fixedSize(horizontal: false, vertical: true)
            }
            .font(.subheadline)
        }
    }

    @ViewBuilder private func icon(_ symbol: StatusText.Symbol) -> some View {
        switch symbol {
        case .micOff: DeskIcon(.micMuted, size: 18)
        case .warning: system("exclamationmark.triangle.fill").foregroundStyle(theme.warning)
        case .noWifi: system("wifi.slash")
        case .call: system("phone.fill")
        case .retry: system("arrow.clockwise")
        case .networkOff: system("network.slash")
        }
    }

    private func system(_ name: String) -> some View {
        Image(systemName: name).accessibilityHidden(true)
    }
}
