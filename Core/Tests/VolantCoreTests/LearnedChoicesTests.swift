import XCTest

@testable import VolantCore

/// Per-query choices: a habit survives one mistaken pick, and two picks in a row change it.
final class LearnedChoicesTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    /// The choices left after picking each key in turn, `gap` seconds apart.
    private func choices(_ picks: [String], gap: TimeInterval = 60) -> [LearnedChoices.Choice] {
        picks.enumerated().reduce([]) { LearnedChoices.picking($1.element, from: $0, now: start.addingTimeInterval(Double($1.offset) * gap)) }
    }

    private func leader(_ picks: [String], gap: TimeInterval = 60) -> String? {
        LearnedChoices.leader(choices(picks, gap: gap), now: start.addingTimeInterval(Double(picks.count) * gap))
    }

    func testTheFirstPickLeadsAtOnce() {
        XCTAssertNil(leader([]))
        XCTAssertEqual(leader(["a"]), "a")
    }

    func testAWeakChoiceChangesWithOnePick() {
        XCTAssertEqual(leader(["a", "b"]), "b")
        XCTAssertEqual(leader(["a", "a", "b"]), "b")
    }

    func testAHabitSurvivesOneMistakeButNotTwo() {
        let habit = Array(repeating: "a", count: 4)
        XCTAssertEqual(leader(habit + ["b"]), "a")
        XCTAssertEqual(leader(habit + ["b", "b"]), "b")
        XCTAssertEqual(leader(habit + ["b", "a", "a", "b"]), "a", "going back to the habit rebuilds it")
    }

    func testTheLongestHabitStillChangesAfterTwoPicks() {
        XCTAssertEqual(leader(Array(repeating: "a", count: 200) + ["b"]), "a")
        XCTAssertEqual(leader(Array(repeating: "a", count: 200) + ["b", "b"]), "b")
    }

    func testAnOldHabitFadesUntilOnePickReplacesIt() {
        let later = start.addingTimeInterval(120 * 86400)
        let faded = LearnedChoices.picking("b", from: choices(Array(repeating: "a", count: 4)), now: later)
        XCTAssertEqual(LearnedChoices.leader(faded, now: later), "b")
    }

    func testPassedOverChoicesAreForgotten() {
        XCTAssertEqual(choices(["a", "b", "b", "b"]).map(\.key), ["b"])
    }
}
