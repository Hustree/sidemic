import MicKit
import XCTest
@testable import SideMic

@MainActor
final class MicCheckTests: XCTestCase {
    private let block = CapturedBlock(sampleRate: 48_000, samples: [100], level: 0.5)

    func testCheckLightsTheMeterWithoutAnyClient() async {
        let h = Harness(pairing: nil)
        await h.mic.startCheck()
        XCTAssertEqual(h.mic.status, .checking)
        XCTAssertTrue(h.capture.isRunning)
        XCTAssertTrue(h.clients.all.isEmpty)
        XCTAssertFalse(h.mic.isOn)
        h.capture.onBlock?(block)
        await eventually { h.mic.level > 0 }
    }

    func testPermissionIsAskedOnlyWhenTheCheckStarts() async {
        let h = Harness(permission: .undetermined, pairing: nil)
        XCTAssertEqual(h.permission.requestCount, 0)
        await h.mic.startCheck()
        XCTAssertEqual(h.permission.requestCount, 1)
    }

    func testDeniedCheckStartsNothing() async {
        let h = Harness(permission: .denied, pairing: nil)
        await h.mic.startCheck()
        XCTAssertEqual(h.mic.status, .microphoneDenied)
        XCTAssertEqual(h.capture.startCount, 0)
    }

    func testStoppingLeavingAndBackgroundingReleaseTheMic() async {
        let h = Harness(pairing: nil)
        let model = AppModel(store: FakeStore(), mic: h.mic,
                             appearance: AppearanceSettings(store: h.preferences, apply: { _ in }),
                             preferences: h.preferences, camera: FakeCamera())
        model.openMicCheck()
        await h.mic.startCheck()
        await h.mic.toggle()
        XCTAssertFalse(h.capture.isRunning)

        await h.mic.startCheck()
        model.closeMicCheck()
        XCTAssertFalse(h.capture.isRunning)
        XCTAssertFalse(model.isShowingMicCheck)

        await h.mic.startCheck()
        h.mic.enteredBackground()
        XCTAssertFalse(h.capture.isRunning)
        XCTAssertEqual(h.mic.status, .off)
    }

    func testPairingLinkEndsTheCheck() async {
        let h = Harness(pairing: nil)
        let model = AppModel(store: FakeStore(), mic: h.mic,
                             appearance: AppearanceSettings(store: h.preferences, apply: { _ in }),
                             preferences: h.preferences, camera: FakeCamera())
        model.openMicCheck()
        await h.mic.startCheck()
        model.handle(Pairing.studio.url)
        XCTAssertFalse(h.capture.isRunning)
        XCTAssertEqual(model.pendingPairing, .studio)
    }
}

@MainActor
final class UnreachableReleaseTests: XCTestCase {
    private let timeout = Duration.milliseconds(30)

    private func running() async -> Harness {
        let h = Harness(timeout: timeout)
        await h.mic.start()
        return h
    }

    private func wait() async { try? await Task.sleep(for: .milliseconds(100)) }

    func testDefaultTimeoutIsFiveMinutes() {
        XCTAssertTrue(MicViewModel.unreachableMessage.contains("5 minutes"))
    }

    func testUnreachableInBackgroundReleasesTheMicAndSaysWhy() async {
        let h = await running()
        h.mic.enteredBackground()
        await eventually { !h.mic.isOn }
        XCTAssertFalse(h.capture.isRunning)
        XCTAssertEqual(h.mic.errorMessage, MicViewModel.unreachableMessage)
        h.mic.becameActive()
        XCTAssertEqual(h.mic.errorMessage, MicViewModel.unreachableMessage)
    }

    func testForegroundNeverTimesOut() async {
        let h = await running()
        await wait()
        XCTAssertTrue(h.mic.isOn)
    }

    func testMutedAndConnectedKeepsRunning() async {
        let h = await running()
        h.client?.onStateChange?(.connected)
        await eventually { h.mic.status == .live }
        h.mic.toggleMute()
        h.mic.enteredBackground()
        await wait()
        XCTAssertTrue(h.mic.isOn)
        XCTAssertEqual(h.mic.status, .muted)
    }

    func testLosingTheMacInBackgroundStartsTheClockAndReconnectingCancelsIt() async {
        let h = Harness(timeout: .milliseconds(200))
        await h.mic.start()
        h.client?.onStateChange?(.connected)
        h.mic.enteredBackground()
        h.client?.onStateChange?(.searching)
        try? await Task.sleep(for: .milliseconds(20))
        h.client?.onStateChange?(.connected)
        try? await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(h.mic.isOn)
        h.client?.onStateChange?(.searching)
        await eventually { !h.mic.isOn }
    }

    func testReturningToTheAppCancelsTheClock() async {
        let h = await running()
        h.mic.enteredBackground()
        h.mic.becameActive()
        await wait()
        XCTAssertTrue(h.mic.isOn)
    }
}
