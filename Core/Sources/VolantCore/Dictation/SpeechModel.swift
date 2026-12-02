import Foundation

/// Where the optional Parakeet speech model lives on this Mac: Parakeet Ultra (Moondream's
/// retraining of NVIDIA Parakeet TDT 0.6B v3, CC BY 4.0) as FluidInference's Core ML build, the
/// same model as Volant for iPhone. `VolantModelHost` downloads it into Volant's app group and
/// `VolantSpeechHost` runs it from there; the app does neither (ADR 0015). It is per Mac: never
/// synced, never backed up, and removed from Settings.
public enum ParakeetModelLocation {
    /// The app group the app and both speech helpers share.
    public static let appGroup = "REMBT6JY4N.com.mysticcoders.volant"
    /// The model's folder inside the group container: FluidAudio 0.18.4 loads Ultra only from a folder
    /// with this name, whatever folder it is given beside it.
    public static let folder = "Models/parakeet-ultra"
    /// Written last, holding `ParakeetModelManifest.revision`, once every file is verified.
    public static let marker = ".volant-complete"
    /// The download size Settings quotes before the owner starts it.
    public static let approximateSize = "630 MB"

    /// The model folder inside a group container.
    public static func directory(in container: URL) -> URL {
        container.appendingPathComponent(folder, isDirectory: true)
    }
}

/// The exact files of the model, pinned to one revision of FluidInference's repository on Hugging
/// Face, each with its size and SHA-256. `VolantModelHost` downloads only these paths at this
/// revision and keeps a file only when both match, so the model on disk is byte for byte the one
/// reviewed here. A new model version is a change to this list, shipped in an update.
public enum ParakeetModelManifest {
    public struct File: Equatable, Sendable {
        public let path: String
        public let size: Int64
        public let sha256: String
    }

    public static let repository = "FluidInference/parakeet-ultra-coreml"
    public static let revision = "95eaa59a39d4394f047a4dc5cce480388a60d1b6"

    public static let files: [File] = [
        File(path: "Decoder.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "fe92b6cfaa012abd5248c0bc877832f19807015abffc60d87b8ccc8ccb48b3b5"),
        File(path: "Decoder.mlmodelc/coremldata.bin", size: 560, sha256: "3b06e66768f0df7e21795f50e2b29300e33eeb1a2579dc42c695279c2d308497"),
        File(path: "Decoder.mlmodelc/model.mil", size: 13110, sha256: "956f600207f88396017ca5c96cfa3acd5bfee60835a5b44b762e033a8fb28955"),
        File(path: "Decoder.mlmodelc/weights/weight.bin", size: 23604992, sha256: "02a0d219f281b9665bc10c8768649403b2eebbbf4b44c627041d948e0de11bb4"),
        File(path: "Encoder.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "d87101d824d6723cf95304da33755c3c60e762663b9ef2b0c4bd0aa166a09a0d"),
        File(path: "Encoder.mlmodelc/coremldata.bin", size: 514, sha256: "397a84a4062f563cbc5f56077c674f09a61d85be5090f61d2f1932afb92ac0fe"),
        File(path: "Encoder.mlmodelc/model.mil", size: 1002653, sha256: "f5d601568a4171d99a314c0fe3f6bc67715da2623732a3fb566e050ea83e5848"),
        File(path: "Encoder.mlmodelc/weights/weight.bin", size: 594211328, sha256: "315ba01f33cadbf601d43ac7f5c86208b7aa75fdaa34705c9869d5abe3521c9b"),
        File(path: "JointDecisionv3.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "68d38ca646aebafa7a9329e2efda50f5767c49e89fdb5f77f212072bb66f97c4"),
        File(path: "JointDecisionv3.mlmodelc/coremldata.bin", size: 592, sha256: "5e3af5a4ce686f6c237cadbd9284e10d333bc0e1546633cd0e430e6194044bc4"),
        File(path: "JointDecisionv3.mlmodelc/model.mil", size: 11777, sha256: "791b3c3cf3eb2079c84623fc880f6bba008d1366e5f8b03e9a8ed8bd4d7194a0"),
        File(path: "JointDecisionv3.mlmodelc/weights/weight.bin", size: 12642764, sha256: "3f310b85b82341c53ec383025ab094a4e462ee1c592e1ad7c6bfe39cff66ca25"),
        File(path: "Preprocessor.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "c9beeb989c8d66f8be11df59bc6df277ec76cee404f6865b46243835ef562f6d"),
        File(path: "Preprocessor.mlmodelc/coremldata.bin", size: 486, sha256: "dbde3f2300842c1fd51ef3ff948a0bcffe65ffd2dca10707f2509f32c1d65b1d"),
        File(path: "Preprocessor.mlmodelc/metadata.json", size: 2841, sha256: "2a98699e22d279dd37fa1d238aeb1c6db1df0d6fad687775324157689d8f3acf"),
        File(path: "Preprocessor.mlmodelc/model.mil", size: 28181, sha256: "4b8518a956450fec57f06c2a21bdffc26973f7f1fa6842fb38fe917f896b6b93"),
        File(path: "Preprocessor.mlmodelc/weights/weight.bin", size: 491072, sha256: "129b76e3aeafa8afa3ea76d995b964b145fe83700d579f6ff42c4c38fa0968ea"),
        File(path: "config.json", size: 414, sha256: "965c69bf500c7be18958df6438dc1ba897721690ae412937ca7c91e28cec1870"),
        File(path: "parakeet_v3_vocab.json", size: 151122, sha256: "7ec60e05f1b24480736ec0eed40900f4626bce1fa9a60fd700ec7e2a59198735"),
        File(path: "parakeet_vocab.json", size: 151122, sha256: "7ec60e05f1b24480736ec0eed40900f4626bce1fa9a60fd700ec7e2a59198735"),
    ]

    /// Bytes to download when nothing is on disk yet.
    public static var totalSize: Int64 { files.reduce(0) { $0 + $1.size } }

    /// Where a file is fetched from: the pinned revision, never a branch.
    public static func url(for file: File) -> URL {
        URL(string: "https://huggingface.co/\(repository)/resolve/\(revision)/\(file.path)")!
    }

    /// Hosts a download may be redirected to: Hugging Face and its CDN, over HTTPS only.
    public static func allowsRedirect(to url: URL?) -> Bool {
        guard let url, url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return host == "huggingface.co" || host.hasSuffix(".hf.co")
    }

    /// Whether the model in `directory` was completely downloaded at this revision: the marker names
    /// it and every file has its listed size. Hashes are checked once, while downloading.
    public static func isComplete(at directory: URL) -> Bool {
        let marker = directory.appendingPathComponent(ParakeetModelLocation.marker)
        guard let written = try? String(contentsOf: marker, encoding: .utf8),
              written.trimmingCharacters(in: .whitespacesAndNewlines) == revision else { return false }
        return files.allSatisfy { file in
            let attributes = try? FileManager.default.attributesOfItem(atPath: directory.appendingPathComponent(file.path).path)
            return (attributes?[.size] as? NSNumber)?.int64Value == file.size
        }
    }
}

/// The model helper's whole API: start the one fixed download, report how it is going, or cancel
/// it. It takes no URL, path or model name from the app, so the only thing it can fetch is
/// `ParakeetModelManifest` and the only place it writes is `ParakeetModelLocation.folder`.
@objc public protocol VolantModelHostProtocol {
    /// Starts the download if none is running. Replies nil when started or already running, or a
    /// `HostMessage` wire when it cannot start.
    func startParakeetDownload(reply: @escaping (String?) -> Void)
    /// The current `ParakeetDownloadStatus`, JSON encoded.
    func parakeetDownloadStatus(reply: @escaping (Data?) -> Void)
    /// Stops a running download; verified files stay, and the next download skips them.
    func cancelParakeetDownload()
}

/// How the model download is going, as the helper reports it.
public struct ParakeetDownloadStatus: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        case idle, preparing, downloading, finished, failed
    }

    public var phase: Phase
    /// From 0 to 1 while downloading.
    public var fraction: Double
    public var completedFiles: Int
    public var totalFiles: Int
    /// A `HostMessage` wire when the download failed.
    public var failure: String?

    public init(phase: Phase, fraction: Double = 0, completedFiles: Int = 0, totalFiles: Int = 0, failure: String? = nil) {
        self.phase = phase
        self.fraction = fraction
        self.completedFiles = completedFiles
        self.totalFiles = totalFiles
        self.failure = failure
    }

    public static let idle = ParakeetDownloadStatus(phase: .idle)

    /// Whether a download is in progress.
    public var isRunning: Bool {
        phase == .preparing || phase == .downloading
    }
}

/// The speech helper's whole API: load the downloaded model, and transcribe 16 kHz mono float
/// samples. It has no network access, reads only `ParakeetModelLocation.folder`, and keeps
/// neither audio nor text after replying.
@objc public protocol VolantSpeechHostProtocol {
    /// Loads the model if needed. Replies nil when ready, or a `HostMessage` wire.
    func prepareParakeet(reply: @escaping (String?) -> Void)
    /// Transcribes little-endian 32-bit float samples at 16 kHz, at least one second and at most
    /// `ParakeetReading.maximumSamples`. Replies with a JSON `ParakeetReading`, or a `HostMessage` wire.
    func transcribeParakeet(samples: Data, reply: @escaping (Data?, String?) -> Void)
}

/// One pass's text, and its words with where each ends in seconds from the first sample, when the
/// model gives token timings.
public struct ParakeetReading: Codable, Equatable, Sendable {
    /// Ten minutes of 16 kHz audio: the longest recording the helper transcribes in one pass.
    public static let maximumSamples = 16_000 * 600

    public var text: String
    public var words: [String]
    public var ends: [Double]?

    public init(text: String, words: [String], ends: [Double]?) {
        self.text = text
        self.words = words
        self.ends = ends
    }
}
