import MicKit
import SwiftUI
import Vision
import XCTest

/// Renders every panel state in light and dark. Set SNAPSHOT_DIR to keep the images.
@MainActor
final class PanelImageTests: XCTestCase {
    private func harness(configure: (Harness) -> Void = { _ in }, then act: (Harness) -> Void = { _ in }) -> Harness {
        let h = Harness(configure: configure)
        act(h)
        return h
    }

    private var states: [(String, Harness)] {
        [("not-paired", harness()),
         ("waiting", harness(configure: { $0.history.hasConnected = true; $0.store.saved = .generate(macName: "Studio Mac") })),
         ("live", harness(then: { $0.server.onConnectedChange?(true); $0.server.onPacket?($0.packet()) })),
         ("muted", harness(then: { $0.server.onConnectedChange?(true); $0.server.onPacket?($0.packet(muted: true)) })),
         ("driver-missing", harness(configure: { $0.output.hasDevice = false })),
         ("output-failed", harness(configure: { $0.output.failure = "The Mac did not switch to the SideMic device." })),
         ("listener-error", harness(then: { $0.server.onListenerError?("The network is down.") })),
         ("reset-confirm", harness(then: { $0.server.onConnectedChange?(true); $0.model.isConfirmingReset = true }))]
    }

    func testEveryStateRendersAndCodesDecode() throws {
        let folder = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"].map { URL(fileURLWithPath: $0) }
        for (name, h) in states {
            for scheme in [ColorScheme.light, .dark] {
                let image = try XCTUnwrap(render(PanelView(model: h.model, previewLevel: 0.7), scheme), name)
                if let folder {
                    let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                    try png?.write(to: folder.appendingPathComponent("\(name)-\(scheme == .dark ? "dark" : "light").png"))
                }
                XCTAssertTrue(isMonochrome(image), "\(name) has colour in it")
                if h.model.showsCode {
                    let payload = try XCTUnwrap(decode(image), "no readable code in \(name)")
                    XCTAssertEqual(Pairing(url: try XCTUnwrap(URL(string: payload))), h.model.pairing)
                } else {
                    XCTAssertNil(decode(image), "\(name) should not show the code")
                }
            }
        }
    }

    func testConnectWindowShowsAScannableCodeUntilConnected() throws {
        let folder = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"].map { URL(fileURLWithPath: $0) }
        let cases: [(String, Harness)] = [
            ("connect", harness()),
            ("connect-attention", harness(configure: { $0.output.hasDevice = false })),
            ("connect-done", harness(then: { $0.server.onConnectedChange?(true) })),
            ("connect-again", harness(then: {
                $0.server.onConnectedChange?(true)
                $0.server.onConnectedChange?(false)
            })),
            ("connect-asked", harness(then: {
                $0.server.onConnectedChange?(true)
                $0.server.onConnectedChange?(false)
                $0.model.isCodeRequested = true
            }))]
        for (name, h) in cases {
            for scheme in [ColorScheme.light, .dark] {
                let image = try XCTUnwrap(render(ConnectView(model: h.model, done: {}), scheme), name)
                if let folder {
                    let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                    try png?.write(to: folder.appendingPathComponent("\(name)-\(scheme == .dark ? "dark" : "light").png"))
                }
                let payload = decode(image).flatMap(URL.init(string:)).flatMap(Pairing.init(url:))
                let isHidden = name == "connect-done" || name == "connect-again"
                XCTAssertEqual(payload, isHidden ? nil : h.model.pairing, name)
            }
        }
    }

    func testInputPromptRenders() throws {
        let folder = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"].map { URL(fileURLWithPath: $0) }
        for (name, prompt) in [("prompt-ask", InputSwitcher.Prompt.ask), ("prompt-switched", .switched)] {
            for scheme in [ColorScheme.light, .dark] {
                let view = InputPromptView(input: quietSwitcher(), prompt: prompt)
                let image = try XCTUnwrap(render(view, scheme), name)
                if let folder {
                    let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                    try png?.write(to: folder.appendingPathComponent("\(name)-\(scheme == .dark ? "dark" : "light").png"))
                }
            }
        }
    }

    /// The Mac panel uses neutral tokens only.
    private func isMonochrome(_ image: CGImage) -> Bool {
        let bitmap = NSBitmapImageRep(cgImage: image)
        for x in stride(from: 0, to: bitmap.pixelsWide, by: 3) {
            for y in stride(from: 0, to: bitmap.pixelsHigh, by: 3) {
                guard let colour = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
                let parts = [colour.redComponent, colour.greenComponent, colour.blueComponent]
                if (parts.max() ?? 0) - (parts.min() ?? 0) > 0.05 { return false }
            }
        }
        return true
    }

    /// An offscreen hosting view draws the system controls, which ImageRenderer leaves blank. No window opens.
    private func render(_ content: some View, _ scheme: ColorScheme) -> CGImage? {
        let view = NSHostingView(rootView: content.environment(\.colorScheme, scheme))
        view.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        view.frame = CGRect(origin: .zero, size: view.fittingSize)
        view.layoutSubtreeIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap.cgImage
    }

    private func decode(_ image: CGImage) -> String? {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return request.results?.first?.payloadStringValue
    }
}
