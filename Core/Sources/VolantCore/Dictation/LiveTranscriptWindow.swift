import Foundation

/// Live text for a speech model that cannot stream, such as Parakeet: the audio so far is
/// transcribed again every `interval`, and each pass replaces the text shown. Once a pass covers
/// more than `windowSeconds`, the words that this pass and the one before it both read, short of
/// the last `holdback`, and that end at least `keepTentative` before the pass's end, are frozen,
/// and later passes start after them, so a pass never grows past the window.
///
/// Adapted from Hex's `ParakeetLiveTranscriber` (MIT, THIRD_PARTY_NOTICES.md) with two changes
/// measured in docs/dictation-parakeet.md: passes run every half second instead of every second,
/// and words are frozen only when the latest two passes agree on them. Hex keeps the largest count
/// it has ever settled, so after the window moves, words two passes disagree on can be frozen and
/// the text flips between readings. This text is only shown: Parakeet dictation types or copies
/// one full pass over the whole recording after release.
public struct LiveTranscriptWindow {
    /// One pass's reading of the window: its words and, when the model gives token timings, where
    /// each word ends in seconds from the window's start.
    public struct Pass {
        public var words: [String]
        public var ends: [Double]?
        /// How many samples the pass read, from `windowStart`.
        public var samples: Int

        public init(words: [String], ends: [Double]?, samples: Int) {
            self.words = words
            self.ends = ends
            self.samples = samples
        }
    }

    public static let sampleRate = 16_000.0
    /// The model refuses less than a second of audio.
    public static let minimumSamples = 16_000

    /// New audio needed before another pass.
    public var interval: Double = 0.5
    public var windowSeconds: Double = 20
    /// Words ending this close to a pass's end are never frozen.
    public var keepTentative: Double = 5
    /// The newest words two passes agree on that still stay unfrozen.
    public var holdback = 2

    /// Where the current window starts, in samples from the start of the dictation.
    public private(set) var windowStart = 0
    /// Words from earlier windows, kept as they were read.
    public private(set) var frozen: [String] = []
    private var previous: [String] = []
    private var samplesAtLastPass = 0

    public init() {}

    /// Whether enough new audio has arrived for another pass.
    public func isPassDue(totalSamples: Int) -> Bool {
        Double(totalSamples - samplesAtLastPass) >= interval * Self.sampleRate
            && totalSamples - windowStart >= Self.minimumSamples
    }

    /// Records that a pass started over the audio up to `totalSamples`.
    public mutating func passStarted(totalSamples: Int) {
        samplesAtLastPass = totalSamples
    }

    /// Takes a finished pass over the window and returns the text to show: the frozen words, then
    /// this pass's reading.
    public mutating func take(_ pass: Pass) -> String {
        var agreed = 0
        while agreed < min(pass.words.count, previous.count), Self.same(pass.words[agreed], previous[agreed]) {
            agreed += 1
        }
        previous = pass.words
        let shown = (frozen + pass.words).joined(separator: " ")
        freezeIfLong(pass, agreed: max(0, agreed - holdback))
        return shown
    }

    /// Past the window, freezes the agreed words that end `keepTentative` before the pass's end
    /// and starts the next window after the last of them.
    private mutating func freezeIfLong(_ pass: Pass, agreed: Int) {
        let seconds = Double(pass.samples) / Self.sampleRate
        guard seconds > windowSeconds, let ends = pass.ends, ends.count == pass.words.count else { return }
        var count = 0
        while count < agreed, ends[count] < seconds - keepTentative { count += 1 }
        guard count > 0 else { return }
        frozen += pass.words.prefix(count)
        windowStart += Int(ends[count - 1] * Self.sampleRate)
        previous = Array(previous.dropFirst(count))
    }

    /// Words compare without case or surrounding punctuation, so "And" and "and," agree.
    static func same(_ a: String, _ b: String) -> Bool {
        let trim = { (word: String) in word.lowercased().trimmingCharacters(in: .punctuationCharacters) }
        return trim(a) == trim(b)
    }
}
