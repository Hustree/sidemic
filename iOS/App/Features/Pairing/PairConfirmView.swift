import SwiftUI

struct PairConfirmView: View {
    let macName: String
    let replacing: String?
    let fromLink: Bool
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        Page {
            StateWord(text: "Pair?")
            HStack(spacing: Tokens.Space.compact) {
                DeskIcon(.mac, size: 32)
                Text(macName).font(.title.weight(.semibold))
            }
            Rule()
            if fromLink {
                Text("This came from a link, so continue only if you just scanned your own Mac's code.")
                    .fontWeight(.semibold)
            }
            Text("When you start the mic, your voice goes to this Mac. Only pair with a Mac you trust.")
            if let replacing {
                Text("This replaces your pairing with \(replacing).").fontWeight(.semibold)
            }
        } actions: {
            Button("Cancel", role: .cancel, action: cancel)
                .buttonStyle(FramedButtonStyle())
            Button("Pair with this Mac", action: confirm)
                .buttonStyle(KeyButtonStyle())
        }
    }
}
