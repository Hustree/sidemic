import MicKit
import XCTest
@testable import SideMic

@MainActor
final class AppModelTests: XCTestCase {
    private func make(_ stored: Pairing?) -> (AppModel, FakeStore, Harness) {
        let harness = Harness(pairing: nil)
        let store = FakeStore(stored)
        let appearance = AppearanceSettings(store: harness.preferences, apply: { _ in })
        return (AppModel(store: store, mic: harness.mic, appearance: appearance,
                         preferences: harness.preferences, camera: FakeCamera()), store, harness)
    }

    func testFirstLinkWaitsForConfirmation() {
        let (model, store, _) = make(nil)
        model.handle(Pairing.studio.url)
        XCTAssertEqual(model.pendingPairing, .studio)
        XCTAssertNil(model.pairing)
        XCTAssertNil(store.saved)
        model.confirmPairing()
        XCTAssertEqual(store.saved, .studio)
        XCTAssertEqual(model.mic.pairing, .studio)
        XCTAssertNil(model.pendingPairing)
    }

    func testReplacingNeedsConfirmationAndCancelKeepsTheOldMac() {
        let (model, store, _) = make(.studio)
        model.isShowingSettings = true
        model.handle(Pairing.laptop.url)
        XCTAssertFalse(model.isShowingSettings)
        XCTAssertEqual(model.pendingPairing, .laptop)
        XCTAssertEqual(store.saved, .studio)
        model.cancelPairing()
        XCTAssertNil(model.pendingPairing)
        XCTAssertEqual(model.pairing, .studio)
        XCTAssertEqual(store.saved, .studio)
    }

    func testConfirmingAReplacementStopsTheRunningMic() async {
        let (model, store, h) = make(.studio)
        await model.mic.start()
        model.handle(Pairing.laptop.url)
        XCTAssertTrue(model.mic.isOn)
        model.confirmPairing()
        XCTAssertFalse(model.mic.isOn)
        XCTAssertFalse(h.capture.isRunning)
        XCTAssertEqual(store.saved, .laptop)
    }

    func testSameMacLinkIsIgnored() {
        let (model, _, _) = make(.studio)
        model.handle(Pairing.studio.url)
        XCTAssertNil(model.pendingPairing)
    }

    func testInvalidLinkShowsPlainMessage() throws {
        let (model, store, _) = make(.studio)
        model.handle(try XCTUnwrap(URL(string: "sidemic://pair?id=nope")))
        XCTAssertEqual(model.problem, .invalidLink)
        model.dismissProblem()
        XCTAssertNil(model.problem)
        XCTAssertNil(model.pendingPairing)
        XCTAssertEqual(store.saved, .studio)
    }

    func testSaveFailureIsReported() {
        let (model, store, _) = make(nil)
        store.failsToSave = true
        model.handle(Pairing.studio.url)
        model.confirmPairing()
        XCTAssertNil(model.pairing)
        XCTAssertEqual(model.problem, .saveFailed)
    }

    func testUnpairStopsTheMicAndForgetsTheMac() async {
        let (model, store, h) = make(.studio)
        await model.mic.start()
        model.unpair()
        XCTAssertNil(store.saved)
        XCTAssertNil(model.pairing)
        XCTAssertNil(model.mic.pairing)
        XCTAssertFalse(h.capture.isRunning)
    }
}
