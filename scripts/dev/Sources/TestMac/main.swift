// Stands in for the Mac app: pairs the simulator and reports what arrives.
// It plays nothing, stores nothing, and never prints the pairing key or link.
import Foundation
import MicKit

guard CommandLine.arguments.count == 2 else {
    fputs("usage: TestMac <simulator id>\n", stderr)
    exit(64)
}
let simulator = CommandLine.arguments[1]
setvbuf(stdout, nil, _IOLBF, 0)

// Everything below runs on the main queue, including the server's callbacks once handed over.
var isConnected = false
var isMuted = false
var packets = 0
var sumOfSquares = 0.0
var sampleCount = 0

let pairing = Pairing.generate(macName: "Test Mac")
let server = MicServer(pairing: pairing)

server.onConnectedChange = { connected in
    DispatchQueue.main.async {
        isConnected = connected
        print(connected ? "iPhone connected" : "iPhone disconnected")
    }
}
server.onListenerError = { message in
    guard let message else { return }
    DispatchQueue.main.async { print("Cannot listen: \(message)") }
}
server.onPacket = { packet in
    let squares = packet.samples.reduce(0.0) { $0 + pow(Double($1) / 32768, 2) }
    DispatchQueue.main.async {
        // A new mute state starts a new reading, so a muted line never includes live sound.
        if packet.isMuted != isMuted {
            (packets, sumOfSquares, sampleCount) = (0, 0, 0)
            isMuted = packet.isMuted
        }
        packets += 1
        sumOfSquares += squares
        sampleCount += packet.samples.count
    }
}
server.start()

func openPairingLink() {
    let open = Process()
    open.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    open.arguments = ["xcrun", "simctl", "openurl", simulator, pairing.url.absoluteString]
    // Its error text can repeat the link, so none of it is shown.
    open.standardOutput = FileHandle.nullDevice
    open.standardError = FileHandle.nullDevice
    do {
        try open.run()
        open.waitUntilExit()
    } catch {
        print("Could not run simctl: \(error.localizedDescription)")
        exit(1)
    }
    guard open.terminationStatus == 0 else {
        print("Could not open the pairing link in the simulator. Is it booted?")
        exit(1)
    }
    print("Pairing link sent. In the simulator tap \"Pair with this Mac\", then start the mic. Ctrl-C stops.")
}

/// A bar from -60 dB (empty) to 0 dB (full).
func meter(_ decibels: Double) -> String {
    let filled = Int((min(max(decibels, -60), 0) + 60) / 3)
    return String(repeating: "#", count: filled) + String(repeating: ".", count: 20 - filled)
}

func report() {
    defer { (packets, sumOfSquares, sampleCount) = (0, 0, 0) }
    guard isConnected else { return print("waiting for the iPhone") }
    guard packets > 0 else { return print("connected, no audio arriving") }
    let rms = sqrt(sumOfSquares / Double(max(sampleCount, 1)))
    let decibels = rms > 0 ? 20 * log10(rms) : -Double.infinity
    let level = rms > 0 ? String(format: "%4.0f dB", decibels) : "silent "
    print("connected  \(isMuted ? "MUTED" : "LIVE ")  \(level)  [\(meter(decibels))]")
}

let timer = DispatchSource.makeTimerSource(queue: .main)
timer.schedule(deadline: .now() + 1, repeating: 1)
timer.setEventHandler(handler: report)

let stopSignals = [SIGINT, SIGTERM].map { number -> DispatchSourceSignal in
    signal(number, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
    source.setEventHandler {
        server.stop()
        print("\nTest Mac stopped.")
        // Gives the server's queue a moment to close its connections.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { exit(0) }
    }
    source.resume()
    return source
}

DispatchQueue.main.async {
    openPairingLink()
    timer.resume()
}
dispatchMain()
