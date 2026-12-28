import SwiftUI

struct NotPairedView: View {
    let scan: () -> Void
    let tryMic: () -> Void

    var body: some View {
        Page {
            StateWord(text: "Not paired")
            section("On your Mac", "Open \(AppInfo.name). It shows a pairing code.")
            section("Then on this iPhone",
                    "Tap Scan to connect and point at the code. Keep both devices on the same Wi-Fi network.")
            Rule()
            VStack(alignment: .leading, spacing: Tokens.Space.small) {
                Text("The free \(AppInfo.name) app for Mac is required to use this iPhone as a Mac microphone. "
                     + "Get it on your Mac at")
                    .quiet()
                Text(verbatim: AppLinks.macApp)
                    .fontWeight(.semibold)
                    .textSelection(.enabled)
            }
            .font(.subheadline)
            if let url = AppLinks.privacyPolicy {
                Link("Privacy Policy", destination: url)
                    .font(.footnote)
                    .underline()
                    .frame(minHeight: Tokens.Size.minimumTarget)
            }
        } actions: {
            Button(action: tryMic) {
                HStack(spacing: Tokens.Space.small) {
                    DeskIcon(.mic, size: 18)
                    Text("Try a mic check")
                }
            }
            .buttonStyle(FramedButtonStyle())
            Button(action: scan) {
                HStack(spacing: Tokens.Space.compact) {
                    DeskIcon(.scan)
                    Text("Scan to connect")
                }
            }
            .buttonStyle(KeyButtonStyle())
            .accessibilityHint("Opens the camera to read the code on your Mac")
            .accessibilityShowsLargeContentViewer()
        }
    }

    private func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.small) {
            Text(title).font(.headline)
            Text(text)
        }
        .accessibilityElement(children: .combine)
    }
}
