import MicKit
import XCTest
@testable import SideMic

@MainActor
final class ScanTests: XCTestCase {
    private let camera = FakeCamera()

    private func make(_ stored: Pairing? = nil) -> (AppModel, FakeStore, Harness) {
        let harness = Harness(pairing: nil)
        harness.preferences.onboardingCompletedAt = Date()
        let store = FakeStore(stored)
        let appearance = AppearanceSettings(store: harness.preferences, apply: { _ in })
        return (AppModel(store: store, mic: harness.mic, appearance: appearance,
                         preferences: harness.preferences, camera: camera), store, harness)
    }

    func testFirstScanPairsWithoutAskingAgainAndLeavesTheMicOff() async {
        let (model, store, harness) = make()
        await model.openScanner()
        XCTAssertEqual(model.scan, .scanning)
        model.scanned(Pairing.studio.url.absoluteString)
        XCTAssertNil(model.scan)
        XCTAssertNil(model.pendingPairing)
        XCTAssertEqual(model.pairing, .studio)
        XCTAssertEqual(store.saved, .studio)
        XCTAssertFalse(model.mic.isOn)
        XCTAssertEqual(harness.capture.startCount, 0)
    }

    func testScanningAnotherMacAsksBeforeReplacing() async {
        let (model, store, _) = make(.studio)
        model.isShowingSettings = true
        await model.openScanner()
        XCTAssertFalse(model.isShowingSettings)
        model.scanned(Pairing.laptop.url.absoluteString)
        XCTAssertEqual(model.pendingPairing, .laptop)
        XCTAssertEqual(store.saved, .studio)
        model.cancelPairing()
        XCTAssertEqual(model.pairing, .studio)
    }

    func testScanningThePairedMacJustCloses() async {
        let (model, _, _) = make(.studio)
        await model.openScanner()
        model.scanned(Pairing.studio.url.absoluteString)
        XCTAssertNil(model.scan)
        XCTAssertNil(model.pendingPairing)
    }

    func testOtherCodesKeepTheScannerOpen() async {
        let (model, store, _) = make()
        await model.openScanner()
        for text in ["https://example.com", "sidemic://pair?id=nope", "hello there", ""] {
            model.scanned(text)
            XCTAssertEqual(model.scan, .wrongCode, text)
        }
        XCTAssertNil(store.saved)
        XCTAssertNil(model.problem)
        model.scanned(Pairing.studio.url.absoluteString)
        XCTAssertEqual(model.pairing, .studio)
    }

    func testCameraIsAskedForOnlyWhenScanning() async {
        camera.state = .undetermined
        let (model, _, _) = make()
        XCTAssertEqual(camera.requestCount, 0)
        await model.openScanner()
        XCTAssertEqual(camera.requestCount, 1)
        XCTAssertEqual(model.scan, .scanning)
    }

    func testDeniedAndUnsupportedCameras() async {
        camera.state = .undetermined
        camera.grantsOnRequest = false
        let (model, _, _) = make()
        await model.openScanner()
        XCTAssertEqual(model.scan, .denied)
        model.closeScanner()
        camera.isSupported = false
        await model.openScanner()
        XCTAssertEqual(model.scan, .unavailable)
        XCTAssertEqual(camera.requestCount, 1)
    }

    func testClosingWhileIOSAsksStaysClosed() async {
        camera.state = .undetermined
        let (model, _, _) = make()
        camera.duringRequest = { model.closeScanner() }
        await model.openScanner()
        XCTAssertNil(model.scan)
    }

    func testNothingIsPairedOnceTheScannerIsClosed() async {
        let (model, store, _) = make()
        await model.openScanner()
        model.closeScanner()
        model.scanned(Pairing.studio.url.absoluteString)
        model.scannerFailed()
        XCTAssertNil(model.scan)
        XCTAssertNil(store.saved)
    }

    func testSaveFailureIsShown() async {
        let (model, store, _) = make()
        store.failsToSave = true
        await model.openScanner()
        model.scanned(Pairing.studio.url.absoluteString)
        XCTAssertEqual(model.problem, .saveFailed)
        XCTAssertNil(model.pairing)
    }

    func testCameraAppLinkClosesTheScannerAndStillAsks() async {
        let (model, store, _) = make()
        await model.openScanner()
        model.handle(Pairing.studio.url)
        XCTAssertNil(model.scan)
        XCTAssertEqual(model.pendingPairing, .studio)
        XCTAssertNil(store.saved)
    }
}
