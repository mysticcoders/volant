import Foundation

/// What the owner chose for one exact query, and which choice should come first. Each choice adds one to
/// its own score and cuts the others to about a third, so one mistaken pick doesn't unseat a result
/// chosen many times, while a second pick in a row, or a first pick against a weak habit, does.
public enum LearnedChoices {
    /// One result chosen for a query: its key, stored score and last use.
    public struct Choice: Equatable, Sendable {
        public let key: String
        public let score: Double
        public let last: Date
        public init(key: String, score: Double, last: Date) { self.key = key; self.score = score; self.last = last }
    }

    public static let halfLife: TimeInterval = 30 * 24 * 3600
    /// Keeps a habit of years from needing more than two picks to change.
    public static let maximumScore = 8.0
    /// What a choice keeps of its score when another is picked instead: 2^-1.5.
    public static let passedOver = 0.35355339059327379
    /// Passed-over choices weaker than this are forgotten.
    public static let forgotten = 0.05

    /// The query's choices after picking `key` at `now`.
    public static func picking(_ key: String, from choices: [Choice], now: Date = Date()) -> [Choice] {
        let score = { (choice: Choice) in Frecency.decayed(score: choice.score, last: choice.last, now: now, halfLife: halfLife) }
        let before = choices.first { $0.key == key }.map(score) ?? 0
        let others = choices.filter { $0.key != key }.map { Choice(key: $0.key, score: score($0) * passedOver, last: now) }
        return others.filter { $0.score >= forgotten } + [Choice(key: key, score: min(before + 1, maximumScore), last: now)]
    }

    /// The choice to put first: the strongest now, and the latest pick between equals.
    public static func leader(_ choices: [Choice], now: Date = Date()) -> String? {
        choices.max { first, second in
            let scores = [first, second].map { Frecency.decayed(score: $0.score, last: $0.last, now: now, halfLife: halfLife) }
            return scores[0] == scores[1] ? first.last < second.last : scores[0] < scores[1]
        }?.key
    }
}
