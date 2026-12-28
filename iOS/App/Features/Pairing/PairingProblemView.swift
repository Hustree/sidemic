import SwiftUI

struct PairingProblemView: View {
    let problem: AppModel.PairingProblem
    let dismiss: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        Page {
            StateWord(text: problem == .invalidLink ? "Bad code" : "Not saved")
            Label {
                Text(what)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(theme.warning)
            }
            .font(.headline)
            Rule()
            Text(next)
        } actions: {
            Button("OK", action: dismiss)
                .buttonStyle(KeyButtonStyle())
        }
    }

    private var what: String {
        switch problem {
        case .invalidLink: "That pairing link did not work."
        case .saveFailed: "The pairing could not be saved on this iPhone."
        }
    }

    private var next: String {
        switch problem {
        case .invalidLink: "Open \(AppInfo.name) on your Mac, show the code again and scan it again."
        case .saveFailed: "Unlock the iPhone and scan the code on your Mac again."
        }
    }
}
