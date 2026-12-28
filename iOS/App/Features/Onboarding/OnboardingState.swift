/// The steps in order. Adding or removing one changes this list and its view only.
enum OnboardingStep: String, CaseIterable, Hashable {
    case splash, welcome, name, appearance, mic, ready

    var index: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

struct OnboardingState: Equatable {
    enum Mode: Equatable { case firstRun, replay }

    /// Stored on completion, so a later version can show only what is new.
    static let version = 1

    var mode: Mode
    var step: OnboardingStep
    var isFinished = false

    /// A replay always starts at the splash. A first run resumes where it stopped,
    /// except that closing during the splash or welcome comes back to the welcome.
    static func start(_ mode: Mode, savedStep: String?) -> OnboardingState {
        guard mode == .firstRun, let saved = savedStep.flatMap(OnboardingStep.init) else {
            return OnboardingState(mode: mode, step: .splash)
        }
        return OnboardingState(mode: mode, step: saved == .splash ? .welcome : saved)
    }

    /// The pushed screens, for native navigation. The splash and welcome are roots.
    var path: [OnboardingStep] {
        let first = OnboardingStep.name.index
        return step.index < first ? [] : Array(OnboardingStep.allCases[first...step.index])
    }
}

enum OnboardingEvent: Equatable {
    /// Carries the step it was sent from, so a second tap does nothing.
    case next(from: OnboardingStep)
    case back(to: OnboardingStep)
    /// Skip Setup, the last button, Close and a confirmed pairing.
    case finish
}

func reduce(_ state: OnboardingState, _ event: OnboardingEvent) -> OnboardingState {
    guard !state.isFinished else { return state }
    var new = state
    switch event {
    case .next(let from):
        guard from == state.step else { return state }
        let next = state.step.index + 1
        if next < OnboardingStep.allCases.count {
            new.step = OnboardingStep.allCases[next]
        } else {
            new.isFinished = true
        }
    case .back(let target):
        // Never back to the splash, never forward.
        guard target.index < state.step.index, target != .splash else { return state }
        new.step = target
    case .finish:
        new.isFinished = true
    }
    return new
}
