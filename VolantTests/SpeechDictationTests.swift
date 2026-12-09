import AVFoundation
import XCTest
import VolantCore

@testable import Volant

/// Dictation needs macOS 26 and a microphone grant. These assertions hold either way: on an older
/// system the feature must be absent with a reason, never broken.
@MainActor
final class SpeechDictationTests: XCTestCase {
    func testAvailabilityAlwaysExplainsItselfWhenUnavailable() {
        let availability = SpeechDictation.availability
        if availability.isReady {
            XCTAssertNil(availability.reason)
        } else {
            XCTAssertFalse((availability.reason ?? "").isEmpty, "a refusal has to say what to do about it")
        }
    }

    func testOlderSystemsNameTheRequirement() throws {
        guard #unavailable(macOS 26.0) else { throw XCTSkip("macOS 26 meets the system requirement, so there is none to name") }
        let reason = SpeechDictation.availability.reason ?? ""
        XCTAssertTrue(reason.contains("macOS"))
        XCTAssertFalse(SpeechDictation.availability.isReady)
    }

    func testCancellingASessionThatNeverStartedLeavesItIdleAndEmpty() {
        let dictation = SpeechDictation()
        dictation.cancel()
        dictation.cancel()
        XCTAssertEqual(dictation.phase, .idle)
        XCTAssertTrue(dictation.transcript.isEmpty)
        XCTAssertFalse(dictation.isListening)
    }

    func testStoppingWhenNotListeningReportsNothing() {
        let stopped = expectation(description: "stopped")
        SpeechDictation().stop { transcript in
            XCTAssertNil(transcript)
            stopped.fulfill()
        }
        wait(for: [stopped], timeout: 2)
    }

    func testAnUnavailableSystemFailsWithAReasonRatherThanHanging() throws {
        guard !SpeechDictation.availability.isReady else { throw XCTSkip("Dictation is ready on this Mac, so starting cannot fail for lack of it") }
        let dictation = SpeechDictation()
        let finished = expectation(description: "finished")
        dictation.start { transcript in
            XCTAssertNil(transcript)
            finished.fulfill()
        }
        wait(for: [finished], timeout: 3)
        guard case .failed(let reason) = dictation.phase else {
            return XCTFail("an unavailable system must land in failed")
        }
        XCTAssertFalse(reason.isEmpty)
    }

    /// Apple's engine keeps the availability it always had; asking by engine changes nothing for it.
    func testAppleEngineAvailabilityIsUnchanged() {
        XCTAssertEqual(SpeechDictation.availability(for: .apple), SpeechDictation.availability)
    }

    /// Without its downloaded model, Parakeet refuses with a reason that points to Settings, on any
    /// macOS, instead of falling back to Apple's engine.
    func testParakeetWithoutItsModelPointsToSettings() throws {
        guard !ParakeetModelStore.isDownloaded else { throw XCTSkip("The Parakeet model is downloaded on this Mac") }
        let availability = SpeechDictation.availability(for: .parakeet)
        XCTAssertFalse(availability.isReady)
        XCTAssertTrue((availability.reason ?? "").contains("Settings"))
    }

    /// Starting Parakeet without its model fails with that reason rather than hanging or listening.
    func testParakeetWithoutItsModelFailsToStart() throws {
        guard !ParakeetModelStore.isDownloaded else { throw XCTSkip("The Parakeet model is downloaded on this Mac") }
        let dictation = SpeechDictation()
        dictation.engine = .parakeet
        let finished = expectation(description: "finished")
        dictation.start { transcript in
            XCTAssertNil(transcript)
            finished.fulfill()
        }
        wait(for: [finished], timeout: 3)
        guard case .failed(let reason) = dictation.phase else {
            return XCTFail("Parakeet without its model must land in failed")
        }
        XCTAssertTrue(reason.contains("Settings"))
    }
}

/// The crash that shipped in #85: microphone buffers were handed straight to AnalyzerInput, which
/// traps on a format mismatch — on the realtime audio thread, where a trap kills the process.
/// These use synthesized buffers, so they need no microphone and no macOS 26.
final class SpeechDictationConversionTests: XCTestCase {
    private func format(_ rate: Double, _ channels: AVAudioChannelCount = 1) -> AVAudioFormat {
        AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels)!
    }

    private func tone(_ format: AVAudioFormat, frames: AVAudioFrameCount = 4800) -> AVAudioPCMBuffer {
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        for channel in 0..<Int(format.channelCount) {
            guard let data = buffer.floatChannelData?[channel] else { continue }
            for frame in 0..<Int(frames) {
                data[frame] = sin(Float(frame) * 0.05) * 0.25
            }
        }
        return buffer
    }

    func testMicrophoneRateIsResampledToTheAnalyzerRate() throws {
        let input = format(48000), analyzer = format(16000)
        let converter = try XCTUnwrap(AVAudioConverter(from: input, to: analyzer))

        let converted = try XCTUnwrap(SpeechDictation.convert(tone(input), using: converter, to: analyzer))

        XCTAssertEqual(converted.format.sampleRate, 16000, "a mismatched rate is what made AnalyzerInput trap")
        XCTAssertGreaterThan(converted.frameLength, 0)
        XCTAssertLessThan(converted.frameLength, 4800, "downsampling produces fewer frames")
    }

    func testAnEmptyBufferIsDroppedRatherThanConverted() throws {
        let input = format(48000), analyzer = format(16000)
        let converter = try XCTUnwrap(AVAudioConverter(from: input, to: analyzer))
        let empty = AVAudioPCMBuffer(pcmFormat: input, frameCapacity: 4096)!
        empty.frameLength = 0

        XCTAssertNil(SpeechDictation.convert(empty, using: converter, to: analyzer),
                     "the audio thread must not be asked to convert silence-length buffers")
    }

    /// A microphone mid-switch, as when AirPods go in or come out, reports no rate and no channels;
    /// dictation must wait for it rather than give up on its format.
    func testAnInputWithoutARateOrChannelsIsNotUsableYet() {
        XCTAssertFalse(SpeechDictation.isUsable(AVAudioFormat()))
        XCTAssertTrue(SpeechDictation.isUsable(format(48000)))
        XCTAssertTrue(SpeechDictation.isUsable(format(24000, 1)), "AirPods' headset microphone rate")
    }

    func testMatchingFormatsStillProduceAUsableBuffer() throws {
        let shared = format(16000)
        let converter = try XCTUnwrap(AVAudioConverter(from: shared, to: shared))

        let converted = try XCTUnwrap(SpeechDictation.convert(tone(shared), using: converter, to: shared))
        XCTAssertEqual(converted.format.sampleRate, 16000)
        XCTAssertGreaterThan(converted.frameLength, 0)
    }

    func testStereoInputIsFoldedToTheAnalyzerChannelCount() throws {
        let input = format(48000, 2), analyzer = format(16000, 1)
        let converter = try XCTUnwrap(AVAudioConverter(from: input, to: analyzer))

        let converted = try XCTUnwrap(SpeechDictation.convert(tone(input), using: converter, to: analyzer))
        XCTAssertEqual(converted.format.channelCount, 1)
    }
}
