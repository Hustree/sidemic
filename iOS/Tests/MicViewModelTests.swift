import XCTest
@testable import SideMic

@MainActor
final class MicViewModelTests: XCTestCase {
    private let block = CapturedBlock(sampleRate: 48_000, samples: [100, -200, 300], level: 0.5)

    func testNothingRunsUntilTheUserStarts() {
        let h = Harness()
        XCTAssertEqual(h.mic.status, .off)
        XCTAssertEqual(h.capture.startCount, 0)
        XCTAssertTrue(h.clients.all.isEmpty)
    }

    func testStartAsksForPermissionThenSearches() async {
        let h = Harness(permission: .undetermined)
        await h.mic.start()
        XCTAssertEqual(h.permission.requestCount, 1)
        XCTAssertTrue(h.capture.isRunning)
        XCTAssertEqual(h.client?.isStarted, true)
        XCTAssertEqual(h.mic.status, .searching)
    }

    func testPermissionDeniedStartsNothing() async {
        let h = Harness(permission: .undetermined)
        h.permission.grantsOnRequest = false
        await h.mic.start()
        XCTAssertEqual(h.mic.status, .microphoneDenied)
        XCTAssertFalse(h.mic.isOn)
        XCTAssertEqual(h.capture.startCount, 0)
        XCTAssertTrue(h.clients.all.isEmpty)
    }

    func testDeniedClearsAfterAllowingInSettings() async {
        let h = Harness(permission: .denied)
        XCTAssertEqual(h.mic.status, .microphoneDenied)
        h.permission.state = .granted
        h.mic.becameActive()
        XCTAssertEqual(h.mic.status, .off)
    }

    func testStartWithoutPairingDoesNothing() async {
        let h = Harness(pairing: nil)
        await h.mic.start()
        XCTAssertFalse(h.mic.isOn)
        XCTAssertEqual(h.capture.startCount, 0)
    }

    func testCaptureFailureExplainsAndStops() async {
        let h = Harness()
        h.capture.startError = CaptureError()
        await h.mic.start()
        XCTAssertFalse(h.mic.isOn)
        XCTAssertEqual(h.mic.status, .off)
        XCTAssertEqual(h.mic.errorMessage, CaptureError().errorDescription)
        XCTAssertEqual(h.client?.isStarted, false)
    }

    func testBlocksAreSentWithHardwareSampleRate() async {
        let h = Harness()
        await h.mic.start()
        h.capture.onBlock?(CapturedBlock(sampleRate: 44_100, samples: [7, 8], level: 0.2))
        XCTAssertEqual(h.client?.sent.last?.sampleRate, 44_100)
        XCTAssertEqual(h.client?.sent.last?.samples, [7, 8])
        XCTAssertEqual(h.client?.sent.last?.isMuted, false)
    }

    func testMuteSendsZerosAndUnmuteRestores() async {
        let h = Harness()
        await h.mic.start()
        h.mic.toggleMute()
        h.capture.onBlock?(block)
        XCTAssertEqual(h.client?.sent.last?.samples, [0, 0, 0])
        XCTAssertEqual(h.client?.sent.last?.isMuted, true)
        XCTAssertEqual(h.mic.level, 0)
        h.mic.toggleMute()
        h.capture.onBlock?(block)
        XCTAssertEqual(h.client?.sent.last?.samples, block.samples)
    }

    func testMeterOpensOutwardFromRealLevelAndShutsAtOnceOnMute() async {
        let h = Harness()
        await h.mic.start()
        feed(h, blocks: 1)
        await eventually { h.mic.level == 0.25 }
        feed(h, blocks: 5)
        await eventually { h.mic.level == 0.5 }
        h.mic.toggleMute()
        XCTAssertEqual(h.mic.level, 0)
    }

    func testMeterRestsWhileOutOfSightButAudioStillFlows() async {
        let h = Harness()
        await h.mic.start()
        h.mic.setMeterVisible(false)
        feed(h, blocks: 6)
        try? await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(h.mic.level, 0)
        XCTAssertEqual(h.client?.sent.count, 6)
    }

    func testMutedWhileConnectedReadsMuted() async {
        let h = Harness()
        await h.mic.start()
        h.client?.onStateChange?(.connected)
        await eventually { h.mic.status == .live }
        h.mic.toggleMute()
        XCTAssertEqual(h.mic.status, .muted)
    }

    func testNoWifiIsReportedOnlyWhileTheMacIsOutOfReach() async {
        let h = Harness()
        await h.mic.start()
        h.client?.onProblemChange?(.noLocalNetwork)
        await eventually { h.mic.status == .noWifi }
        h.client?.onStateChange?(.connected)
        await eventually { h.mic.status == .live }
    }

    private func feed(_ h: Harness, blocks: Int) {
        for _ in 0..<blocks { h.capture.onBlock?(block) }
    }

    func testReconnectStatusFollowsTheClient() async {
        let h = Harness()
        await h.mic.start()
        h.client?.onStateChange?(.connected)
        await eventually { h.mic.status == .live }
        h.client?.onStateChange?(.searching)
        await eventually { h.mic.status == .lost }
        h.client?.onStateChange?(.connected)
        await eventually { h.mic.status == .live }
    }

    func testInterruptionPausesAndResumes() async {
        let h = Harness()
        await h.mic.start()
        h.capture.onEvent?(.interrupted)
        await eventually { h.mic.status == .interrupted }
        h.mic.becameActive()
        XCTAssertEqual(h.capture.resumeCount, 1)
        h.capture.onEvent?(.resumed)
        await eventually { h.mic.status == .searching }
    }

    func testLocalNetworkDenialIsReported() async {
        let h = Harness()
        await h.mic.start()
        h.client?.onProblemChange?(.localNetworkDenied)
        await eventually { h.mic.status == .networkDenied }
        h.client?.onProblemChange?(nil)
        await eventually { h.mic.status == .searching }
    }

    func testStopReleasesEverythingAndClearsMute() async {
        let h = Harness()
        await h.mic.start()
        h.mic.toggleMute()
        let client = h.client
        h.mic.stop()
        XCTAssertFalse(h.capture.isRunning)
        XCTAssertEqual(client?.isStarted, false)
        XCTAssertFalse(h.mic.isMuted)
        XCTAssertNil(h.capture.onBlock)
        XCTAssertEqual(h.mic.status, .off)
    }

    func testLateCallbackFromAnEarlierRunIsIgnored() async {
        let h = Harness()
        await h.mic.start()
        let stale = h.client?.onStateChange
        h.mic.stop()
        await h.mic.start()
        stale?(.connected)
        try? await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(h.mic.status, .searching)
    }

    func testMuteNeedsARunningMic() {
        let h = Harness()
        h.mic.toggleMute()
        XCTAssertFalse(h.mic.isMuted)
    }

    func testScreenStaysAwakeOnlyWhileRunningAndAllowed() async {
        let h = Harness()
        h.mic.keepScreenAwake = true
        XCTAssertFalse(h.screen.isKeptAwake)
        await h.mic.start()
        XCTAssertTrue(h.screen.isKeptAwake)
        XCTAssertTrue(h.preferences.keepScreenAwake)
        h.mic.stop()
        XCTAssertFalse(h.screen.isKeptAwake)
    }
}
