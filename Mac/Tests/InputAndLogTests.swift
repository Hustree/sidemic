import MicKit
import XCTest

@MainActor
final class InputAndLogTests: XCTestCase {
    private let sideMic = CoreAudioOutput.deviceUID

    private func pause(_ seconds: TimeInterval) { RunLoop.main.run(until: Date() + seconds) }

    func testInputFollowsTheIPhoneAndGoesBack() {
        let h = Harness { $0.automatic() }
        XCTAssertEqual(h.input.current, "Desk")
        h.server.onConnectedChange?(true)
        XCTAssertEqual(h.input.current, sideMic)
        XCTAssertTrue(h.model.input.isSelected)
        h.server.onConnectedChange?(false)
        XCTAssertEqual(h.input.current, sideMic, "a short drop must not change the input")
        pause(0.2)
        XCTAssertEqual(h.input.current, "Desk")
        XCTAssertFalse(h.model.input.isSelected)
    }

    func testShortDropKeepsTheSameSession() {
        let h = Harness { $0.automatic() }
        h.server.onConnectedChange?(true)
        h.server.onConnectedChange?(false)
        h.server.onConnectedChange?(true)
        pause(0.2)
        XCTAssertEqual(h.input.current, sideMic)
    }

    func testTheUsersOwnChoiceWins() {
        let h = Harness { $0.automatic() }
        h.server.onConnectedChange?(true)
        XCTAssertTrue(h.input.select("Headset"))
        XCTAssertFalse(h.model.input.isSelected)
        h.server.onConnectedChange?(false)
        h.server.onConnectedChange?(true)
        XCTAssertEqual(h.input.current, "Headset", "reconnecting must not take it back")
        h.server.onConnectedChange?(false)
        pause(0.2)
        XCTAssertEqual(h.input.current, "Headset")
    }

    func testAsksFirstAndChangesNothingUntilAnswered() {
        let h = Harness()
        h.server.onConnectedChange?(true)
        XCTAssertEqual(h.model.input.prompt, .ask)
        XCTAssertEqual(h.input.current, "Desk")
        h.model.input.accept(always: false)
        XCTAssertNil(h.model.input.prompt)
        XCTAssertEqual(h.input.current, sideMic)
        XCTAssertEqual(h.model.input.mode, .ask)
        h.server.onConnectedChange?(false)
        pause(0.2)
        XCTAssertEqual(h.input.current, "Desk")
        h.server.onConnectedChange?(true)
        XCTAssertEqual(h.model.input.prompt, .ask, "a new session asks again")
    }

    func testNotNowIsRespectedThroughAShortDrop() {
        let h = Harness()
        h.server.onConnectedChange?(true)
        h.model.input.decline()
        h.server.onConnectedChange?(false)
        h.server.onConnectedChange?(true)
        XCTAssertNil(h.model.input.prompt)
        XCTAssertEqual(h.input.current, "Desk")
    }

    func testDontAskAgainSwitchesNowAndNextTimeWithANote() {
        let h = Harness()
        h.server.onConnectedChange?(true)
        h.model.input.accept(always: true)
        XCTAssertEqual(h.input.current, sideMic)
        XCTAssertNil(h.model.input.prompt)
        XCTAssertEqual(InputSwitcher(input: h.input, defaults: h.defaults, log: h.log).mode, .automatic)
        h.server.onConnectedChange?(false)
        pause(0.2)
        XCTAssertEqual(h.input.current, "Desk")
        h.server.onConnectedChange?(true)
        XCTAssertEqual(h.input.current, sideMic)
        XCTAssertEqual(h.model.input.prompt, .switched)
        pause(0.3)
        XCTAssertNil(h.model.input.prompt, "the note goes away by itself")
        XCTAssertEqual(h.input.current, sideMic)
    }

    func testUndoGoesBackAndStaysBack() {
        let h = Harness { $0.automatic() }
        h.server.onConnectedChange?(true)
        h.model.input.decline()
        XCTAssertEqual(h.input.current, "Desk")
        h.server.onConnectedChange?(false)
        h.server.onConnectedChange?(true)
        XCTAssertEqual(h.input.current, "Desk")
    }

    func testPromptGoesAwayWithTheIPhoneOrAChoiceByHand() {
        let gone = Harness()
        gone.server.onConnectedChange?(true)
        gone.server.onConnectedChange?(false)
        XCTAssertNil(gone.model.input.prompt)

        let byHand = Harness()
        byHand.server.onConnectedChange?(true)
        XCTAssertTrue(byHand.input.select(sideMic))
        XCTAssertNil(byHand.model.input.prompt)
    }

    func testDoNothingNeverAsksOrSwitches() {
        let h = Harness { $0.automatic() }
        h.server.onConnectedChange?(true)
        h.model.input.mode = .off
        XCTAssertEqual(h.input.current, "Desk", "turning it off while live goes back at once")
        h.server.onConnectedChange?(false)
        pause(0.2)
        h.server.onConnectedChange?(true)
        XCTAssertNil(h.model.input.prompt)
        XCTAssertEqual(h.input.current, "Desk")
    }

    func testMissingDriverNeverTouchesTheInput() {
        let h = Harness { $0.output.hasDevice = false }
        h.server.onConnectedChange?(true)
        XCTAssertEqual(h.input.current, "Desk")
    }

    func testQuitAndResetPutTheOldMicrophoneBackAtOnce() {
        let quit = Harness { $0.automatic() }
        quit.server.onConnectedChange?(true)
        quit.model.stop()
        XCTAssertEqual(quit.input.current, "Desk")

        let reset = Harness { $0.automatic() }
        reset.server.onConnectedChange?(true)
        reset.model.resetPairing()
        XCTAssertEqual(reset.input.current, "Desk")
    }

    func testOpeningAfterACrashPutsTheOldMicrophoneBack() {
        let h = Harness {
            _ = $0.input.select(CoreAudioOutput.deviceUID)
            $0.defaults.set("Headset", forKey: "previousInputUID")
        }
        XCTAssertEqual(h.input.current, "Headset")
    }

    func testAnUnpluggedMicrophoneIsPutBackWhenItReturns() {
        let h = Harness { $0.automatic() }
        h.server.onConnectedChange?(true)
        h.input.devices.remove("Desk")
        h.server.onConnectedChange?(false)
        pause(0.2)
        XCTAssertEqual(h.input.current, sideMic)
        h.input.onChange?()
        h.input.devices.insert("Desk")
        h.input.onChange?()
        XCTAssertEqual(h.input.current, "Desk")
        XCTAssertFalse(h.model.input.isSelected)
        XCTAssertEqual(h.log.lines.filter { $0.contains("not connected") }.count, 1)
    }

    func testAReturningMicrophoneDoesNotInterruptANewSession() {
        let h = Harness { $0.automatic() }
        h.server.onConnectedChange?(true)
        h.input.devices.remove("Desk")
        h.server.onConnectedChange?(false)
        pause(0.2)
        h.server.onConnectedChange?(true)
        h.input.devices.insert("Desk")
        h.input.onChange?()
        XCTAssertEqual(h.input.current, sideMic)
        h.server.onConnectedChange?(false)
        pause(0.2)
        XCTAssertEqual(h.input.current, "Desk")
    }

    func testAChoiceByHandEndsTheWaitForTheOldMicrophone() {
        let h = Harness { $0.automatic() }
        h.server.onConnectedChange?(true)
        h.input.devices.remove("Desk")
        h.server.onConnectedChange?(false)
        pause(0.2)
        XCTAssertTrue(h.input.select("Headset"))
        h.input.devices.insert("Desk")
        XCTAssertTrue(h.input.select(sideMic))
        XCTAssertEqual(h.input.current, sideMic, "picked by hand, so it stays")
    }

    func testLogTellsTheStoryWithoutSecrets() {
        let h = Harness()
        h.server.onEvent?(.listening)
        h.server.onConnectedChange?(true)
        h.server.onPacket?(h.packet())
        h.server.onPacket?(h.packet(muted: true))
        h.server.onEvent?(.ended("closed by the iPhone"))
        h.server.onConnectedChange?(false)
        let text = h.log.lines.joined(separator: "\n")
        for part in ["opened, macOS", "ready for an iPhone", "iPhone connected", "Audio: playing", "Muted",
                     "closed by the iPhone", "2 packets", "sound: yes", "Audio: stopped"] {
            XCTAssertTrue(text.contains(part), "missing \(part) in\n\(text)")
        }
        let pairing = h.model.pairing
        for secret in [pairing.url.absoluteString, pairing.macID, pairing.macName, "sidemic://", "Desk",
                       pairing.key.map { String(format: "%02x", $0) }.joined(), pairing.key.base64EncodedString()] {
            XCTAssertFalse(text.contains(secret))
        }
    }

    func testLogFileStaysSmall() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = EventLog(url: folder.appending(path: "SideMic.log"), maxBytes: 1_000)
        for i in 0..<200 { log.write("line \(i)") }
        log.flush()
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])
        XCTAssertEqual(files.count, 2)
        for file in files {
            XCTAssertLessThan(try XCTUnwrap(file.resourceValues(forKeys: [.fileSizeKey]).fileSize), 1_200)
        }
        let all = try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined()
        XCTAssertTrue(all.contains("line 199"))
    }
}
