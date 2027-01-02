import XCTest
@testable import Volant

/// Random but repeatable sessions with the launcher; see docs/replayable-tests.md. A failure prints the
/// shortest trace that still breaks the same rule, ready to replay.
@MainActor
final class LauncherSimulationTests: XCTestCase {
    /// Choices for one query, replies in and out of order, contacts arriving above a selected file, a
    /// contact chosen from below the apps, and Actions open while files arrive.
    private static let searchTraces = ["nodrno.", "notfp.", "nota.bfgp.", "notfuq.", "notqurnotq.", "notfukq.", "1+1r1+.", "SrS.", "LrL."]
    /// Each scope entered, searched, left by Escape and by Delete, and left with a reply still due.
    private static let scopeTraces = ["Crtr", "Frtt.e.e", "Frtabbb.", "Prtp.r", "Prtee.p", "Frteet.f"]

    /// Three items queued, reordered and copied one by one, by shortcut and together.
    private static let queueTraces = ["VwdwdwQNMr", "VwdwQxxx", "VwdwdwQdddr", "VwdwQddddrQ", "VwQkwwQ", "VwwQwQ."]

    func testPasteQueue() throws { try simulate(LauncherSimulation.queueAlphabet, directed: Self.queueTraces) }

    func testSearching() throws { try simulate(LauncherSimulation.searchAlphabet, directed: Self.searchTraces) }

    func testScopes() throws { try simulate(LauncherSimulation.scopeAlphabet, directed: Self.scopeTraces) }

    private func simulate(_ alphabet: String, directed: [String]) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("simulation-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let (clipboard, notes) = LauncherSimulation.fixtures(in: root)
        let failure = SimulationOptions().firstFailure(alphabet: alphabet, directed: directed) { trace in
            autoreleasepool { LauncherSimulation.run(trace, root: root, clipboard: clipboard, notes: notes) }
        }
        if let failure { XCTFail(failure) }
    }
}

/// The generator, the shrinker and the report, against a stand-in for the launcher with a known bug.
final class SimulationTraceTests: XCTestCase {
    private static let rule = "no b after a"

    /// Breaks its rule once an `a` has been followed, at any distance, by a `b`.
    private func planted(_ trace: String) -> SimulationFailure? {
        guard let a = trace.firstIndex(of: "a"), trace[a...].contains("b") else { return nil }
        return SimulationFailure(rule: Self.rule, detail: trace)
    }

    func testASeedAlwaysGivesTheSameTrace() {
        let trace = SimulationTrace.generate(alphabet: "abc", seed: 7, steps: 40)
        XCTAssertEqual(trace, SimulationTrace.generate(alphabet: "abc", seed: 7, steps: 40))
        XCTAssertNotEqual(trace, SimulationTrace.generate(alphabet: "abc", seed: 8, steps: 40))
        XCTAssertEqual(trace.count, 40)
        XCTAssertTrue(Set(trace).isSubset(of: Set("abc")))
    }

    func testShrinkingKeepsOnlyTheStepsThatMatter() {
        XCTAssertEqual(SimulationTrace.shrink("ccbcaccdccbcd", breaking: Self.rule, run: planted), "ab")
    }

    func testShrinkingNeverSwitchesToAnotherRule() {
        let run: (String) -> SimulationFailure? = { trace in
            self.planted(trace) ?? (trace.contains("c") ? SimulationFailure(rule: "no c", detail: trace) : nil)
        }
        XCTAssertEqual(SimulationTrace.shrink("cab", breaking: Self.rule, run: run), "ab")
    }

    func testAFailureReportsItsShortestTraceAndSeed() throws {
        let options = SimulationOptions(environment: ["VOLANT_SIM_SEED": "3", "VOLANT_SIM_STEPS": "60"])
        let report = try XCTUnwrap(options.firstFailure(alphabet: "abcd", directed: [], run: planted))
        XCTAssertTrue(report.contains("VOLANT_SIM_REPLAY='ab'"), report)
        XCTAssertTrue(report.contains("seed 3"), report)
    }

    func testAReplayRunsOnlyItsTrace() {
        var ran: [String] = []
        let options = SimulationOptions(environment: ["VOLANT_SIM_REPLAY": "cc"])
        XCTAssertNil(options.firstFailure(alphabet: "ab", directed: ["ab"]) { ran.append($0); return nil })
        XCTAssertEqual(ran, ["cc"])
    }
}
