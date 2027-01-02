import Combine
import Foundation
import VolantCore

/// The File Shelf's items and where each one is now. Dropping a file onto the shelf is what lets the
/// sandboxed app reach it; a security-scoped bookmark keeps that access across restarts. The bookmarks
/// and last paths are saved in `shelf.json`, on this Mac only. The files themselves are never written,
/// moved or deleted here.
final class FileShelfStore: ObservableObject {
    struct Entry: Identifiable, Equatable {
        let item: ShelfItem
        /// Nil while the file can't be found: deleted, in the Trash, or on a disk that isn't connected.
        let url: URL?
        var id: UUID { item.id }
    }

    /// Makes and resolves bookmarks. Tests replace it to move and lose files without a sandbox.
    struct Access {
        var bookmark: (URL) throws -> Data = { try $0.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) }
        /// The file's URL and whether its bookmark needs renewing, or nil when it can't be found.
        var resolve: (Data) -> (url: URL, stale: Bool)? = { data in
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI, .withoutMounting], relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
            return (url, stale)
        }
        var start: (URL) -> Bool = { $0.startAccessingSecurityScopedResource() }
        var stop: (URL) -> Void = { $0.stopAccessingSecurityScopedResource() }
    }

    static var defaultURL: URL { Preferences.supportDirectory.appendingPathComponent("shelf.json") }

    @Published private(set) var entries: [Entry] = []
    /// Why the last drop or save didn't fully work, shown at the bottom of the shelf.
    @Published private(set) var problem: String?
    private var shelf = FileShelf()
    /// URLs whose access is held open, so they can be dragged out at any time; released when removed.
    private var opened: [UUID: URL] = [:]
    private let storage: URL
    private let access: Access

    init(storage: URL = FileShelfStore.defaultURL, access: Access = Access()) {
        self.storage = storage
        self.access = access
        load()
        refresh()
    }

    deinit { opened.values.forEach(access.stop) }

    /// Adds files in the order given. One that can't be added is named, and the rest still are.
    func add(_ urls: [URL]) {
        problem = nil
        var changed = false
        for url in urls where url.isFileURL {
            let file = url.standardizedFileURL
            guard !shelf.contains(path: file.path) else { continue }
            do {
                let item = ShelfItem(bookmark: try access.bookmark(file), path: file.path)
                guard shelf.add(item) == .added else {
                    problem = String(localized: "The shelf is full.", comment: "File Shelf message: no more files can be added")
                    break
                }
                changed = true
            } catch {
                problem = String(localized: "Couldn’t add “\(file.lastPathComponent)”.", comment: "File Shelf message; the value is a file name")
            }
        }
        guard changed else { return }
        save()
        refresh()
    }

    /// Takes items off the shelf. The files stay where they are.
    func remove(_ ids: Set<UUID>) {
        problem = nil
        for id in ids { opened.removeValue(forKey: id).map(access.stop) }
        shelf.remove(ids)
        save()
        refresh()
    }

    func clear() { remove(Set(shelf.items.map(\.id))) }

    /// Finds every item again, following files that moved and renewing their bookmarks.
    func refresh() {
        var changed = false
        entries = shelf.items.map { item in
            guard let found = locate(item) else { return Entry(item: item, url: nil) }
            var current = item
            current.path = found.url.path
            if found.stale || current.path != item.path, let renewed = try? access.bookmark(found.url) { current.bookmark = renewed }
            changed = shelf.update(current) || changed
            return Entry(item: current, url: found.url)
        }
        if changed { save() }
    }

    /// Where an item is now, with its access open. The bookmark is asked only when the file isn't where
    /// it was, since an open one already knows.
    private func locate(_ item: ShelfItem) -> (url: URL, stale: Bool)? {
        if let url = opened[item.id], !FileShelf.isTrashed(url.path), (try? url.checkResourceIsReachable()) == true { return (url, false) }
        guard let found = access.resolve(item.bookmark) else { return nil }
        let started = access.start(found.url)
        guard !FileShelf.isTrashed(found.url.path), (try? found.url.checkResourceIsReachable()) == true else {
            if started { access.stop(found.url) }
            return nil
        }
        opened.removeValue(forKey: item.id).map(access.stop)
        if started { opened[item.id] = found.url }
        return found
    }

    /// Reads the saved shelf. One that can't be read is set aside rather than overwritten by the next save.
    private func load() {
        guard let data = try? Data(contentsOf: storage) else { return }
        if let saved = try? JSONDecoder().decode(FileShelf.self, from: data) { shelf = saved; return }
        let aside = storage.deletingPathExtension().appendingPathExtension("unreadable.json")
        try? FileManager.default.removeItem(at: aside)
        try? FileManager.default.moveItem(at: storage, to: aside)
    }

    private func save() {
        do {
            try JSONEncoder().encode(shelf).write(to: storage, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: storage.path)
        } catch {
            problem = String(localized: "Couldn’t save the shelf.", comment: "File Shelf message: the list of files could not be written to disk")
        }
    }
}
