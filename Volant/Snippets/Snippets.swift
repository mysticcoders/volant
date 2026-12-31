import AppKit
import VolantCore


/// Expands placeholders at copy time, with VolantCore's rules and the Mac's clipboard. No paste;
/// the result lands on the clipboard.
enum SnippetExpander {
    static func expand(_ body: String, now: Date = Date()) -> String {
        Snippet.expand(body, now: now) { NSPasteboard.general.string(forType: .string) }
    }

    static func search(_ snippets: [Snippet], _ term: String, limit: Int = 6) -> [Snippet] {
        let t = term.lowercased().trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return Array(snippets.prefix(limit)) }
        let exact = snippets.filter { $0.keyword.lowercased() == t }
        let rest = snippets.filter { !exact.contains($0) && ($0.name.lowercased().contains(t) || $0.keyword.lowercased().hasPrefix(t)) }
        return Array((exact + rest).prefix(limit))
    }
}
