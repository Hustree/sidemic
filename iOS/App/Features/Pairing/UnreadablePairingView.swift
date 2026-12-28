import SwiftUI

struct UnreadablePairingView: View {
    let retry: () -> Void

    var body: some View {
        Page {
            StateWord(text: "Locked")
            Text("Your saved pairing could not be read just now.").font(.headline)
            Rule()
            Text("Unlock the iPhone, then try again. Your pairing is still saved.")
        } actions: {
            Button("Try Again", action: retry)
                .buttonStyle(KeyButtonStyle())
        }
    }
}
