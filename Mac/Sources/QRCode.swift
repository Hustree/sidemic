import CoreImage.CIFilterBuiltins
import SwiftUI

enum QRCode {
    /// One pixel per module. Scale it up without interpolation.
    static func image(for text: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}

/// Always dark on white, so a camera can read it in Dark Mode too.
struct PairingCode: View {
    let url: URL
    var side: CGFloat = 200

    var body: some View {
        if let image = QRCode.image(for: url.absoluteString) {
            Image(decorative: image, scale: 1)
                .interpolation(.none)
                .resizable()
                .frame(width: side, height: side)
                .padding(12)
                .background(Theme.codeBackground)
                .accessibilityElement()
                .accessibilityLabel("Pairing code. Scan it with \(AppName.display) on your iPhone.")
                .accessibilityAddTraits(.isImage)
        } else {
            Text("The pairing code could not be drawn. Quit SideMic and open it again.")
        }
    }
}
