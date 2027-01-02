import Foundation

/// A file or folder the owner set aside: a reference to it, never a copy of its contents.
public struct ShelfItem: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    /// A security-scoped bookmark, which finds the file again after it moves or Volant restarts.
    public var bookmark: Data
    /// Where it was last seen, for its name and for telling whether it is already on the shelf.
    public var path: String

    public init(id: UUID = UUID(), bookmark: Data, path: String) {
        self.id = id
        self.bookmark = bookmark
        self.path = path
    }

    public var name: String { (path as NSString).lastPathComponent }
    /// The name of the folder holding it, which tells two files with the same name apart.
    public var folderName: String { ((path as NSString).deletingLastPathComponent as NSString).lastPathComponent }
}

/// The File Shelf's contents, in the order they were dropped. Items stay until the owner removes them.
public struct FileShelf: Codable, Equatable, Sendable {
    public enum Addition: Equatable { case added, duplicate, full }

    public static let limit = 100
    public private(set) var items: [ShelfItem] = []

    public init() {}

    public func contains(path: String) -> Bool { items.contains { $0.path == path } }

    public mutating func add(_ item: ShelfItem) -> Addition {
        guard !contains(path: item.path) else { return .duplicate }
        guard items.count < Self.limit else { return .full }
        items.append(item)
        return .added
    }

    /// Records where an item is now. False when nothing changed.
    public mutating func update(_ item: ShelfItem) -> Bool {
        guard let index = items.firstIndex(where: { $0.id == item.id }), items[index] != item else { return false }
        items[index] = item
        return true
    }

    public mutating func remove(_ ids: Set<UUID>) { items.removeAll { ids.contains($0.id) } }

    /// Whether a path is in a Trash, where a deleted file's bookmark still leads.
    public static func isTrashed(_ path: String) -> Bool { path.contains("/.Trash/") || path.contains("/.Trashes/") }
}
