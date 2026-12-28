import MicKit
import XCTest

@MainActor
final class AppModelTests: XCTestCase {
    func testRefusedKeychainNeverReplacesTheSavedPairing() {
        let saved = Pairing.generate(macName: "Studio Mac")
        let h = Harness {
            $0.store.saved = saved
            $0.store.readWorks = false
            $0.history.hasConnected = true
        }
        XCTAssertEqual(h.store.saved, saved)
        XCTAssertTrue(h.model.keychainFailed)
        XCTAssertTrue(h.history.hasConnected)
    }

    func testFirstRunMakesAndSavesAPairingNamedAfterTheComputer() {
        let h = Harness()
        XCTAssertEqual(h.model.pairing.macName, "Studio Mac")
        XCTAssertEqual(h.store.saved, h.model.pairing)
        XCTAssertEqual(h.server.pairing, h.model.pairing)
        XCTAssertTrue(h.server.isRunning)
        XCTAssertEqual(h.model.state, .notPaired)
        XCTAssertTrue(h.model.showsCode)
        XCTAssertFalse(h.output.isPlaying)
    }

    func testSavedPairingIsReused() {
        let saved = Pairing.generate(macName: "Old")
        let h = Harness { $0.store.saved = saved }
        XCTAssertEqual(h.model.pairing, saved)
    }

    func testKeychainFailureIsShown() {
        XCTAssertTrue(Harness { $0.store.saveWorks = false }.model.keychainFailed)
    }

    func testOncePairedTheCodeShowsOnlyWhenAsked() {
        // What an install that has had an iPhone connect already remembers.
        let h = Harness {
            $0.store.saved = .generate(macName: "Studio Mac")
            $0.history.hasConnected = true
        }
        XCTAssertEqual(h.model.state, .waiting)
        XCTAssertFalse(h.model.showsCode)
        h.model.isCodeRequested = true
        XCTAssertTrue(h.model.showsCode)
    }

    func testAnAskedForCodeIsHiddenAgainWhenTheMenuOpensOrCloses() {
        let h = Harness { $0.history.hasConnected = true; $0.store.saved = .generate(macName: "Studio Mac") }
        h.model.isPanelVisible = true
        h.model.isCodeRequested = true
        h.model.isPanelVisible = true
        XCTAssertTrue(h.model.showsCode, "the same news again changes nothing")
        h.model.isPanelVisible = false
        XCTAssertFalse(h.model.showsCode)
        h.model.isCodeRequested = true
        h.model.isPanelVisible = true
        XCTAssertFalse(h.model.showsCode)
    }

    func testATemporaryCodeShowsWithoutAsking() {
        let h = Harness {
            $0.store.saved = .generate(macName: "Studio Mac")
            $0.store.readWorks = false
            $0.history.hasConnected = true
        }
        XCTAssertTrue(h.model.showsCode, "no iPhone has this code yet")
    }

    func testPlaysOnlyWhileAnIPhoneIsConnected() {
        let h = Harness()
        h.server.onConnectedChange?(true)
        XCTAssertEqual(h.model.state, .live)
        XCTAssertTrue(h.output.isPlaying)
        XCTAssertFalse(h.model.showsCode)
        h.server.onConnectedChange?(false)
        XCTAssertEqual(h.model.state, .waiting)
        XCTAssertFalse(h.output.isPlaying)
        XCTAssertTrue(h.history.hasConnected)
    }

    func testMutedFollowsPacketsAndClearsOnANewConnection() {
        let h = Harness()
        h.server.onConnectedChange?(true)
        h.server.onPacket?(h.packet(muted: true))
        XCTAssertEqual(h.model.state, .muted)
        XCTAssertEqual(h.model.level, 0)
        h.server.onPacket?(h.packet())
        XCTAssertEqual(h.model.state, .live)
        XCTAssertGreaterThan(h.model.level, 0.5)
        h.server.onPacket?(h.packet(muted: true))
        h.server.onConnectedChange?(true)
        XCTAssertEqual(h.model.state, .live)
    }

    func testEachNewConnectionStartsWithAnEmptyBuffer() {
        let h = Harness()
        h.server.onConnectedChange?(true)
        h.server.onPacket?(h.packet())
        XCTAssertGreaterThan(h.playout.buffer.bufferedSeconds, 0)
        h.server.onConnectedChange?(true)
        XCTAssertEqual(h.playout.buffer.bufferedSeconds, 0)
    }

    func testMissingDriverIsShownAndRecovers() {
        let h = Harness { $0.output.hasDevice = false }
        XCTAssertEqual(h.model.state, .driverMissing)
        h.server.onConnectedChange?(true)
        XCTAssertEqual(h.model.state, .driverMissing, "never claims to be live without the device")
        XCTAssertFalse(h.output.isPlaying)
        h.output.hasDevice = true
        h.output.onChange?()
        XCTAssertEqual(h.model.state, .live)
        XCTAssertTrue(h.output.isPlaying)
        h.output.hasDevice = false
        h.output.onChange?()
        XCTAssertEqual(h.model.state, .driverMissing)
        XCTAssertFalse(h.output.isPlaying)
    }

    func testListenerErrorIsShownUntilItClears() {
        let h = Harness()
        h.server.onListenerError?("No network")
        XCTAssertEqual(h.model.state, .listenerError("No network"))
        XCTAssertFalse(h.model.showsCode)
        h.server.onListenerError?(nil)
        XCTAssertEqual(h.model.state, .notPaired)
    }

    func testResetPairingMakesANewKeyAndDisconnects() {
        let h = Harness()
        h.server.onConnectedChange?(true)
        let old = h.server, oldKey = h.model.pairing.key
        h.model.isConfirmingReset = true
        h.model.resetPairing()
        XCTAssertFalse(old.isRunning)
        XCTAssertTrue(h.server.isRunning)
        XCTAssertNotEqual(h.model.pairing.key, oldKey)
        XCTAssertEqual(h.store.saved, h.model.pairing)
        XCTAssertEqual(h.model.state, .notPaired)
        XCTAssertFalse(h.output.isPlaying)
        XCTAssertFalse(h.model.isConfirmingReset)
        old.onConnectedChange?(true)
        XCTAssertEqual(h.model.state, .notPaired, "late news from the old server is ignored")
    }

    func testRepeatedRefusalsWriteOneLine() {
        let h = Harness()
        for _ in 0..<500 { h.server.onEvent?(.refused("no audio in time")) }
        XCTAssertEqual(h.log.lines.filter { $0.contains("refused") }.count, 1)
    }

    func testRefusalsAreCountedAndReportedOncePerMinute() {
        var now = Date(timeIntervalSince1970: 0)
        let log = FakeLog()
        let refusals = RefusalLog(log: log, now: { now })
        for _ in 0..<3 { refusals.refused("closed") }
        now += 59
        refusals.refused("closed")
        XCTAssertEqual(log.lines, ["Device refused before any audio: closed"])
        now += 1
        refusals.refused("reset")
        XCTAssertEqual(log.lines.last, "Device refused before any audio: reset (3 more not shown)")
        now += 60
        refusals.refused("reset")
        XCTAssertEqual(log.lines.last, "Device refused before any audio: reset")
    }

    func testDisplayNameComesFromTheBuildSetting() {
        XCTAssertFalse(AppName.display.isEmpty)
        XCTAssertTrue(PanelState.live.menuLabel.hasPrefix(AppName.display))
    }

    func testLevelScale() {
        XCTAssertEqual(Playout.level(of: [0, 0]), 0)
        XCTAssertEqual(Playout.level(of: [.min]), 1)
        XCTAssertEqual(Playout.level(of: [3]), 0)
        XCTAssertEqual(Playout.level(of: [1_036]), 0.45, accuracy: 0.01)
    }

    func testKeychainPairingIsKeptBetweenLaunches() {
        let store = PairingStore(service: "com.joshuabascos.sidemic.mac.tests.\(UUID().uuidString)")
        defer {
            store.delete()
            XCTAssertNil(store.load())
        }
        func launch() -> AppModel {
            AppModel(
                store: store, history: FakeHistory(), audio: FakeOutput(), playout: Playout(),
                input: quietSwitcher(), log: FakeLog(),
                computerName: { "Test" }, makeServer: { FakeServer(pairing: $0) })
        }
        let first = launch()
        XCTAssertFalse(first.keychainFailed)
        XCTAssertEqual(launch().pairing, first.pairing)
    }
}
