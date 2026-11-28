import XCTest
@testable import VolantCore

final class SnippetExpansionTests: XCTestCase {
    func testFillsDateClipboardAndIdentifier() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let out = Snippet.expand("Date {isodate} clip:{clipboard} id:{uuid}", now: now) { "X" }
        XCTAssertTrue(out.hasPrefix("Date 2023-11-14 clip:X id:"))
        XCTAssertEqual(out.count, "Date 2023-11-14 clip:X id:".count + 36)
    }

    func testAsksForTheClipboardOnlyWhenTheTextUsesIt() {
        var asked = 0
        XCTAssertEqual(Snippet.expand("Thanks, Alex") { asked += 1; return "X" }, "Thanks, Alex")
        XCTAssertEqual(asked, 0)
        XCTAssertEqual(Snippet.expand("{clipboard} and {clipboard}") { asked += 1; return "X" }, "X and X")
        XCTAssertEqual(asked, 1)
    }

    func testAnEmptyClipboardLeavesNothingBehind() {
        XCTAssertEqual(Snippet.expand("[{clipboard}]") { nil }, "[]")
    }

    func testEveryListedPlaceholderIsFilled() {
        let out = Snippet.expand(LauncherEntries.snippetPlaceholders.joined(separator: " ")) { "X" }
        for placeholder in LauncherEntries.snippetPlaceholders { XCTAssertFalse(out.contains(placeholder), placeholder) }
    }
}
