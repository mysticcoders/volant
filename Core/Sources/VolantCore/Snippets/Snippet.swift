import Foundation

public struct Snippet: Codable, Hashable {
    public var name: String
    public var keyword: String
    public var body: String

    public init(name: String, keyword: String, body: String) {
        self.name = name
        self.keyword = keyword
        self.body = body
    }
}

extension Snippet {
    /// The snippet's text with its placeholders filled in, as it is copied or typed: `{date}`,
    /// `{isodate}`, `{time}` and `{datetime}` from `now`, a new `{uuid}`, and `{clipboard}` from
    /// `clipboard`, which is asked only when the text has that placeholder, since reading the
    /// pasteboard can prompt the owner. The placeholders are listed in
    /// `LauncherEntries.snippetPlaceholders`.
    public static func expand(_ body: String, now: Date = Date(), clipboard: () -> String?) -> String {
        var text = body
        text = text.replacingOccurrences(of: "{date}", with: now.formatted(date: .abbreviated, time: .omitted))
        text = text.replacingOccurrences(of: "{isodate}", with: now.formatted(.iso8601.year().month().day()))
        text = text.replacingOccurrences(of: "{time}", with: now.formatted(date: .omitted, time: .shortened))
        text = text.replacingOccurrences(of: "{datetime}", with: now.formatted(date: .abbreviated, time: .shortened))
        text = text.replacingOccurrences(of: "{uuid}", with: UUID().uuidString)
        if text.contains("{clipboard}") { text = text.replacingOccurrences(of: "{clipboard}", with: clipboard() ?? "") }
        return text
    }
}
