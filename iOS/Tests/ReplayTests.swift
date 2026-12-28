import MicKit
import XCTest
@testable import SideMic

@MainActor
final class ReducerTests: XCTestCase {
    func testOrderAndSecondTapDoesNothing() {
        var state = OnboardingState.start(.firstRun, savedStep: nil)
        XCTAssertEqual(state.step, .splash)
        state = reduce(state, .next(from: .splash))
        state = reduce(state, .next(from: .splash))
        state = reduce(state, .next(from: .splash))
        XCTAssertEqual(state.step, .welcome)
        for step in [OnboardingStep.welcome, .name, .appearance, .mic] { state = reduce(state, .next(from: step)) }
        XCTAssertEqual(state.path, [.name, .appearance, .mic, .ready])
        XCTAssertTrue(reduce(state, .next(from: .ready)).isFinished)
    }

    func testBackNeverReturnsToTheSplashOrJumpsForward() {
        let state = OnboardingState(mode: .firstRun, step: .name)
        XCTAssertEqual(reduce(state, .back(to: .welcome)).step, .welcome)
        XCTAssertEqual(reduce(state, .back(to: .splash)), state)
        XCTAssertEqual(reduce(state, .back(to: .ready)), state)
    }

    func testResume() {
        XCTAssertEqual(OnboardingState.start(.firstRun, savedStep: "splash").step, .welcome)
        XCTAssertEqual(OnboardingState.start(.firstRun, savedStep: "welcome").step, .welcome)
        XCTAssertEqual(OnboardingState.start(.firstRun, savedStep: "mic").step, .mic)
        XCTAssertEqual(OnboardingState.start(.replay, savedStep: "mic").step, .splash)
    }
}

@MainActor
final class ReplayTests: XCTestCase {
    private let preferences = FakePreferences()
    private let store = FakeStore(.studio)
    private var harness = Harness(pairing: nil)

    override func setUp() async throws {
        preferences.preferredName = "Joshua"
        preferences.appearanceMode = "dark"
        preferences.accentColor = "teal"
        preferences.keepScreenAwake = true
        preferences.onboardingCompletedAt = Date(timeIntervalSince1970: 1)
        preferences.onboardingVersion = 1
    }

    private func launch() -> AppModel {
        AppModel(store: store, mic: harness.mic,
                 appearance: AppearanceSettings(store: preferences, apply: { _ in }), preferences: preferences, camera: FakeCamera())
    }

    private var snapshot: [String] {
        ["\(store.saved?.url.absoluteString ?? "nil")", "\(preferences.preferredName ?? "nil")",
         "\(preferences.appearanceMode ?? "nil")", "\(preferences.accentColor ?? "nil")",
         "\(preferences.keepScreenAwake)", "\(preferences.onboardingStep ?? "nil")",
         "\(String(describing: preferences.onboardingCompletedAt))", "\(preferences.onboardingVersion ?? -1)"]
    }

    private func replay() throws -> (AppModel, OnboardingViewModel) {
        let model = launch()
        XCTAssertNil(model.onboarding, "returning users never see the splash")
        model.replayOnboarding()
        return (model, try XCTUnwrap(model.onboarding))
    }

    private func walk(_ onboarding: OnboardingViewModel, to step: OnboardingStep) {
        for from in OnboardingStep.allCases where from.index < step.index { onboarding.send(.next(from: from)) }
    }

    func testCancelChangesNothing() {
        let before = snapshot
        let model = launch()
        model.isShowingSettings = true
        // Cancel only dismisses the alert, so nothing is called.
        XCTAssertNil(model.onboarding)
        XCTAssertEqual(snapshot, before)
    }

    func testStartsAtTheSplashWithValuesFilledIn() throws {
        let (model, onboarding) = try replay()
        XCTAssertEqual(onboarding.step, .splash)
        XCTAssertTrue(onboarding.isReplay)
        XCTAssertEqual(onboarding.nameText, "Joshua")
        XCTAssertEqual(model.appearance.accent, .preset(.teal))
        XCTAssertEqual(model.appearance.interface, .dark)
    }

    func testFinishingKeepsEverything() throws {
        let before = snapshot
        let (model, onboarding) = try replay()
        walk(onboarding, to: .ready)
        onboarding.send(.next(from: .ready))
        XCTAssertNil(model.onboarding)
        XCTAssertEqual(snapshot, before)
    }

    func testSkippingEveryStepKeepsEverything() throws {
        let before = snapshot
        let (model, onboarding) = try replay()
        walk(onboarding, to: .name)
        onboarding.nameText = ""
        onboarding.skipName()
        onboarding.continueFromAppearance()
        onboarding.leaveMic()
        onboarding.finish()
        XCTAssertNil(model.onboarding)
        XCTAssertEqual(snapshot, before)
    }

    func testSkipSetupAndCloseAtEveryStepKeepEverything() throws {
        for step in OnboardingStep.allCases {
            let before = snapshot
            let (model, onboarding) = try replay()
            walk(onboarding, to: step)
            XCTAssertEqual(onboarding.step, step)
            onboarding.finish()
            XCTAssertNil(model.onboarding)
            XCTAssertEqual(snapshot, before, step.rawValue)
        }
    }

    func testQuittingMidwayKeepsEverythingAndDoesNotComeBack() throws {
        for step in OnboardingStep.allCases {
            let before = snapshot
            let (_, onboarding) = try replay()
            walk(onboarding, to: step)
            XCTAssertNil(launch().onboarding, step.rawValue)
            XCTAssertEqual(snapshot, before, step.rawValue)
        }
    }

    func testAChangedNameIsSaved() throws {
        let (_, onboarding) = try replay()
        walk(onboarding, to: .name)
        onboarding.nameText = "Josh"
        onboarding.continueFromName()
        XCTAssertEqual(preferences.preferredName, "Josh")
        XCTAssertEqual(store.saved, .studio)
    }

    func testReplayWhileLiveStopsTheMic() async throws {
        let model = launch()
        await model.mic.start()
        XCTAssertTrue(harness.capture.isRunning)
        model.replayOnboarding()
        XCTAssertFalse(model.mic.isOn)
        XCTAssertFalse(harness.capture.isRunning)
    }
}
