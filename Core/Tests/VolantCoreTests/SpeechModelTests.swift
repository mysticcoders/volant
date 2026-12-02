import XCTest
@testable import VolantCore

/// The Parakeet manifest pins one revision and only Hugging Face hosts, and a model counts as
/// downloaded only with the marker for that revision and every file at its listed size.
final class SpeechModelTests: XCTestCase {
    func testManifestIsPinnedAndComplete() {
        XCTAssertEqual(ParakeetModelManifest.revision.count, 40, "a commit, never a branch")
        XCTAssertEqual(Set(ParakeetModelManifest.files.map(\.path)).count, ParakeetModelManifest.files.count)
        XCTAssertTrue(ParakeetModelManifest.files.allSatisfy { $0.sha256.count == 64 && $0.size > 0 && !$0.path.hasPrefix("/") && !$0.path.contains("..") })
        XCTAssertEqual(ParakeetModelManifest.totalSize, 632_314_500)
        let url = ParakeetModelManifest.url(for: ParakeetModelManifest.files[0])
        XCTAssertEqual(url.host, "huggingface.co")
        XCTAssertTrue(url.path.contains("/resolve/\(ParakeetModelManifest.revision)/"))
    }

    func testRedirectsStayOnHuggingFaceOverHTTPS() {
        XCTAssertTrue(ParakeetModelManifest.allowsRedirect(to: URL(string: "https://us.aws.cdn.hf.co/xet-bridge-us/abc")))
        XCTAssertTrue(ParakeetModelManifest.allowsRedirect(to: URL(string: "https://huggingface.co/x")))
        XCTAssertFalse(ParakeetModelManifest.allowsRedirect(to: URL(string: "http://us.aws.cdn.hf.co/x")))
        XCTAssertFalse(ParakeetModelManifest.allowsRedirect(to: URL(string: "https://hf.co.example.com/x")))
        XCTAssertFalse(ParakeetModelManifest.allowsRedirect(to: URL(string: "https://example.com/hf.co")))
        XCTAssertFalse(ParakeetModelManifest.allowsRedirect(to: nil))
    }

    func testCompletenessNeedsTheMarkerAndEverySize() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        for file in ParakeetModelManifest.files {
            let url = directory.appendingPathComponent(file.path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            XCTAssertTrue(FileManager.default.createFile(atPath: url.path, contents: nil))
            let handle = try FileHandle(forWritingTo: url)
            try handle.truncate(atOffset: UInt64(file.size))
            try handle.close()
        }
        XCTAssertFalse(ParakeetModelManifest.isComplete(at: directory), "no marker yet")
        let marker = directory.appendingPathComponent(ParakeetModelLocation.marker)
        try "0000000000000000000000000000000000000000".write(to: marker, atomically: true, encoding: .utf8)
        XCTAssertFalse(ParakeetModelManifest.isComplete(at: directory), "a marker for another revision")
        try ParakeetModelManifest.revision.write(to: marker, atomically: true, encoding: .utf8)
        XCTAssertTrue(ParakeetModelManifest.isComplete(at: directory))
        try FileManager.default.removeItem(at: directory.appendingPathComponent("config.json"))
        XCTAssertFalse(ParakeetModelManifest.isComplete(at: directory), "a missing file")
    }

    func testReadingRoundTripsAndBoundsAreSane() throws {
        let reading = ParakeetReading(text: "so when we", words: ["so", "when", "we"], ends: [0.4, 0.7, 0.9])
        XCTAssertEqual(try JSONDecoder().decode(ParakeetReading.self, from: JSONEncoder().encode(reading)), reading)
        XCTAssertGreaterThan(ParakeetReading.maximumSamples, LiveTranscriptWindow.minimumSamples)
    }
}
