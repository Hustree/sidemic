import SwiftUI

struct ScanView: View {
    let state: AppModel.ScanState
    let replacing: String?
    let found: (String) -> Void
    let failed: () -> Void
    let cancel: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.theme) private var theme

    private static let wrongCode = "That is not a \(AppInfo.name) code. Point at the one on your Mac."

    var body: some View {
        switch state {
        case .starting, .scanning, .wrongCode: camera
        case .denied:
            blocked("Camera access is off.",
                    "Turn on Camera for \(AppInfo.name) in the Settings app, or scan the code with the Camera app.")
        case .unavailable:
            blocked("The scanner is not available right now.",
                    "Scan the code with the Camera app instead, then tap the \(AppInfo.name) link.")
        }
    }

    private var camera: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.medium) {
            StateWord(text: "Scan")
            Text("Open \(AppInfo.name) on your Mac and point at its code.")
                .fixedSize(horizontal: false, vertical: true)
            viewfinder
            Group {
                if state == .wrongCode {
                    Label {
                        Text(Self.wrongCode)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(theme.warning)
                    }
                    .fontWeight(.semibold)
                } else {
                    Text(replacing.map { "This will replace your pairing with \($0). You confirm first." }
                         ?? "Your voice goes only to the Mac you scan, and only when you start the mic.")
                        .quiet()
                }
            }
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(Tokens.Space.margin)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BottomBar {
                Button("Cancel", role: .cancel, action: cancel).buttonStyle(FramedButtonStyle())
            }
        }
        .foregroundStyle(theme.primaryText)
        .background(theme.primaryBackground)
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: state) { _, new in
            if new == .wrongCode { AccessibilityNotification.Announcement(Self.wrongCode).post() }
        }
    }

    private var viewfinder: some View {
        // Holds the space while the permission alert is up.
        theme.secondaryBackground
            .overlay {
                if state != .starting {
                    #if DEBUG
                    if Demo.requested == nil { scanner }
                    #else
                    scanner
                    #endif
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Size.keyRadius))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Size.keyRadius).strokeBorder(theme.separator))
            .accessibilityElement()
            .accessibilityLabel("Camera. Point it at the code on your Mac.")
    }

    private var scanner: some View {
        CodeScanner(isActive: scenePhase == .active, found: found, failed: failed)
    }

    private func blocked(_ what: String, _ next: String) -> some View {
        Page {
            StateWord(text: "No camera")
            Text(what).font(.headline)
            Rule()
            Text(next)
        } actions: {
            Button("Cancel", role: .cancel, action: cancel).buttonStyle(FramedButtonStyle())
            if state == .denied { OpenSettingsKey() }
        }
    }
}
