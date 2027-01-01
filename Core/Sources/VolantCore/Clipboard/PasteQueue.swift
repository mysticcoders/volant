import Foundation

/// Clipboard items set aside to paste in order. Each item appears once, the first is pasted next, and
/// taking an item removes it. The owner's copies stay in memory only, so the queue is never saved.
public struct PasteQueue<Item: Identifiable> {
    public enum Addition: Equatable { case added, duplicate, full }

    /// Bounds memory: an image item can be 8 MB.
    public static var limit: Int { 20 }

    public private(set) var items: [Item] = []
    public init() {}

    public mutating func add(_ item: Item) -> Addition {
        guard !items.contains(where: { $0.id == item.id }) else { return .duplicate }
        guard items.count < Self.limit else { return .full }
        items.append(item)
        return .added
    }

    /// Removes an item and returns it, or nil when it has already gone.
    @discardableResult
    public mutating func take(_ id: Item.ID) -> Item? {
        items.firstIndex { $0.id == id }.map { items.remove(at: $0) }
    }

    /// Removes and returns the item to paste next.
    public mutating func takeFirst() -> Item? { items.isEmpty ? nil : items.removeFirst() }

    /// Moves an item up (negative) or down, stopping at the ends. False when it can't move.
    @discardableResult
    public mutating func move(_ id: Item.ID, by offset: Int) -> Bool {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return false }
        let target = min(max(0, index + offset), items.count - 1)
        guard target != index else { return false }
        items.insert(items.remove(at: index), at: target)
        return true
    }

    public mutating func clear() { items = [] }
}

/// How queued texts are joined when copied together.
public enum PasteQueueFormat: CaseIterable, Sendable {
    case lines, list

    /// One text per line, unchanged, or a Markdown list whose items keep their own line breaks indented.
    public func combine(_ texts: [String]) -> String {
        switch self {
        case .lines: return texts.joined(separator: "\n")
        case .list: return texts.map(Self.listItem).joined(separator: "\n")
        }
    }

    private static func listItem(_ text: String) -> String {
        var lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        while lines.count > 1, lines.last?.isEmpty == true { lines.removeLast() }
        return "- " + lines.enumerated().map { $0.offset == 0 || $0.element.isEmpty ? String($0.element) : "  " + $0.element }.joined(separator: "\n")
    }
}
