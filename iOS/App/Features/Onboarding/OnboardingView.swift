import SwiftUI

struct OnboardingView: View {
    @Bindable var onboarding: OnboardingViewModel
    let model: AppModel

    var body: some View {
        if onboarding.step == .splash {
            SplashView(name: splashName, advance: onboarding.splashTapped, frozenAt: frozenSplashTime)
                .overlay(alignment: .topTrailing) {
                    if onboarding.isReplay {
                        Button("Close", action: onboarding.finish)
                            .frame(minWidth: Tokens.Size.minimumTarget, minHeight: Tokens.Size.minimumTarget)
                            .padding(.horizontal, Tokens.Space.margin)
                    }
                }
        } else {
            steps
        }
    }

    private var splashName: String {
        #if DEBUG
        return Demo.splashName ?? AppInfo.name
        #else
        return AppInfo.name
        #endif
    }

    private var frozenSplashTime: Double? {
        #if DEBUG
        return Demo.splashTime
        #else
        return nil
        #endif
    }

    private var steps: some View {
        NavigationStack(path: $onboarding.path) {
            welcome
                .toolbar { close }
                .navigationDestination(for: OnboardingStep.self) { step in
                    Group {
                        switch step {
                        case .splash, .welcome: welcome
                        case .name: NameStep(onboarding: onboarding)
                        case .appearance: appearance
                        case .mic: mic
                        case .ready: ready
                        }
                    }
                    .toolbar { close }
                }
        }
    }

    /// Only a replay can be left: it goes back to the app as it was.
    @ToolbarContentBuilder private var close: some ToolbarContent {
        if onboarding.isReplay {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Close", action: onboarding.finish)
            }
        }
    }

    private var welcome: some View {
        Page(showsBar: true) {
            OnboardingHeading(.welcome, "Let's make this yours.")
            Text("Your iPhone is about to become your Mac's microphone. First, a few things to set up.")
                .quiet()
        } actions: {
            Button("Skip Setup", action: onboarding.finish)
                .buttonStyle(FramedButtonStyle())
            Button("Get Started", action: onboarding.getStarted)
                .buttonStyle(KeyButtonStyle())
        }
    }

    private var appearance: some View {
        AppearanceView(appearance: model.appearance) {
            VStack(alignment: .leading, spacing: Tokens.Space.compact) {
                OnboardingHeading(.appearance, "Make yourself at home.")
                Text("Pick a look. You can change it any time in Settings.").quiet()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BottomBar {
                Button("Continue", action: onboarding.continueFromAppearance)
                    .buttonStyle(KeyButtonStyle(minHeight: Tokens.Size.compactKeyHeight))
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private var mic: some View {
        MicCheckView(
            mic: model.mic, idleWord: "Say something.",
            idleDetail: "Your voice lights the grille. Nothing is sent or recorded.",
            deniedDetail: "Microphone access is off. You can allow it later in the Settings app. Continue for now.",
            step: .mic
        ) { isChecking in
            let denied = model.mic.status == .microphoneDenied
            if !isChecking && !denied {
                Button("Skip", action: onboarding.leaveMic)
                    .buttonStyle(FramedButtonStyle())
                Button("Try the Mic") {
                    Task { await model.mic.startCheck() }
                }
                .buttonStyle(KeyButtonStyle())
                .disabled(model.mic.isStarting)
            } else {
                Button("Continue", action: onboarding.leaveMic)
                    .buttonStyle(KeyButtonStyle())
            }
        }
    }

    private var ready: some View {
        let paired = model.pairing != nil
        return Page(showsBar: true) {
            OnboardingHeading(.ready, onboarding.storedName.map { "You're all set, \($0)." } ?? "You're all set.")
            Text(paired ? "Everything is ready." : "Next, connect your Mac.").quiet()
        } actions: {
            Button(paired ? "Enter the App" : "Connect Your Mac") {
                onboarding.send(.next(from: .ready))
            }
                .buttonStyle(KeyButtonStyle())
        }
    }
}

/// The step's heading, in the same voice as the state words. VoiceOver also hears the progress.
struct OnboardingHeading: View {
    private let step: OnboardingStep
    private let text: String

    init(_ step: OnboardingStep, _ text: String) {
        self.step = step
        self.text = text
    }

    var body: some View {
        // The splash is not a step to the listener.
        Headline(text)
            .accessibilityValue("Step \(step.index) of \(OnboardingStep.allCases.count - 1)")
    }
}

private struct NameStep: View {
    @Bindable var onboarding: OnboardingViewModel

    @FocusState private var isFocused: Bool
    @State private var hasArrived = false
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollViewReader { scroll in
            Page(showsBar: true) {
                OnboardingHeading(.name, "What should we call you?")
                Text("A first name or nickname is fine. It stays on this iPhone.").quiet()
                VStack(alignment: .leading, spacing: Tokens.Space.small) {
                    TextField("Name", text: $onboarding.nameText)
                        .font(.title2)
                        .textContentType(.nickname)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.continue)
                        .focused($isFocused)
                        .onSubmit(submit)
                        .padding(Tokens.Space.compact)
                        .frame(minHeight: Tokens.Size.minimumTarget)
                        .overlay(RoundedRectangle(cornerRadius: Tokens.Size.keyRadius)
                            .strokeBorder(theme.secondaryText))
                    if let error = onboarding.nameError {
                        Label {
                            Text(error)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(theme.warning)
                        }
                        .font(.subheadline)
                    }
                }
                .id("field")
            } actions: {
                Button("Continue", action: submit)
                    .buttonStyle(KeyButtonStyle(minHeight: Tokens.Size.compactKeyHeight))
            }
            // In the bar, so it stays reachable with the keyboard up on a small iPhone.
            .toolbar {
                Button("Skip") {
                    isFocused = false
                    onboarding.skipName()
                }
            }
            .onChange(of: onboarding.nameError, initial: true) { _, error in
                guard let error else { return }
                AccessibilityNotification.Announcement(error).post()
                Task {
                    try? await Task.sleep(for: .milliseconds(100))
                    scroll.scrollTo("field", anchor: .bottom)
                }
            }
            // A keyboard kept across Back would cover Continue, so it is let go on the way out.
            .onDisappear { isFocused = false }
            .task {
                // Only on the way in: a keyboard raised on the way Back would cover Continue.
                guard !hasArrived else { return }
                hasArrived = true
                // Focus only takes once the push has settled.
                try? await Task.sleep(for: .milliseconds(600))
                isFocused = true
                // Only very large text pushes the field behind the keyboard.
                guard typeSize.isAccessibilitySize || onboarding.nameError != nil else { return }
                try? await Task.sleep(for: .milliseconds(400))
                scroll.scrollTo("field", anchor: .bottom)
            }
        }
    }

    private func submit() {
        if PreferredName.clean(onboarding.nameText) != nil { isFocused = false }
        onboarding.continueFromName()
    }
}
