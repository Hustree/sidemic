import SwiftUI

struct MicView: View {
    @Bindable var model: AppModel

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.theme) private var theme
    private var mic: MicViewModel { model.mic }
    private var macName: String { mic.pairing?.macName ?? "your Mac" }

    var body: some View {
        GrillePage(mic: mic) {
            HStack {
                Spacer()
                Button {
                    model.isShowingSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.title3)
                        .frame(width: Tokens.Size.minimumTarget, height: Tokens.Size.minimumTarget,
                               alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .accessibilityShowsLargeContentViewer()
            }
            StatusHeader(
                status: mic.status,
                text: StatusText(status: mic.status, macName: macName, errorMessage: mic.errorMessage),
                spokenName: macName
            ) {
                VStack(alignment: .leading, spacing: Tokens.Space.hairline) {
                    HStack(spacing: Tokens.Space.small) {
                        DeskIcon(.mac, size: 20)
                        Text(macName).font(.headline)
                    }
                    .accessibilityHidden(true)
                    if let greeting = model.greeting {
                        Text(greeting).font(.subheadline).quiet()
                    }
                }
            }
        } controls: {
            controls
        }
        .sheet(isPresented: $model.isShowingSettings) {
            SettingsView(model: model)
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: mic.isOn)
        .sensoryFeedback(.impact(weight: .heavy, intensity: 1), trigger: mic.isMuted)
        .onChange(of: scenePhase == .active && !model.isShowingSettings, initial: true) { _, visible in
            mic.setMeterVisible(visible)
        }
    }

    /// Stop sits apart from the big key, so muting can never end the session by mistake.
    @ViewBuilder private var controls: some View {
        if mic.isOn || mic.isStarting {
            Button {
                mic.stop()
            } label: {
                HStack(spacing: Tokens.Space.small) {
                    DeskIcon(.stop, size: 18)
                    Text("Stop mic")
                }
            }
            .buttonStyle(FramedButtonStyle())
            .padding(.bottom, Tokens.Space.small)
            .accessibilityHint("Stops sending audio to your Mac")
            .accessibilityShowsLargeContentViewer()
        }
        if mic.status == .microphoneDenied || mic.status == .networkDenied {
            OpenSettingsKey()
        } else if mic.isOn {
            Button(action: mic.toggleMute) {
                HStack(spacing: Tokens.Space.compact) {
                    DeskIcon(mic.isMuted ? .mic : .micMuted)
                    Text(mic.isMuted ? "Unmute" : "Mute")
                }
            }
            .buttonStyle(KeyButtonStyle(isOutlined: mic.isMuted))
            .accessibilityLabel("Mute")
            .accessibilityValue(mic.isMuted ? "On" : "Off")
            .accessibilityHint("Your Mac hears silence while muted")
            .accessibilityAddTraits(mic.isMuted ? .isSelected : [])
            .accessibilityInputLabels(mic.isMuted ? ["Unmute", "Mute"] : ["Mute"])
            .accessibilityShowsLargeContentViewer()
        } else {
            Button {
                Task { await mic.start() }
            } label: {
                HStack(spacing: Tokens.Space.compact) {
                    DeskIcon(.mic)
                    Text(mic.isStarting ? "Starting" : "Start mic")
                }
            }
            .buttonStyle(KeyButtonStyle())
            .disabled(mic.isStarting)
            .accessibilityHint("Starts sending audio to your Mac")
            .accessibilityShowsLargeContentViewer()
        }
    }
}

/// Words on top, the grille filling what is left, controls in thumb reach.
struct GrillePage<Header: View, Controls: View>: View {
    let mic: MicViewModel
    var showsBar = false
    @ViewBuilder let header: Header
    @ViewBuilder let controls: Controls

    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.medium) {
                    header
                    // The grille answers "can they hear me", so it stays dark while nothing is being heard.
                    GrilleView(level: mic.status == .live || mic.status == .checking ? mic.level : 0, isShut: mic.isMuted, isLive: mic.status == .live)
                        .frame(maxWidth: .infinity, minHeight: Tokens.Size.grilleMinimumHeight,
                               maxHeight: .infinity)
                }
                .padding(.horizontal, Tokens.Space.margin)
                .padding(.vertical, Tokens.Space.small)
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: Tokens.Space.small) { controls }
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Tokens.Space.margin)
                .padding(.vertical, Tokens.Space.small)
                .background(theme.primaryBackground)
        }
        .foregroundStyle(theme.primaryText)
        .background(theme.primaryBackground)
        .toolbar(showsBar ? .visible : .hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }
}
