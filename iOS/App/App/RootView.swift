import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let onboarding = model.onboarding, model.problem == nil, model.pendingPairing == nil {
                OnboardingView(onboarding: onboarding, model: model)
            } else {
                NavigationStack { screen }
            }
        }
        .modifier(Themed(accent: model.appearance.accent))
        .sensoryFeedback(.success, trigger: model.pairing) { _, new in new != nil }
        .onAppear(perform: model.appearance.applyNow)
        .onOpenURL(perform: model.handle)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.becameActive() }
            if phase == .background { model.mic.enteredBackground() }
        }
    }

    @ViewBuilder private var screen: some View {
        if let problem = model.problem {
            PairingProblemView(problem: problem, dismiss: model.dismissProblem)
        } else if model.isPairingUnreadable {
            UnreadablePairingView(retry: model.readPairing)
        } else if let pending = model.pendingPairing {
            PairConfirmView(
                macName: pending.macName, replacing: model.pairing?.macName, fromLink: model.isPendingFromLink,
                confirm: model.confirmPairing, cancel: model.cancelPairing)
        } else if let scan = model.scan {
            ScanView(
                state: scan, replacing: model.pairing?.macName,
                found: model.scanned, failed: model.scannerFailed, cancel: model.closeScanner)
        } else if model.pairing != nil {
            MicView(model: model)
        } else if model.isShowingMicCheck {
            StandaloneMicCheck(mic: model.mic, done: model.closeMicCheck)
        } else {
            NotPairedView(scan: { Task { await model.openScanner() } }, tryMic: model.openMicCheck)
        }
    }
}
