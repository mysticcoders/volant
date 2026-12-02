import XCTest
@testable import VolantCore

/// The live window shows each pass's reading after the frozen words, schedules passes by new audio,
/// and freezes only words the latest two passes agree on, once a pass is longer than the window.
final class LiveTranscriptWindowTests: XCTestCase {
    private let rate = Int(LiveTranscriptWindow.sampleRate)

    private func pass(_ text: String, ends: [Double]? = nil, seconds: Double) -> LiveTranscriptWindow.Pass {
        LiveTranscriptWindow.Pass(words: text.split(separator: " ").map(String.init), ends: ends, samples: Int(seconds * LiveTranscriptWindow.sampleRate))
    }

    /// A pass is due after a second of audio, then after each further half second.
    func testPassesAreDueByNewAudio() {
        var window = LiveTranscriptWindow()
        XCTAssertFalse(window.isPassDue(totalSamples: rate / 2))
        XCTAssertTrue(window.isPassDue(totalSamples: rate))
        window.passStarted(totalSamples: rate)
        XCTAssertFalse(window.isPassDue(totalSamples: rate + rate / 4))
        XCTAssertTrue(window.isPassDue(totalSamples: rate + rate / 2))
    }

    /// Within the window each pass replaces the text, and nothing is frozen.
    func testShortPassesReplaceTheText() {
        var window = LiveTranscriptWindow()
        XCTAssertEqual(window.take(pass("so when we", seconds: 2)), "so when we")
        XCTAssertEqual(window.take(pass("so when we clip", seconds: 3)), "so when we clip")
        XCTAssertTrue(window.frozen.isEmpty)
        XCTAssertEqual(window.windowStart, 0)
    }

    /// Past the window, agreed words that end well before the pass's end are frozen and the window
    /// moves past them; the newest words stay in the window.
    func testLongPassFreezesAgreedEarlyWords() {
        var window = LiveTranscriptWindow()
        let words = "one two three four five six seven eight"
        let ends = [1.0, 2.0, 3.0, 4.0, 18.0, 19.0, 20.0, 21.0]
        _ = window.take(pass(words, ends: ends, seconds: 21.5))
        XCTAssertTrue(window.frozen.isEmpty, "a single pass has nothing to agree with")
        let shown = window.take(pass(words, ends: ends, seconds: 22))
        XCTAssertEqual(shown, words)
        XCTAssertEqual(window.frozen, ["one", "two", "three", "four"])
        XCTAssertEqual(window.windowStart, 4 * rate)
        XCTAssertEqual(window.take(pass("five six seven eight nine", ends: [14, 15, 16, 17, 18], seconds: 18.5)),
                       "one two three four five six seven eight nine")
    }

    /// Words the latest two passes read differently are never frozen, however long the pass, so the
    /// text cannot flip between readings once the window has moved.
    func testDisagreementBlocksFreezing() {
        var window = LiveTranscriptWindow()
        let ends = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]
        _ = window.take(pass("that we can and can work", ends: ends, seconds: 21))
        _ = window.take(pass("that we can can work on", ends: ends, seconds: 22))
        XCTAssertEqual(window.frozen, ["that"], "three words agree; the holdback keeps the last two of them open")
        XCTAssertFalse(window.frozen.contains("and"))
    }

    /// Case and punctuation do not count as disagreement.
    func testAgreementIgnoresCaseAndPunctuation() {
        XCTAssertTrue(LiveTranscriptWindow.same("And", "and,"))
        XCTAssertFalse(LiveTranscriptWindow.same("can", "and"))
    }

    /// Without token timings nothing is frozen, so the window simply grows.
    func testNoTimingsNeverFreeze() {
        var window = LiveTranscriptWindow()
        _ = window.take(pass("a b c d e", seconds: 25))
        _ = window.take(pass("a b c d e", seconds: 26))
        XCTAssertTrue(window.frozen.isEmpty)
    }
}
