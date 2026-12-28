import MicKit
import XCTest
@testable import SideMic

/// The test list in docs/ONBOARDING.md, one test per line of it.
@MainActor
final class OnboardingTests: XCTestCase {
    private let preferences = FakePreferences()
    private var harness = Harness(pairing: nil)

    private func launch(_ store: FakeStore = FakeStore()) -> AppModel {
        AppModel(
            store: store, mic: harness.mic,
            appearance: AppearanceSettings(store: preferences, apply: { _ in }), preferences: preferences, camera: FakeCamera())
    }

    private func flow(_ model: AppModel, file: StaticString = #filePath, line: UInt = #line) throws
        -> OnboardingViewModel {
        try XCTUnwrap(model.onboarding, file: file, line: line)
    }

    func testNewUserWalksEveryStep() throws {
        let model = launch()
        let onboarding = try flow(model)
        XCTAssertEqual(onboarding.step, .splash)
        onboarding.splashTapped()
        XCTAssertEqual(onboarding.step, .welcome)
        onboarding.getStarted()
        onboarding.nameText = "Joshua"
        onboarding.continueFromName()
        XCTAssertEqual(onboarding.step, .appearance)
        onboarding.continueFromAppearance()
        onboarding.leaveMic()
        XCTAssertEqual(onboarding.step, .ready)
        XCTAssertEqual(onboarding.storedName, "Joshua")
        onboarding.send(.next(from: .ready))
        XCTAssertNil(model.onboarding)
        XCTAssertNotNil(preferences.onboardingCompletedAt)
        XCTAssertEqual(preferences.onboardingVersion, 1)
        XCTAssertNil(launch().onboarding)
        XCTAssertEqual(harness.permission.requestCount, 0)
    }

    func testEveryStepSkipped() throws {
        let model = launch()
        let onboarding = try flow(model)
        onboarding.splashTapped()
        onboarding.getStarted()
        onboarding.skipName()
        onboarding.continueFromAppearance()
        onboarding.leaveMic()
        XCTAssertNil(onboarding.storedName)
        onboarding.send(.next(from: .ready))
        XCTAssertNil(model.preferredName)
        XCTAssertEqual(harness.capture.startCount, 0)
    }

    func testSkipSetupFinishesAtOnce() throws {
        let model = launch()
        try flow(model).finish()
        XCTAssertNil(model.onboarding)
        XCTAssertNotNil(preferences.onboardingCompletedAt)
    }

    func testNameWithSpaces() throws {
        let onboarding = try flow(launch())
        onboarding.splashTapped()
        onboarding.getStarted()
        onboarding.nameText = "  Ana \n  Maria  "
        onboarding.continueFromName()
        XCTAssertEqual(preferences.preferredName, "Ana Maria")
    }

    func testNameOfOnlySpacesAsksAgain() throws {
        let onboarding = try flow(launch())
        onboarding.splashTapped()
        onboarding.getStarted()
        onboarding.nameText = "    "
        onboarding.continueFromName()
        XCTAssertEqual(onboarding.step, .name)
        XCTAssertEqual(onboarding.nameError, "Enter a name, or tap Skip.")
        XCTAssertNil(preferences.preferredName)
        onboarding.nameText = "    "
        XCTAssertNotNil(onboarding.nameError)
        onboarding.nameText = "J"
        XCTAssertNil(onboarding.nameError)
    }

    func testVeryLongNameIsCutToForty() throws {
        let onboarding = try flow(launch())
        onboarding.splashTapped()
        onboarding.getStarted()
        onboarding.nameText = String(repeating: "abc ", count: 50)
        onboarding.continueFromName()
        let name = try XCTUnwrap(preferences.preferredName)
        XCTAssertLessThanOrEqual(name.count, 40)
        XCTAssertFalse(name.hasSuffix(" "))
    }

    func testBackKeepsTheName() throws {
        let onboarding = try flow(launch())
        onboarding.splashTapped()
        onboarding.getStarted()
        onboarding.nameText = "Joshua"
        onboarding.continueFromName()
        onboarding.path.removeLast()
        XCTAssertEqual(onboarding.step, .name)
        XCTAssertEqual(onboarding.nameText, "Joshua")
    }

    func testResumeMidway() throws {
        let first = try flow(launch())
        first.splashTapped()
        first.getStarted()
        first.skipName()
        first.continueFromAppearance()
        let resumed = try flow(launch())
        XCTAssertEqual(resumed.step, .mic)
        XCTAssertEqual(resumed.path, [.name, .appearance, .mic])
    }

    func testReturningPairedUserNeverSeesIt() {
        XCTAssertNil(launch(FakeStore(.studio)).onboarding)
    }

    func testRefusedKeychainReadShowsNoSetupAndReplacesNothing() {
        let store = FakeStore(.studio)
        store.isLocked = true
        let model = launch(store)
        XCTAssertNil(model.onboarding)
        XCTAssertTrue(model.isPairingUnreadable)
        model.handle(Pairing.laptop.url)
        XCTAssertNil(model.pendingPairing)
        model.confirmPairing()
        XCTAssertEqual(store.saved, .studio)
        store.isLocked = false
        model.becameActive()
        XCTAssertFalse(model.isPairingUnreadable)
        XCTAssertEqual(model.pairing, .studio)
    }

    func testPairingLinkDuringSetupConfirmsAndCompletes() async throws {
        let model = launch()
        let onboarding = try flow(model)
        onboarding.splashTapped()
        onboarding.getStarted()
        onboarding.skipName()
        onboarding.continueFromAppearance()
        await harness.mic.startCheck()
        model.handle(Pairing.studio.url)
        XCTAssertFalse(harness.capture.isRunning)
        XCTAssertEqual(model.pendingPairing, .studio)
        model.cancelPairing()
        XCTAssertEqual(model.onboarding?.step, .mic)
        model.handle(Pairing.studio.url)
        model.confirmPairing()
        XCTAssertNil(model.onboarding)
        XCTAssertNotNil(preferences.onboardingCompletedAt)
    }

    func testMicDeniedStillLetsThemContinue() async throws {
        harness = Harness(permission: .undetermined, pairing: nil)
        harness.permission.grantsOnRequest = false
        let onboarding = try flow(launch())
        onboarding.splashTapped()
        onboarding.getStarted()
        onboarding.skipName()
        onboarding.continueFromAppearance()
        await harness.mic.startCheck()
        XCTAssertEqual(harness.mic.status, .microphoneDenied)
        onboarding.leaveMic()
        XCTAssertEqual(onboarding.step, .ready)
    }

    func testLeavingTheMicStepReleasesTheMic() async throws {
        let onboarding = try flow(launch())
        onboarding.splashTapped()
        onboarding.getStarted()
        onboarding.skipName()
        onboarding.continueFromAppearance()
        await harness.mic.startCheck()
        onboarding.leaveMic()
        XCTAssertFalse(harness.capture.isRunning)
        onboarding.path.removeLast()
        await harness.mic.startCheck()
        onboarding.path.removeLast()
        XCTAssertFalse(harness.capture.isRunning)
    }

    func testAppearanceIsSavedAndRestored() {
        let settings = AppearanceSettings(store: preferences, apply: { _ in })
        XCTAssertEqual(settings.interface, .system)
        XCTAssertEqual(settings.accent, .standard)
        settings.interface = .dark
        settings.accent = .preset(.green)
        XCTAssertEqual(preferences.appearanceMode, "dark")
        XCTAssertEqual(preferences.accentColor, "green")
        XCTAssertEqual(launch().appearance.accent, .preset(.green))
    }

    func testNameClearedInSettings() {
        preferences.preferredName = "Joshua"
        let model = launch(FakeStore(.studio))
        XCTAssertNotNil(model.greeting)
        model.setName("   ")
        XCTAssertNil(preferences.preferredName)
        XCTAssertNil(model.greeting)
    }

    func testGreetingByHour() {
        for (hour, part) in [(4, "evening"), (5, "morning"), (11, "morning"), (12, "afternoon"),
                             (17, "afternoon"), (18, "evening"), (23, "evening")] {
            XCTAssertEqual(Greeting.text(name: "Joshua", hour: hour), "Good \(part), Joshua.")
        }
    }

    func testNoGreetingWithoutANameOrWhileOn() async {
        XCTAssertNil(Greeting.text(name: nil, hour: 9))
        preferences.preferredName = "Joshua"
        let model = launch(FakeStore(.studio))
        await harness.mic.start()
        XCTAssertNil(model.greeting)
    }

    func testTheNameNeverReachesAPacketOrPairing() async throws {
        preferences.preferredName = "Zebulon"
        let store = FakeStore(.studio)
        let model = launch(store)
        await model.mic.start()
        harness.capture.onBlock?(CapturedBlock(sampleRate: 48_000, samples: [1, 2], level: 0))
        let packet = try XCTUnwrap(harness.client?.sent.last)
        XCTAssertNil(packet.encoded().range(of: Data("Zebulon".utf8)))
        XCTAssertFalse(try XCTUnwrap(store.saved).url.absoluteString.contains("Zebulon"))
    }
}
