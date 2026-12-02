import AppKit
import AVFoundation
import Foundation
import Synchronization
import VolantCore

// Speech has existed since macOS 10.15, so canImport(Speech) is true even on the macOS 15 SDK
// where SpeechAnalyzer, SpeechTranscriber and AnalyzerInput do not exist. FoundationModels only
// ships in the macOS 26 SDK, so it stands in for "this was built against an SDK new enough to see
// those symbols". Without it the whole feature compiles out and reports that it needs macOS 26.
#if canImport(Speech) && canImport(FoundationModels)
import Speech
#endif

/// On-device dictation through Apple's SpeechAnalyzer. Audio never leaves this Mac, the models are
/// system-managed, and the transcript is handed back to the caller rather than written anywhere.
///
/// Speech transcription needs no entitlement of its own, but capturing the microphone does:
/// `com.apple.security.device.audio-input`, plus the usual microphone permission prompt. Both were
/// measured before this was written. The framework is macOS 26 and later while Volant supports
/// macOS 15, so this follows the pattern `AppleFoundationModel` established: absent, not broken.
///
/// Results are requested with `.fastResults` as well as `.volatileResults`, which shows words about
/// four times sooner while speaking with nearly the same finished text; the measurement is in
/// docs/dictation-at-cursor-design.md.
///
/// With `engine` set to Parakeet, the downloaded Parakeet model transcribes instead, on any
/// supported macOS: `LiveTranscriptWindow` shows live text from a pass over the audio every half
/// second, and the finished text comes from one pass over the whole recording after release, so
/// nothing is typed while speaking (docs/dictation-parakeet.md).
final class SpeechDictation: ObservableObject {
    enum Availability: Equatable {
        case ready
        case unavailable(String)

        var isReady: Bool { self == .ready }
        var reason: String? { if case .unavailable(let text) = self { return text }; return nil }
    }

    enum DictationError: LocalizedError {
        case noCompatibleAudioFormat
        var errorDescription: String? {
            String(localized: "This Mac's microphone format cannot be used for dictation.")
        }
    }

    enum Phase: Equatable {
        case idle, listening, finishing, failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var transcript = ""

    var isListening: Bool { phase == .listening }

    /// Called on the main actor with each finalized phrase, in order, for typing while speaking.
    /// Volatile text that may still change is never passed here.
    var onFinalPhrase: ((String) -> Void)?
    /// Removes filler sounds from English phrases before they are shown, typed or copied.
    var removesFillers = true
    /// Writes spoken numbers as digits, punctuation names as marks and spoken lists as lines.
    var formatsSpokenText = true
    /// Runs Apple Intelligence over the finished transcript before lists are formed. The caller
    /// turns it off when phrases are typed while speaking, since the finished text is not typed then.
    var cleansUpWithAppleIntelligence = false
    /// The owner's words: offered to the recognizer as hints, then corrected in every phrase.
    var vocabulary: [DictationVocabularyEntry] = []
    /// Also replaces words the spell checker doesn't know that sound like a vocabulary word.
    var fixesCloseMatches = true
    /// Which speech model transcribes the next dictation.
    var engine: DictationEngine = .apple

    nonisolated static var availability: Availability {
        #if canImport(Speech) && canImport(FoundationModels)
        guard #available(macOS 26.0, *) else { return .unavailable(requiresNewerSystem) }
        guard SpeechTranscriber.isAvailable else {
            return .unavailable(String(localized: "On-device dictation is unavailable on this Mac."))
        }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .denied, .restricted:
            return .unavailable(String(localized: "Microphone access is off. Turn it on in System Settings, Privacy & Security, Microphone."))
        default:
            return .ready
        }
        #else
        return .unavailable(requiresNewerSystem)
        #endif
    }

    /// Whether `engine` can dictate now. Parakeet needs its downloaded model and the microphone, not
    /// macOS 26.
    nonisolated static func availability(for engine: DictationEngine) -> Availability {
        guard engine == .parakeet else { return availability }
        guard ParakeetModelStore.isDownloaded else {
            return .unavailable(String(localized: "Download the Parakeet speech model in Settings, Dictation, first."))
        }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .denied, .restricted:
            return .unavailable(String(localized: "Microphone access is off. Turn it on in System Settings, Privacy & Security, Microphone."))
        default:
            return .ready
        }
    }

    private static var requiresNewerSystem: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return String(localized: "Dictation needs macOS 26 or later. This Mac runs macOS \(version.majorVersion).\(version.minorVersion).")
    }

    #if canImport(Speech) && canImport(FoundationModels)
    @available(macOS 26.0, *)
    private final class Session {
        let engine = AVAudioEngine()
        var analyzer: SpeechAnalyzer?
        var transcriber: SpeechTranscriber?
        var locale: Locale?
        var stream: AsyncStream<AnalyzerInput>.Continuation?
        var collector: Task<Void, Never>?
        var converter: AVAudioConverter?
        let meter = LevelMeter()
    }
    private var session: Any?
    #endif

    /// A dictation's audio as 16 kHz mono samples, appended on the audio thread and read by passes.
    private final class SampleBuffer {
        private let samples = Mutex<[Float]>([])

        init(reserving capacity: Int) {
            samples.withLock { $0.reserveCapacity(capacity) }
        }

        func append(_ frames: UnsafeBufferPointer<Float>) {
            samples.withLock { $0.append(contentsOf: frames) }
        }

        var count: Int { samples.withLock { $0.count } }

        func slice(from start: Int, to end: Int) -> [Float] {
            samples.withLock { Array($0[start..<end]) }
        }

        var all: [Float] { samples.withLock { $0 } }
    }

    /// One Parakeet dictation: the microphone, its audio as 16 kHz mono samples, and the live passes.
    private final class ParakeetSession {
        let engine = AVAudioEngine()
        let samples = SampleBuffer(reserving: SpeechDictation.reservedSamples)
        let meter = LevelMeter()
        let locale: Locale
        let clean: (String) -> String
        var window = LiveTranscriptWindow()
        var passes: Task<Void, Never>?

        init(locale: Locale, clean: @escaping (String) -> String) {
            self.locale = locale
            self.clean = clean
        }
    }
    private var parakeetSession: ParakeetSession?
    /// About two minutes of 16 kHz audio, reserved up front so the audio thread rarely allocates.
    static let reservedSamples = 16_000 * 120

    /// The loudest audio buffer so far, written only by the realtime tap and read only after the tap is
    /// removed.
    private final class LevelMeter {
        var loudest = DictationLevel.floor
    }

    /// How long capture continues after the owner releases the key, so the last word isn't cut off.
    /// hex measured that stopping at release lost the final word in 3 of 10 clips (issue #323).
    static let releaseTail: TimeInterval = 0.2
    /// Microphone buffers kept while the analyzer is still being set up, about a minute of audio.
    static let bufferedInputs = 256

    /// Starts capture. `finished` receives the final transcript, or nil when nothing was said.
    func start(finished: @escaping (String?) -> Void) {
        guard phase != .listening else { return }
        let availability = Self.availability(for: engine)
        guard availability.isReady else {
            phase = .failed(availability.reason ?? String(localized: "Dictation is unavailable."))
            finished(nil)
            return
        }
        transcript = ""
        if engine == .parakeet {
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    guard granted else {
                        self.phase = .failed(String(localized: "Dictation needs microphone access."))
                        finished(nil)
                        return
                    }
                    self.beginParakeet(finished: finished)
                }
            }
            return
        }
        #if canImport(Speech) && canImport(FoundationModels)
        guard #available(macOS 26.0, *) else { phase = .failed(Self.requiresNewerSystem); finished(nil); return }
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard granted else {
                    self.phase = .failed(String(localized: "Dictation needs microphone access."))
                    finished(nil)
                    return
                }
                self.begin(finished: finished)
            }
        }
        #else
        phase = .failed(Self.requiresNewerSystem)
        finished(nil)
        #endif
    }

    #if canImport(Speech) && canImport(FoundationModels)
    @available(macOS 26.0, *)
    private func begin(finished: @escaping (String?) -> Void) {
        let session = Session()
        self.session = session
        phase = .listening
        Task {
            do {
                let locale = await Self.bestLocale()
                session.locale = locale
                let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [],
                                                    reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
                session.transcriber = transcriber
                if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                    try await request.downloadAndInstall()
                }
                let vocabulary = self.vocabulary

                // The microphone runs at the hardware rate, typically 48 kHz, while the analyzer
                // wants its own format, typically 16 kHz. AnalyzerInput traps on a mismatched
                // buffer, and the tap runs on the realtime audio thread where a trap kills the
                // process, so the conversion happens before anything is handed over.
                let inputFormat = session.engine.inputNode.inputFormat(forBus: 0)
                guard let analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(
                    compatibleWith: [transcriber], considering: inputFormat) else {
                    throw DictationError.noCompatibleAudioFormat
                }
                guard let converter = AVAudioConverter(from: inputFormat, to: analyzerFormat) else {
                    throw DictationError.noCompatibleAudioFormat
                }
                session.converter = converter

                // Capture starts before the analyzer is built, so words spoken while it is set up are
                // kept in the stream instead of lost.
                let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream(bufferingPolicy: .bufferingNewest(Self.bufferedInputs))
                session.stream = continuation
                let meter = session.meter
                session.engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { buffer, _ in
                    // Nothing in here may trap: this is the realtime audio thread, where a trap
                    // takes the whole process down rather than surfacing as an error.
                    if let channels = buffer.floatChannelData, buffer.frameLength > 0 {
                        let level = DictationLevel.decibels(UnsafeBufferPointer(start: channels[0], count: Int(buffer.frameLength)))
                        if level > meter.loudest { meter.loudest = level }
                    }
                    guard let converted = SpeechDictation.convert(buffer, using: converter, to: analyzerFormat)
                    else { return }
                    continuation.yield(AnalyzerInput(buffer: converted))
                }
                session.engine.prepare()
                try session.engine.start()

                let analyzer = SpeechAnalyzer(modules: [transcriber])
                session.analyzer = analyzer
                // The terms go to the analyzer as contextual strings too. On macOS 27.0.1 SpeechTranscriber
                // ignored them in every measured clip (docs/dictation-vocabulary.md), so the
                // corrections below are what the owner relies on; the hints cost nothing if a later
                // system honors them.
                let hints = DictationVocabulary.hints(vocabulary)
                if !hints.isEmpty {
                    let context = AnalysisContext()
                    context.contextualStrings[.general] = hints
                    try? await analyzer.setContext(context)
                }
                try await analyzer.prepareToAnalyze(in: analyzerFormat)
                try await analyzer.start(inputSequence: stream)

                session.collector = Task { @MainActor in
                    // Volatile results refine as you speak, so the newest value replaces the last.
                    // Each phrase is cleaned and corrected before it is shown or typed, so a filler or
                    // a known mishearing never appears.
                    var settled = ""
                    let clean = self.phraseCleaner(locale: locale)
                    do {
                        for try await result in transcriber.results {
                            let text = clean(String(result.text.characters))
                            if result.isFinal {
                                settled += text
                                self.transcript = settled
                                if !text.isEmpty { self.onFinalPhrase?(text) }
                            } else {
                                self.transcript = settled + text
                            }
                        }
                    } catch {
                        self.phase = .failed(error.localizedDescription)
                    }
                }
            } catch {
                await MainActor.run {
                    session.engine.inputNode.removeTap(onBus: 0)
                    session.engine.stop()
                    session.stream?.finish()
                    self.phase = .failed(error.localizedDescription)
                    self.session = nil
                    finished(nil)
                }
            }
        }
    }
    #endif


    /// The cleanup each phrase gets before it is shown, typed or copied, for both engines: filler
    /// removal, the owner's vocabulary, close matches, then spoken numbers and punctuation.
    func phraseCleaner(locale: Locale) -> (String) -> String {
        let vocabulary = self.vocabulary
        let removesFillers = self.removesFillers
        let closeMatches = fixesCloseMatches && DictationCleanup.supports(locale) && !vocabulary.isEmpty
        let formats = formatsSpokenText
        let protectedTerms = vocabulary.map(\.term)
        var knownWords: [String: Bool] = [:]
        let isKnown = { (word: String) -> Bool in
            if let known = knownWords[word] { return known }
            let known = SpeechDictation.spellCheckerKnows(word, locale: locale)
            knownWords[word] = known
            return known
        }
        return { text in
            let exact = DictationVocabulary.applying(vocabulary, to: removesFillers ? DictationCleanup.removingFillers(text, locale: locale) : text)
            let corrected = closeMatches ? DictationCloseMatch.correcting(vocabulary, in: exact, isKnownWord: isKnown) : exact
            return formats ? DictationFormatting.formattingPhrase(corrected, locale: locale, protectedTerms: protectedTerms) : corrected
        }
    }

    /// Starts a Parakeet dictation: the microphone tap keeps 16 kHz mono samples, and a pass over
    /// the window runs every half second once a second of audio has arrived, its reading cleaned
    /// and shown. The model loads while the owner starts speaking.
    private func beginParakeet(finished: @escaping (String?) -> Void) {
        let locale = Locale.current
        let session = ParakeetSession(locale: locale, clean: phraseCleaner(locale: locale))
        parakeetSession = session
        phase = .listening
        Task { _ = try? await ParakeetTranscriber.shared.load() }
        let inputFormat = session.engine.inputNode.inputFormat(forBus: 0)
        guard let modelFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: LiveTranscriptWindow.sampleRate, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: inputFormat, to: modelFormat) else {
            parakeetSession = nil
            phase = .failed(DictationError.noCompatibleAudioFormat.localizedDescription)
            return finished(nil)
        }
        let meter = session.meter
        let samples = session.samples
        session.engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { buffer, _ in
            if let channels = buffer.floatChannelData, buffer.frameLength > 0 {
                let level = DictationLevel.decibels(UnsafeBufferPointer(start: channels[0], count: Int(buffer.frameLength)))
                if level > meter.loudest { meter.loudest = level }
            }
            guard let converted = SpeechDictation.convert(buffer, using: converter, to: modelFormat),
                  let channel = converted.floatChannelData?[0] else { return }
            let frames = UnsafeBufferPointer(start: channel, count: Int(converted.frameLength))
            samples.append(frames)
        }
        session.engine.prepare()
        do {
            try session.engine.start()
        } catch {
            session.engine.inputNode.removeTap(onBus: 0)
            parakeetSession = nil
            phase = .failed(error.localizedDescription)
            return finished(nil)
        }
        session.passes = Task { @MainActor [weak self, weak session] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, let session, self.parakeetSession === session else { return }
                let total = session.samples.count
                guard session.window.isPassDue(totalSamples: total) else { continue }
                session.window.passStarted(totalSamples: total)
                let start = session.window.windowStart
                let slice = session.samples.slice(from: start, to: total)
                guard let reading = try? await ParakeetTranscriber.shared.transcribe(slice),
                      !Task.isCancelled, self.parakeetSession === session else { continue }
                let shown = session.window.take(LiveTranscriptWindow.Pass(words: reading.words, ends: reading.ends, samples: slice.count))
                self.transcript = session.clean(shown).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
    }

    /// Ends a Parakeet dictation after the release tail: the live passes stop, and one pass over
    /// the whole recording writes the finished text, cleaned like every phrase, then given the
    /// optional Apple Intelligence cleanup and list formatting. Silence is discarded unread.
    private func finishParakeet(_ session: ParakeetSession, finished: @escaping (String?) -> Void) {
        phase = .finishing
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Self.releaseTail))
            guard let self, self.parakeetSession === session else { return finished(nil) }
            session.engine.inputNode.removeTap(onBus: 0)
            session.engine.stop()
            session.passes?.cancel()
            _ = await session.passes?.value
            var audio = session.samples.all
            guard !DictationLevel.isSilent(loudest: session.meter.loudest), !audio.isEmpty else {
                self.parakeetSession = nil
                self.transcript = ""
                self.phase = .idle
                return finished(nil)
            }
            if audio.count < LiveTranscriptWindow.minimumSamples {
                audio += [Float](repeating: 0, count: LiveTranscriptWindow.minimumSamples - audio.count)
            }
            var text: String
            do {
                text = session.clean(try await ParakeetTranscriber.shared.transcribe(audio).text)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            } catch {
                self.parakeetSession = nil
                self.phase = .failed(error.localizedDescription)
                return finished(nil)
            }
            if self.cleansUpWithAppleIntelligence, !text.isEmpty,
               let cleaned = await DictationAppleIntelligenceCleanup.clean(text, locale: session.locale, vocabulary: self.vocabulary.map(\.term)) {
                text = cleaned
            }
            if self.formatsSpokenText, !text.isEmpty {
                text = DictationFormatting.formattingTranscript(text, locale: session.locale)
            }
            self.parakeetSession = nil
            self.transcript = text
            self.phase = .idle
            finished(text.isEmpty ? nil : text)
        }
    }

    /// Whether the system spell checker accepts a word in the dictation language, including words the
    /// owner taught it. Close matches only ever replace words it does not know.
    static func spellCheckerKnows(_ word: String, locale: Locale) -> Bool {
        let language = locale.language.languageCode?.identifier ?? "en"
        return NSSpellChecker.shared.checkSpelling(of: word, startingAt: 0, language: language, wrap: false,
                                                   inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
    }

    /// Resamples a microphone buffer into the analyzer's format. `AnalyzerInput` traps on a buffer
    /// whose format does not match, and the caller is the realtime audio thread, so this returns
    /// nil for anything it cannot convert rather than raising.
    static func convert(_ buffer: AVAudioPCMBuffer,
                        using converter: AVAudioConverter,
                        to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard buffer.frameLength > 0 else { return nil }
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1024
        guard let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        var error: NSError?
        var supplied = false
        converter.convert(to: converted, error: &error) { _, status in
            if supplied { status.pointee = .noDataNow; return nil }
            supplied = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, converted.frameLength > 0 else { return nil }
        return converted
    }

    /// Stops capture and reports the transcript. Safe to call when not listening. Capture continues for
    /// `releaseTail` after the call so the last word isn't cut off. A dictation whose loudest moment
    /// stayed below `DictationLevel.silenceThreshold` is discarded without finishing its transcription,
    /// so an accidental tap of the key types nothing.
    func stop(finished: @escaping (String?) -> Void) {
        if let session = parakeetSession, phase == .listening {
            return finishParakeet(session, finished: finished)
        }
        #if canImport(Speech) && canImport(FoundationModels)
        guard #available(macOS 26.0, *), let session = session as? Session, phase == .listening else {
            finished(nil); return
        }
        phase = .finishing
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.releaseTail) { [weak self] in
            guard let self, let current = self.session as? Session, current === session else { finished(nil); return }
            session.engine.inputNode.removeTap(onBus: 0)
            session.engine.stop()
            session.stream?.finish()
            let silent = DictationLevel.isSilent(loudest: session.meter.loudest)
            Task {
                if silent {
                    await session.analyzer?.cancelAndFinishNow()
                    session.collector?.cancel()
                } else {
                    try? await session.analyzer?.finalizeAndFinishThroughEndOfInput()
                }
                _ = await session.collector?.result
                let heard = await MainActor.run { silent ? "" : self.transcript.trimmingCharacters(in: .whitespacesAndNewlines) }
                var cleaned: String?
                if self.cleansUpWithAppleIntelligence, let locale = session.locale, !heard.isEmpty {
                    cleaned = await DictationAppleIntelligenceCleanup.clean(heard, locale: locale, vocabulary: self.vocabulary.map(\.term))
                }
                await MainActor.run {
                    self.session = nil
                    if silent { self.transcript = "" }
                    var text = cleaned ?? heard
                    if self.formatsSpokenText, let locale = session.locale, !text.isEmpty {
                        text = DictationFormatting.formattingTranscript(text, locale: locale)
                    }
                    if case .failed = self.phase {} else { self.phase = .idle }
                    finished(text.isEmpty ? nil : text)
                }
            }
        }
        #else
        finished(nil)
        #endif
    }

    func cancel() {
        if let session = parakeetSession {
            session.passes?.cancel()
            session.engine.inputNode.removeTap(onBus: 0)
            session.engine.stop()
            parakeetSession = nil
        }
        #if canImport(Speech) && canImport(FoundationModels)
        if #available(macOS 26.0, *), let session = session as? Session {
            session.engine.inputNode.removeTap(onBus: 0)
            session.engine.stop()
            session.stream?.finish()
            session.collector?.cancel()
        }
        session = nil
        #endif
        transcript = ""
        phase = .idle
    }

    #if canImport(Speech) && canImport(FoundationModels)
    @available(macOS 26.0, *)
    private static func bestLocale() async -> Locale {
        let supported = await SpeechTranscriber.supportedLocales
        let current = Locale.current
        if supported.contains(where: { $0.identifier(.bcp47) == current.identifier(.bcp47) }) { return current }
        return supported.first { $0.identifier(.bcp47) == "en-US" } ?? current
    }
    #endif
}
