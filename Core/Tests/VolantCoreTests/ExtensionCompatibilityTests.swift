import Foundation
import XCTest
@testable import VolantCore

/// Extensions that declare the oldest Volant they run on (`minimumVolant`).
final class ExtensionCompatibilityTests: XCTestCase {
    /// A stable 64-character lowercase hex digest for fixtures, without CryptoKit.
    private func hash(_ data: Data) -> String {
        (0..<4).map { seed -> String in
            var value: UInt64 = 0xcbf29ce484222325 &+ UInt64(seed)
            for byte in data { value = (value ^ UInt64(byte)) &* 0x100000001b3 }
            return String(format: "%016llx", value)
        }.joined()
    }

    func testVersionsCompareByNumber() {
        XCTAssertTrue(ExtensionCompatibility.isSupported(minimum: nil, appVersion: "0.1.0"))
        XCTAssertTrue(ExtensionCompatibility.isSupported(minimum: "0.4.16", appVersion: "0.4.16"))
        XCTAssertTrue(ExtensionCompatibility.isSupported(minimum: "0.4.9", appVersion: "0.4.16"), "0.4.16 is newer than 0.4.9")
        XCTAssertFalse(ExtensionCompatibility.isSupported(minimum: "0.4.16", appVersion: "0.4.9"))
        XCTAssertFalse(ExtensionCompatibility.isSupported(minimum: "0.5", appVersion: "0.4.99"))
    }

    func testOnlyPlainVersionsAreValid() {
        for valid in ["0.4.16", "1.0", "10.20.3000"] { XCTAssertTrue(ExtensionCompatibility.isValidVersion(valid), valid) }
        for invalid in ["", "1", "0.4.16.1", "v0.4.16", "0.4.x", "0..1", "0.4.16-beta", "12345.0", "٠.٤"] {
            XCTAssertFalse(ExtensionCompatibility.isValidVersion(invalid), invalid)
        }
    }

    func testManifestsAndListingsMustAgree() throws {
        let module = Data([0, 97, 115, 109, 1, 0, 0, 0, 5, 4, 1, 1, 1, 1])
        var manifest = ExtensionManifest(id: "community.fictional.home", name: "Fictional Home", version: "1.0.0", module: "home.wasm",
                                         capabilities: [], sha256: hash(module), output: "items", minimumVolant: "0.4.16")
        XCTAssertNoThrow(try manifest.validate())
        manifest.minimumVolant = "latest"
        XCTAssertThrowsError(try manifest.validate())
        manifest.minimumVolant = "0.4.16"
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(manifest)
        var listing = ExtensionCatalog.Listing(id: manifest.id, name: manifest.name, version: "1.0.0", module: "home.wasm", summary: "Fictional.",
                                               publisher: "Fictional Publisher", license: "MIT", source: "https://example.com/fictional/home",
                                               manifest: .init(sha256: hash(data), size: data.count),
                                               moduleFile: .init(sha256: hash(module), size: module.count))
        XCTAssertThrowsError(try listing.verify(manifest: data, module: module, sha256: hash), "the listing must repeat the minimum")
        listing.minimumVolant = "0.4.16"
        XCTAssertNoThrow(try listing.verify(manifest: data, module: module, sha256: hash))
        XCTAssertTrue(listing.isSupported(appVersion: "0.4.16"))
        XCTAssertFalse(listing.isSupported(appVersion: "0.4.15"))
        listing.minimumVolant = "soon"
        XCTAssertThrowsError(try listing.validate())
    }
}
