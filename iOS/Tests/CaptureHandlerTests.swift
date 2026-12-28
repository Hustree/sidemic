import XCTest
@testable import SideMic

final class CaptureHandlerTests: XCTestCase {
    /// The view model sets and clears the handlers on the main thread while the capture queues read them.
    /// The race only shows with the Thread Sanitizer on.
    func testHandlersMayBeReplacedWhileCaptureQueuesReadThem() {
        let service = AudioCaptureService()
        let read = expectation(description: "read")
        DispatchQueue.global().async {
            for _ in 0..<2_000 {
                service.onBlock?(CapturedBlock(sampleRate: 48_000, samples: [], level: 0))
                service.onEvent?(.resumed)
            }
            read.fulfill()
        }
        for _ in 0..<2_000 {
            service.onBlock = { _ in }
            service.onEvent = { _ in }
            service.onBlock = nil
            service.onEvent = nil
        }
        wait(for: [read], timeout: 10)
    }
}
