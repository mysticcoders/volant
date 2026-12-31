import FluidAudio
import Foundation
import VolantCore

/// Runs the downloaded Parakeet model for Volant: loads it once from the app group and keeps it
/// while this process lives, then transcribes the samples each call sends on the Neural Engine. It
/// has no network access and the app sends no path, so the only model it can load is the one
/// `VolantModelHost` verified. Audio and text exist only for the length of a call and are never
/// logged or written.
final class SpeechHost: NSObject, VolantSpeechHostProtocol {
    private static let engine = SpeechEngine()

    func prepareParakeet(reply: @escaping (String?) -> Void) {
        Task {
            do {
                _ = try await Self.engine.load()
                reply(nil)
            } catch {
                reply(Self.wire(for: error))
            }
        }
    }

    func transcribeParakeet(samples: Data, reply: @escaping (Data?, String?) -> Void) {
        let count = samples.count / MemoryLayout<Float>.size
        guard samples.count % MemoryLayout<Float>.size == 0, count >= LiveTranscriptWindow.minimumSamples,
              count <= ParakeetReading.maximumSamples else {
            return reply(nil, HostMessage(.speechTranscriptionFailed).wire)
        }
        let floats = samples.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        Task {
            do {
                let reading = try await Self.engine.transcribe(floats)
                reply(try JSONEncoder().encode(reading), nil)
            } catch {
                reply(nil, Self.wire(for: error))
            }
        }
    }

    /// Stops nothing: a call in flight finishes and its reply is dropped with the connection.
    func stop() {}

    private static func wire(for error: Error) -> String {
        (error as? HostMessage)?.wire ?? HostMessage(.speechTranscriptionFailed).wire
    }
}

/// The loaded model, shared by every call in this process. Concurrent loads share one.
actor SpeechEngine {
    private var manager: AsrManager?
    private var loading: Task<AsrManager, Error>?

    func load() async throws -> AsrManager {
        if let manager { return manager }
        if let loading { return try await loading.value }
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: ParakeetModelLocation.appGroup) else {
            throw HostMessage(.speechModelFolderUnavailable)
        }
        let directory = ParakeetModelLocation.directory(in: container)
        guard ParakeetModelManifest.isComplete(at: directory) else { throw HostMessage(.speechModelNotDownloaded) }
        let task = Task<AsrManager, Error> {
            let models = try await AsrModels.load(from: directory, version: .ultra)
            let manager = AsrManager(config: .default)
            try await manager.loadModels(models)
            return manager
        }
        loading = task
        defer { loading = nil }
        let loaded = try await task.value
        manager = loaded
        return loaded
    }

    /// One pass over the samples: the text, and its words with where each ends when the model
    /// gives token timings that line up with the text's words.
    func transcribe(_ samples: [Float]) async throws -> ParakeetReading {
        let manager = try await load()
        var state = TdtDecoderState.make(decoderLayers: await manager.decoderLayerCount)
        let result = try await manager.transcribe(samples, decoderState: &state)
        let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        let timed = Self.wordEnds(result.tokenTimings ?? [])
        return ParakeetReading(text: text, words: words, ends: timed.count == words.count ? timed : nil)
    }

    /// Where each word ends, from token timings: a token that starts with a space (or
    /// SentencePiece's "▁") starts a word, and the word ends where its last token does.
    static func wordEnds(_ timings: [TokenTiming]) -> [Double] {
        var words: [(text: String, end: Double)] = []
        for timing in timings {
            let token = timing.token
            if token.hasPrefix(" ") || token.hasPrefix("▁") || words.isEmpty {
                words.append((String(token.drop { $0 == " " || $0 == "▁" }), timing.endTime))
            } else {
                words[words.count - 1].text += token
                words[words.count - 1].end = timing.endTime
            }
        }
        return words.filter { !$0.text.isEmpty }.map(\.end)
    }
}
