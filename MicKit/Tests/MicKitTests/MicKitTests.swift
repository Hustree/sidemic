import Network
import XCTest
@testable import MicKit

final class MicKitTests: XCTestCase {
    func testPacketRoundTrip() throws {
        let packet = AudioPacket(isMuted: true, sampleRate: 44_100, samples: [0, 1, -1, .max, .min])
        let data = packet.encoded()
        let header = try AudioPacket.decodeHeader(data.prefix(AudioPacket.headerSize))
        XCTAssertEqual(try AudioPacket.decode(header: header, payload: data.dropFirst(AudioPacket.headerSize)), packet)
    }

    func testBadHeadersAreRejected() {
        XCTAssertThrowsError(try AudioPacket.decodeHeader(Data([9, 0, 0, 0, 0xBB, 0x80, 0, 2])), "wrong version")
        XCTAssertThrowsError(try AudioPacket.decodeHeader(Data([1, 0, 0, 0, 0, 0, 0, 2])), "zero rate")
        XCTAssertThrowsError(try AudioPacket.decodeHeader(Data([1, 0, 0, 0, 0xBB, 0x80, 0xFF, 0xFE])), "too large")
        XCTAssertThrowsError(try AudioPacket.decodeHeader(Data([1, 0, 0])), "too short")
    }

    func testPairingURLRoundTrip() {
        let pairing = Pairing.generate(macName: "Sam's Mac & Studio")
        XCTAssertEqual(Pairing(url: pairing.url), pairing)
        XCTAssertNotEqual(pairing.key, Pairing.generate(macName: "x").key)
    }

    func testBadPairingURLsAreRejected() {
        let id = UUID().uuidString
        for s in ["https://pair?id=\(id)&name=a&key=00", "sidemic://pair?id=\(id)&name=a&key=00",
                  "sidemic://pair?id=nope&name=a&key=" + String(repeating: "0", count: 64),
                  "sidemic://pair?id=\(id)&name=a&key=" + String(repeating: "z", count: 64)] {
            XCTAssertNil(Pairing(url: URL(string: s)!), s)
        }
    }

    func testAMacNameFromALinkIsPlainText() {
        func name(_ raw: String) -> String? {
            Pairing(url: Pairing(macID: UUID().uuidString, macName: raw, key: Data(count: 32)).url)?.macName
        }
        XCTAssertEqual(name("Sam's Mac Studio"), "Sam's Mac Studio")
        XCTAssertEqual(name("  Studio \n\n\t Mac\u{2028}2 "), "Studio Mac 2")
        XCTAssertEqual(name("Studio\u{0}\u{7} Mac"), "Studio Mac")
        XCTAssertEqual(name("\u{202E}oidutS\u{202C} \u{2066}Mac\u{2069}\u{200F}\u{61C}"), "oidutS Mac")
        XCTAssertEqual(name(String(repeating: "a", count: 200)), String(repeating: "a", count: 63))
        XCTAssertEqual(name(String(repeating: "a", count: 62) + " b"), String(repeating: "a", count: 62))
        XCTAssertEqual(name("e" + String(repeating: "\u{301}", count: 500)) , nil, "one endless character")
        XCTAssertEqual(name("Family 👨‍👩‍👧 Mac"), "Family 👨‍👩‍👧 Mac")
        XCTAssertNil(name(" \u{202E}\n "))
    }

    /// Ten simulated minutes with the iPhone clock running fast or slow by 200 ppm.
    func testClockDriftNeverCausesDropouts() {
        for ppm in [-200.0, 200.0] {
            let buffer = PlayoutBuffer()
            var owed = 0.0, gaps = 0
            var out = [Float](repeating: 0, count: 480)
            let block = [Int16](repeating: 16_384, count: 480)
            for tick in 0..<60_000 {
                owed += 480 * (1 + ppm / 1_000_000)
                while owed >= 480 { buffer.write(block, sampleRate: 48_000); owed -= 480 }
                buffer.render(into: &out, count: 480)
                if tick > 100, out.contains(0) { gaps += 1 }
            }
            XCTAssertEqual(gaps, 0, "\(ppm) ppm")
            XCTAssertLessThan(buffer.bufferedSeconds, 0.08)
        }
    }

    func testUnderrunGivesSilenceThenRecovers() {
        let buffer = PlayoutBuffer()
        var out = [Float](repeating: 1, count: 4_800)
        buffer.render(into: &out, count: 4_800)
        XCTAssertTrue(out.allSatisfy { $0 == 0 })
        buffer.write([Int16](repeating: 16_384, count: 2_400), sampleRate: 48_000)
        buffer.render(into: &out, count: 4_800)
        XCTAssertEqual(out[0], 0.5)
        XCTAssertEqual(out[4_799], 0)
        XCTAssertEqual(buffer.stats.dropouts, 1, "waiting for the first audio is not a dropout")
        buffer.write([Int16](repeating: 16_384, count: 2_400), sampleRate: 48_000)
        buffer.render(into: &out, count: 480)
        XCTAssertEqual(out[479], 0.5)
    }

    func testBacklogIsTrimmed() {
        let buffer = PlayoutBuffer()
        for _ in 0..<100 { buffer.write([Int16](repeating: 1, count: 480), sampleRate: 48_000) }
        XCTAssertLessThanOrEqual(buffer.bufferedSeconds, 0.2)
        XCTAssertEqual(buffer.stats.skips, 0, "nobody was listening yet")
        var out = [Float](repeating: 0, count: 480)
        buffer.render(into: &out, count: 480)
        buffer.write([Int16](repeating: 1, count: 14_400), sampleRate: 48_000)
        XCTAssertEqual(buffer.stats.skips, 1)
        buffer.reset()
        XCTAssertEqual(buffer.stats, .init())
    }

    func testPairedClientStreamsOverLocalNetwork() {
        let pairing = Pairing.generate(macName: "Test")
        let server = MicServer(pairing: pairing), client = MicClient(pairing: pairing)
        let sent = AudioPacket(isMuted: false, sampleRate: 48_000, samples: (0..<480).map { Int16($0) })
        let received = expectation(description: "packets")
        received.expectedFulfillmentCount = 10
        server.onPacket = { XCTAssertEqual($0, sent); received.fulfill() }
        client.onStateChange = { if $0 == .connected { for _ in 0..<10 { client.send(sent) } } }
        server.start(); client.start()
        wait(for: [received], timeout: 15)
        client.stop(); server.stop()
    }

    func testWrongKeyCannotConnect() {
        let good = Pairing.generate(macName: "Test")
        let bad = Pairing(macID: good.macID, macName: "Test", key: Pairing.generate(macName: "x").key)
        let server = MicServer(pairing: good), client = MicClient(pairing: bad)
        let connected = expectation(description: "must not connect")
        connected.isInverted = true
        let refused = expectation(description: "refused")
        refused.assertForOverFulfill = false
        server.onConnectedChange = { if $0 { connected.fulfill() } }
        server.onEvent = { if case .refused = $0 { refused.fulfill() } }
        server.start(); client.start()
        wait(for: [refused], timeout: 15)
        wait(for: [connected], timeout: 6)
        client.stop(); server.stop()
    }

    /// The app drops its handlers on the main thread while the client's queue may be calling them.
    /// The race only shows with `swift test --sanitize=thread`.
    func testHandlersMayBeReplacedWhileTheClientRuns() {
        let client = MicClient(pairing: .generate(macName: "Test"))
        for _ in 0..<500 {
            client.onStateChange = { _ in }
            client.onProblemChange = { _ in }
            client.start()
            client.onStateChange = nil
            client.onProblemChange = nil
            client.stop()
        }
        let settled = expectation(description: "queue settled")
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { settled.fulfill() }
        wait(for: [settled], timeout: 5)
    }

    func testProblemNamesTheCauseOnThisDevice() {
        XCTAssertEqual(MicClient.problem(isDenied: true, interfaces: [.wifi]), .localNetworkDenied)
        XCTAssertEqual(MicClient.problem(isDenied: false, interfaces: [.cellular]), .noLocalNetwork)
        XCTAssertEqual(MicClient.problem(isDenied: false, interfaces: []), .noLocalNetwork)
        XCTAssertNil(MicClient.problem(isDenied: false, interfaces: [.cellular, .wifi]))
        XCTAssertNil(MicClient.problem(isDenied: false, interfaces: nil))
    }

    func testIdleConnectionDoesNotCutOffTheOneInUse() {
        let pairing = Pairing.generate(macName: "Test")
        let server = MicServer(pairing: pairing), client = MicClient(pairing: pairing)
        let packet = AudioPacket(isMuted: false, sampleRate: 48_000, samples: [1, 2, 3])
        let streaming = expectation(description: "streaming"), idleOpen = expectation(description: "idle open")
        let dropped = expectation(description: "must stay connected")
        dropped.isInverted = true
        server.onConnectedChange = { $0 ? streaming.fulfill() : dropped.fulfill() }
        client.onStateChange = { if $0 == .connected { client.send(packet) } }
        server.start(); client.start()
        wait(for: [streaming], timeout: 15)
        let idle = NWConnection(
            to: .service(name: pairing.macID, type: MicTransport.serviceType, domain: "local.", interface: nil),
            using: MicTransport.parameters(for: pairing))
        idle.stateUpdateHandler = { if $0 == .ready { idleOpen.fulfill() } }
        idle.start(queue: .main)
        wait(for: [idleOpen], timeout: 10)
        wait(for: [dropped], timeout: 1)
        server.onConnectedChange = nil
        idle.cancel(); client.stop(); server.stop()
    }

    func testAConnectionWithoutTheKeyIsClosedAfterTheDeadline() {
        let pairing = Pairing.generate(macName: "Test")
        let server = MicServer(pairing: pairing, maxPending: 8, keyTimeout: 1)
        server.start()
        let closed = expectation(description: "closed by the Mac")
        let idle = silentConnection(to: pairing) { closed.fulfill() }
        wait(for: [closed], timeout: 10)
        idle.cancel(); server.stop()
    }

    func testAPairedIPhoneMayWaitWithoutAudio() {
        let pairing = Pairing.generate(macName: "Test")
        let server = MicServer(pairing: pairing, maxPending: 8, keyTimeout: 1)
        let client = MicClient(pairing: pairing)
        let refused = expectation(description: "refused")
        refused.isInverted = true
        server.onEvent = { if case .refused = $0 { refused.fulfill() } }
        let connected = expectation(description: "connected")
        connected.assertForOverFulfill = false
        client.onStateChange = { if $0 == .connected { connected.fulfill() } }
        server.start(); client.start()
        wait(for: [connected], timeout: 10)
        wait(for: [refused], timeout: 2.5)
        let streaming = expectation(description: "streaming on the same connection")
        streaming.assertForOverFulfill = false
        server.onPacket = { _ in streaming.fulfill() }
        client.send(AudioPacket(isMuted: false, sampleRate: 48_000, samples: [1, 2, 3]))
        wait(for: [streaming], timeout: 5)
        client.stop(); server.stop()
    }

    func testWaitingConnectionsAreCapped() {
        let pairing = Pairing.generate(macName: "Test")
        let server = MicServer(pairing: pairing, maxPending: 4, keyTimeout: 60)
        server.start()
        let closed = expectation(description: "extras closed")
        closed.expectedFulfillmentCount = 8
        closed.assertForOverFulfill = false
        let idle = (0..<12).map { _ in silentConnection(to: pairing) { closed.fulfill() } }
        wait(for: [closed], timeout: 10)
        idle.forEach { $0.cancel() }
        server.stop()
    }

    func testPairedClientStillConnectsDuringAFlood() {
        let pairing = Pairing.generate(macName: "Test")
        let server = MicServer(pairing: pairing, maxPending: 8, keyTimeout: 60)
        let client = MicClient(pairing: pairing)
        let packet = AudioPacket(isMuted: false, sampleRate: 48_000, samples: [1, 2, 3])
        server.start()
        var idle = (0..<40).map { _ in silentConnection(to: pairing) {} }
        // More keep arriving while the iPhone connects.
        let flood = DispatchSource.makeTimerSource(queue: .main)
        flood.schedule(deadline: .now(), repeating: .milliseconds(50))
        flood.setEventHandler { idle.append(self.silentConnection(to: pairing) {}) }
        flood.resume()
        let streaming = expectation(description: "streaming")
        streaming.assertForOverFulfill = false
        server.onPacket = { _ in streaming.fulfill() }
        client.onStateChange = { if $0 == .connected { client.send(packet) } }
        client.start()
        wait(for: [streaming], timeout: 15)
        flood.cancel()
        client.stop(); server.stop()
        idle.forEach { $0.cancel() }
    }

    func testAConnectionThatNeverFinishesIsTriedAgain() throws {
        let pairing = Pairing.generate(macName: "Test")
        // Takes connections but never answers the handshake.
        let listener = try NWListener(using: .tcp)
        listener.service = NWListener.Service(name: pairing.macID, type: MicTransport.serviceType)
        let laterAttempt = expectation(description: "another attempt")
        laterAttempt.assertForOverFulfill = false
        var open: [NWConnection] = []
        var first: Date?
        listener.newConnectionHandler = {
            open.append($0)
            $0.start(queue: .main)
            // One attempt tries each of the Mac's addresses, which takes about 6 seconds, and then goes quiet.
            if let first, Date().timeIntervalSince(first) > 10 { laterAttempt.fulfill() }
            first = first ?? Date()
        }
        listener.start(queue: .main)
        let client = MicClient(pairing: pairing, connectTimeout: 2)
        client.start()
        wait(for: [laterAttempt], timeout: 20)
        client.stop()
        listener.cancel()
        open.forEach { $0.cancel() }
    }

    func testAnOpenConnectionOutlastsTheConnectTimeout() {
        let pairing = Pairing.generate(macName: "Test")
        let server = MicServer(pairing: pairing)
        let client = MicClient(pairing: pairing, connectTimeout: 3)
        let connected = expectation(description: "connected")
        connected.assertForOverFulfill = false
        let dropped = expectation(description: "dropped")
        dropped.isInverted = true
        var wasConnected = false
        client.onStateChange = {
            if $0 == .connected {
                wasConnected = true
                connected.fulfill()
            } else if wasConnected {
                dropped.fulfill()
            }
        }
        server.start()
        client.start()
        wait(for: [connected], timeout: 15)
        wait(for: [dropped], timeout: 4)
        client.onStateChange = nil
        client.stop()
        server.stop()
    }

    func testTheCrowdedAddressLosesItsOldestConnectionFirst() {
        func victim(_ list: [(String, Bool)]) -> Int? {
            MicServer.victim(among: list.map { (host: $0.0, isReady: $0.1) })
        }
        XCTAssertNil(victim([]))
        XCTAssertEqual(victim([("phone", false), ("other", false), ("other", false)]), 1)
        XCTAssertEqual(victim([("a", false), ("b", false)]), 0, "a tie goes to the oldest")
        XCTAssertEqual(
            victim([("phone", true), ("phone", true), ("other", false)]), 2,
            "a device that has proved the key outlasts one that has not")
        XCTAssertEqual(victim([("phone", true), ("phone", true)]), 0)
    }

    /// Reaches the Mac but never says anything, not even the handshake.
    private func silentConnection(to pairing: Pairing, closed: @escaping () -> Void) -> NWConnection {
        let connection = NWConnection(
            to: .service(name: pairing.macID, type: MicTransport.serviceType, domain: "local.", interface: nil),
            using: .tcp)
        var isOver = false
        let finish = {
            if !isOver { closed() }
            isOver = true
        }
        connection.stateUpdateHandler = { [weak connection] state in
            switch state {
            case .ready:
                connection?.receive(minimumIncompleteLength: 1, maximumLength: 1) { _, _, _, _ in finish() }
            case .failed: finish()
            default: break
            }
        }
        connection.start(queue: .main)
        return connection
    }
}
