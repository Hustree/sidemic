#if os(macOS)
import Network
import Security
import XCTest
@testable import MicKit

/// Neither end may talk to a peer that does not hold the pairing key. Real sockets, nothing saved to a Keychain.
final class TLSTests: XCTestCase {
    private let pairing = Pairing.generate(macName: "Test")
    private let packet = AudioPacket(isMuted: false, sampleRate: 48_000, samples: [1, 2, 3])
    private var wrongKey: Pairing {
        Pairing(macID: pairing.macID, macName: "Test", key: Pairing.generate(macName: "x").key)
    }

    func testClientRefusesAServerWithAnotherKey() throws {
        try assertClientRefuses(MicTransport.parameters(for: wrongKey))
    }

    func testClientRefusesAServerWithACertificateAndNoKey() throws {
        let identity = try makeIdentity()
        for version in [tls_protocol_version_t.TLSv12, .TLSv13] {
            try assertClientRefuses(certificateParameters(identity, version))
        }
    }

    func testServerRefusesAClientWithAnotherKey() {
        assertServerRefuses(MicTransport.parameters(for: wrongKey))
    }

    func testServerRefusesAClientWithoutAKey() {
        for version in [tls_protocol_version_t.TLSv12, .TLSv13] {
            let tls = NWProtocolTLS.Options()
            sec_protocol_options_set_max_tls_protocol_version(tls.securityProtocolOptions, version)
            // Accepts anything, so only the Mac can be the one saying no.
            sec_protocol_options_set_verify_block(tls.securityProtocolOptions, { $2(true) }, .global())
            assertServerRefuses(NWParameters(tls: tls))
        }
    }

    func testServerRefusesAClientWithoutTLS() {
        assertServerRefuses(.tcp, sending: true)
    }

    /// The certificate server above has to work, or refusing it would prove nothing.
    func testTheCertificateServerAcceptsAClientThatTrustsIt() throws {
        let server = try listener(certificateParameters(try makeIdentity(), .TLSv12))
        let received = expectation(description: "received")
        received.assertForOverFulfill = false
        server.newConnectionHandler = { connection in
            connection.start(queue: .main)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 100) { data, _, _, _ in
                if data != nil { received.fulfill() }
            }
        }
        server.start(queue: .main)
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_verify_block(tls.securityProtocolOptions, { $2(true) }, .global())
        let client = NWConnection(to: endpoint, using: NWParameters(tls: tls))
        client.start(queue: .main)
        client.send(content: Data([1]), completion: .idempotent)
        wait(for: [received], timeout: 10)
        client.cancel(); server.cancel()
    }

    func testThePairedConnectionUsesTLS12WithThePreSharedKeySuite() {
        let server = MicServer(pairing: pairing)
        server.start()
        let client = NWConnection(to: endpoint, using: MicTransport.parameters(for: pairing))
        let ready = expectation(description: "ready")
        client.stateUpdateHandler = { if $0 == .ready { ready.fulfill() } }
        client.start(queue: .main)
        wait(for: [ready], timeout: 10)
        let metadata = client.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata
        XCTAssertNotNil(metadata)
        if let security = metadata?.securityProtocolMetadata {
            XCTAssertEqual(sec_protocol_metadata_get_negotiated_tls_protocol_version(security), .TLSv12)
            XCTAssertEqual(
                sec_protocol_metadata_get_negotiated_tls_ciphersuite(security).rawValue,
                UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))
        }
        client.cancel(); server.stop()
    }

    /// What the iPhone offers in its first message, which is all a stranger can pick from.
    func testTheClientOffersOnlyPreSharedKeySuites() throws {
        let server = try listener(.tcp)
        let hello = expectation(description: "client hello")
        var offered: [UInt16] = []
        server.newConnectionHandler = { connection in
            connection.start(queue: .main)
            connection.receive(minimumIncompleteLength: 50, maximumLength: 4_096) { data, _, _, _ in
                guard offered.isEmpty, let data else { return }
                offered = Self.cipherSuites(in: [UInt8](data))
                hello.fulfill()
            }
        }
        server.start(queue: .main)
        let client = MicClient(pairing: pairing)
        client.start()
        wait(for: [hello], timeout: 10)
        client.stop(); server.cancel()
        // The system adds three more pre-shared key suites (AES 128 and 256). No certificate suite, no TLS 1.3.
        // 0x00FF only says that renegotiation is handled safely. It is not a suite that can be chosen.
        let keyOnly: Set<UInt16> = [0x00A8, 0x00A9, 0x00AE, 0x00AF]
        let suites = Set(offered).subtracting([0x00FF])
        XCTAssertTrue(suites.contains(UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256)))
        XCTAssertTrue(suites.isSubset(of: keyOnly), suites.map { String(format: "0x%04X", $0) }.joined(separator: " "))
    }

    // MARK: - Helpers

    private var endpoint: NWEndpoint {
        .service(name: pairing.macID, type: MicTransport.serviceType, domain: "local.", interface: nil)
    }

    /// Stands where the Mac would, under the same name.
    private func listener(_ parameters: NWParameters) throws -> NWListener {
        let listener = try NWListener(using: parameters)
        listener.service = NWListener.Service(name: pairing.macID, type: MicTransport.serviceType)
        return listener
    }

    private func assertClientRefuses(_ parameters: NWParameters) throws {
        let server = try listener(parameters)
        let reached = expectation(description: "the iPhone tried")
        reached.assertForOverFulfill = false
        let accepted = expectation(description: "must not connect or send audio")
        accepted.isInverted = true
        accepted.assertForOverFulfill = false
        server.newConnectionHandler = { connection in
            reached.fulfill()
            connection.start(queue: .main)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 4_096) { data, _, _, _ in
                if data?.isEmpty == false { accepted.fulfill() }
            }
        }
        server.start(queue: .main)
        let client = MicClient(pairing: pairing)
        let packet = packet
        client.onStateChange = {
            guard $0 == .connected else { return }
            accepted.fulfill()
            client.send(packet)
        }
        client.start()
        wait(for: [reached], timeout: 10, enforceOrder: false)
        wait(for: [accepted], timeout: 4)
        client.stop(); server.cancel()
    }

    private func assertServerRefuses(_ parameters: NWParameters, sending: Bool = false) {
        let server = MicServer(pairing: pairing)
        let refused = expectation(description: "refused")
        refused.assertForOverFulfill = false
        let accepted = expectation(description: "no audio from this device")
        accepted.isInverted = true
        accepted.assertForOverFulfill = false
        server.onConnectedChange = { if $0 { accepted.fulfill() } }
        server.onPacket = { _ in accepted.fulfill() }
        server.onEvent = { if case .refused = $0 { refused.fulfill() } }
        server.start()
        let client = NWConnection(to: endpoint, using: parameters)
        let bytes = packet.encoded()
        client.stateUpdateHandler = { if $0 == .ready { client.send(content: bytes, completion: .idempotent) } }
        if sending { client.send(content: bytes, completion: .idempotent) }
        client.start(queue: .main)
        wait(for: [refused], timeout: 10)
        wait(for: [accepted], timeout: 2)
        client.cancel(); server.stop()
    }

    private func certificateParameters(_ identity: sec_identity_t, _ version: tls_protocol_version_t) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_local_identity(tls.securityProtocolOptions, identity)
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, version)
        sec_protocol_options_set_max_tls_protocol_version(tls.securityProtocolOptions, version)
        return NWParameters(tls: tls)
    }

    /// A throwaway self-signed identity, read straight into memory.
    private func makeIdentity() throws -> sec_identity_t {
        guard #available(macOS 15, *) else { throw XCTSkip("Importing without a Keychain needs macOS 15") }
        let folder = FileManager.default.temporaryDirectory.appending(path: "sidemic-tls-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func openssl(_ arguments: [String]) throws {
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/openssl")
            process.arguments = arguments
            process.currentDirectoryURL = folder
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0)
        }
        try openssl(["req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1", "-subj", "/CN=stranger",
                     "-keyout", "key.pem", "-out", "cert.pem"])
        try openssl(["pkcs12", "-export", "-inkey", "key.pem", "-in", "cert.pem", "-out", "id.p12",
                     "-passout", "pass:test"])
        let options = [kSecImportExportPassphrase: "test", kSecImportToMemoryOnly: true] as [CFString: Any]
        var items: CFArray?
        let data = try Data(contentsOf: folder.appending(path: "id.p12"))
        XCTAssertEqual(SecPKCS12Import(data as CFData, options as CFDictionary, &items), errSecSuccess)
        let first = try XCTUnwrap((items as? [[String: Any]])?.first)
        let identity = first[kSecImportItemIdentity as String] as! SecIdentity
        return try XCTUnwrap(sec_identity_create(identity))
    }

    /// Reads the suite list out of a TLS ClientHello.
    private static func cipherSuites(in bytes: [UInt8]) -> [UInt16] {
        // Record header 5, handshake header 4, version 2, random 32, then the session ID.
        guard bytes.count > 44, bytes[0] == 0x16, bytes[5] == 0x01 else { return [] }
        var index = 43
        index += 1 + Int(bytes[index])
        guard index + 2 <= bytes.count else { return [] }
        let count = Int(bytes[index]) << 8 | Int(bytes[index + 1])
        index += 2
        guard index + count <= bytes.count else { return [] }
        return stride(from: index, to: index + count, by: 2).map { UInt16(bytes[$0]) << 8 | UInt16(bytes[$0 + 1]) }
    }
}
#endif
