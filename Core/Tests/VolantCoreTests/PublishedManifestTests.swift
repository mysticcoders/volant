import XCTest

@testable import VolantCore

/// The complete manifests usevolant.com shows extension authors, checked with the rules the app applies.
/// The website renders the same file (`website/lib/extension-manifests.json`), so an example a reader
/// copies is one Volant accepts once its hash is filled in.
final class PublishedManifestTests: XCTestCase {
    private static let examples = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("website/lib/extension-manifests.json")

    func testEveryPublishedManifestIsAccepted() throws {
        let manifests = try JSONDecoder().decode([String: ExtensionManifest].self, from: Data(contentsOf: Self.examples))
        XCTAssertFalse(manifests.isEmpty)
        for (name, manifest) in manifests {
            XCTAssertNoThrow(try manifest.validate(), "The \(name) example on the website is not a valid manifest")
        }
    }

    /// Decoding ignores keys Volant doesn't know, so a misspelled field would pass validation unnoticed.
    func testPublishedManifestsUseOnlyKnownFields() throws {
        let raw = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: Self.examples)) as? [String: [String: Any]])
        for (name, fields) in raw {
            let decoded = try JSONDecoder().decode(ExtensionManifest.self, from: JSONSerialization.data(withJSONObject: fields))
            let kept = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(decoded)) as? [String: Any])
            XCTAssertEqual(Set(fields.keys), Set(kept.keys), "The \(name) example has a field Volant ignores")
        }
    }
}
