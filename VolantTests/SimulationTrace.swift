import Foundation

/// A rule the launcher broke during a simulation. `rule` names it, so shrinking keeps only traces that
/// break the same one; `detail` says what was seen.
struct SimulationFailure: Equatable {
    let rule: String
    let detail: String
}

/// SplitMix64: a small generator whose sequence depends only on its seed, unlike the system's.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}

/// Traces are strings with one character per step, so a failing one can be pasted back in and replayed.
/// The trace is all a replay needs: it keeps working after the generator or an alphabet changes.
enum SimulationTrace {
    /// `steps` characters drawn from `alphabet`, where repeating a character makes its step likelier.
    static func generate(alphabet: String, seed: UInt64, steps: Int) -> String {
        var generator = SeededGenerator(seed: seed)
        let choices = Array(alphabet)
        return String((0..<steps).map { _ in choices[Int.random(in: 0..<choices.count, using: &generator)] })
    }

    /// The shortest trace found by removing chunks, then single steps, while `run` still breaks `rule`.
    /// Every attempt runs from the start, so `run` must build a clean fixture each time.
    static func shrink(_ trace: String, breaking rule: String, run: (String) -> SimulationFailure?) -> String {
        var steps = Array(trace)
        var size = max(1, steps.count / 2)
        while true {
            var removed = false
            var start = 0
            while start < steps.count {
                var shorter = steps
                shorter.removeSubrange(start..<min(start + size, steps.count))
                if run(String(shorter))?.rule == rule { steps = shorter; removed = true } else { start += size }
            }
            if size > 1 { size /= 2 } else if !removed { return String(steps) }
        }
    }
}

/// How much to simulate, read from the environment. `xcodebuild` passes a variable to the tests when it
/// is prefixed with `TEST_RUNNER_`, such as `TEST_RUNNER_VOLANT_SIM_REPLAY`.
struct SimulationOptions {
    var replay: String?
    var seed: UInt64 = 1
    var cases = 64
    var steps = 48

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        replay = environment["VOLANT_SIM_REPLAY"].flatMap { $0.isEmpty ? nil : $0 }
        seed = environment["VOLANT_SIM_SEED"].flatMap(UInt64.init) ?? seed
        cases = environment["VOLANT_SIM_CASES"].flatMap(Int.init).map { max(1, $0) } ?? cases
        steps = environment["VOLANT_SIM_STEPS"].flatMap(Int.init).map { max(1, $0) } ?? steps
    }

    /// Runs the replay trace alone when there is one, or the directed traces and then the generated
    /// ones. Returns a report of the first failure, shrunk, or nil when every trace passes.
    func firstFailure(alphabet: String, directed: [String], run: (String) -> SimulationFailure?) -> String? {
        if let replay { return run(replay).map { Self.report($0, trace: replay, seed: nil) } }
        for trace in directed {
            if let failure = run(trace) { return Self.shrunkReport(failure, trace: trace, seed: nil, run: run) }
        }
        for offset in 0..<UInt64(cases) {
            let trace = SimulationTrace.generate(alphabet: alphabet, seed: seed &+ offset, steps: steps)
            if let failure = run(trace) { return Self.shrunkReport(failure, trace: trace, seed: seed &+ offset, run: run) }
        }
        return nil
    }

    private static func shrunkReport(_ failure: SimulationFailure, trace: String, seed: UInt64?, run: (String) -> SimulationFailure?) -> String {
        let shortest = SimulationTrace.shrink(trace, breaking: failure.rule, run: run)
        return report(run(shortest) ?? failure, trace: shortest, seed: seed)
    }

    private static func report(_ failure: SimulationFailure, trace: String, seed: UInt64?) -> String {
        let origin = seed.map { "generated from seed \($0)" } ?? "a given trace"
        return "\(failure.rule): \(failure.detail)\nReplay with TEST_RUNNER_VOLANT_SIM_REPLAY='\(trace)' (\(origin))"
    }
}
