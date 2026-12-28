import XCTest
@testable import SideMic

final class SplashTests: XCTestCase {
    private func frame(_ time: Double) -> SplashFrame { .at(time, letterCount: 7) }

    func testAVoiceSpreadsFromTheCentreThenSettles() {
        XCTAssertEqual(frame(0).voiceReach(column: 0, offCentre: 0), 0)
        XCTAssertGreaterThan(frame(0.12).voiceReach(column: 0, offCentre: 0), 0)
        XCTAssertEqual(frame(0.12).voiceReach(column: 0, offCentre: 1), 0, "not at the edge yet")
        XCTAssertGreaterThan(frame(0.58).voiceReach(column: 0, offCentre: 1), 0, "arrives later")
        XCTAssertEqual(frame(0.94).voiceReach(column: 0, offCentre: 1), 0, "settled")
        XCTAssertGreaterThan(SplashFrame.loudness(at: 0.12), SplashFrame.loudness(at: 0.22), "first syllable")
        XCTAssertGreaterThan(SplashFrame.loudness(at: 0.36), SplashFrame.loudness(at: 0.22), "second syllable")
    }

    func testNeighbouringColumnsDifferLikeADrawnVoice() {
        let heights = (0..<9).map { frame(0.36).voiceReach(column: $0, offCentre: 0) }
        XCTAssertEqual(Set(heights).count, 9)
        XCTAssertTrue(frame(0.36).isLit(column: 0, offCentre: 0, rise: 0, across: 0.5))
        XCTAssertFalse(frame(0.36).isLit(column: 0, offCentre: 0, rise: 200, across: 0.5))
    }

    func testStreamRevealsTheNameLetterByLetterBehindIt() throws {
        XCTAssertEqual(frame(0.9).letters, 0)
        XCTAssertNil(frame(0.9).head)
        let letters = stride(from: 0.95, through: 1.69, by: 0.01).map { frame($0).letters }
        XCTAssertEqual(letters, letters.sorted())
        XCTAssertEqual(Set(letters), Set(0...7))
        let middle = frame(1.28)
        let head = try XCTUnwrap(middle.head)
        XCTAssertLessThanOrEqual(Double(middle.letters) / 7, head - SplashFrame.trail + 0.001,
                                 "a letter never appears under the stream")
        XCTAssertTrue(middle.isLit(column: 0, offCentre: 1, rise: 0, across: head - 0.05))
        XCTAssertFalse(middle.isLit(column: 0, offCentre: 1, rise: 100, across: head - 0.05))
    }

    func testEndsSolidAndStillInUnderTwoSeconds() {
        XCTAssertLessThan(SplashFrame.duration, 2)
        let end = frame(SplashFrame.duration)
        XCTAssertTrue(end.isFinished)
        XCTAssertEqual(end.letters, 7)
        XCTAssertEqual(end, frame(60))
        XCTAssertTrue(end.isCleared(across: 0.5))
        XCTAssertFalse(end.isLit(column: 0, offCentre: 0, rise: 0, across: 0.5))
    }

    func testAnyNameLengthIsFullyRevealed() {
        for count in [0, 1, 5, 15, 40] {
            XCTAssertEqual(SplashFrame.at(1.69, letterCount: count).letters, count)
        }
    }

    func testLogoLettersAppearInOrderAndAllArrive() {
        XCTAssertEqual(Wordmark.outlines.count, 7)
        XCTAssertEqual(Wordmark.letterEnds, Wordmark.letterEnds.sorted())
        XCTAssertTrue(Wordmark.outlines.allSatisfy { !$0.isEmpty })
        let counts = stride(from: 0, through: SplashFrame.duration, by: 0.01).map {
            SplashFrame.at($0, letterEnds: Wordmark.letterEnds).letters
        }
        XCTAssertEqual(counts, counts.sorted())
        XCTAssertEqual(counts.first, 0)
        XCTAssertEqual(SplashFrame.at(SplashFrame.duration, letterEnds: Wordmark.letterEnds).letters, 7)
    }
}
