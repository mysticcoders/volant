import AppKit
import VolantCore
import XCTest
@testable import Volant

/// The File Shelf keeps references: they survive a restart, follow moved files, report lost ones, and
/// never touch the files. Files are fictional and live in a temporary folder.
final class FileShelfStoreTests: XCTestCase {
    private var root: URL!
    private var storage: URL { root.appendingPathComponent("shelf.json") }
    /// Where each fake bookmark leads; nil once its file is gone.
    private var targets: [Data: URL?] = [:]
    private var open: [String: Int] = [:]
    private var refused: Set<String> = []

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("shelf-" + UUID().uuidString).standardizedFileURL
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        (targets, open, refused) = ([:], [:], [])
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private func file(_ name: String) throws -> URL {
        let url = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(name.utf8).write(to: url)
        return url
    }

    /// Bookmarks that follow `targets`, counting how many times each file's access is open.
    private func store() -> FileShelfStore {
        FileShelfStore(storage: storage, access: FileShelfStore.Access(
            bookmark: { [unowned self] url in
                if refused.contains(url.lastPathComponent) { throw CocoaError(.fileReadNoPermission) }
                let data = Data(UUID().uuidString.utf8)
                targets[data] = url
                return data
            },
            resolve: { [unowned self] data in (targets[data] ?? nil).map { ($0, false) } },
            start: { [unowned self] url in open[url.lastPathComponent, default: 0] += 1; return true },
            stop: { [unowned self] url in open[url.lastPathComponent, default: 0] -= 1 }))
    }

    private func move(_ from: URL, to name: String) throws {
        let destination = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: from, to: destination)
        for (data, url) in targets where url == from { targets[data] = destination }
    }

    func testFilesSurviveARestartInOrder() throws {
        let one = try file("one.txt"), two = try file("two.txt")
        store().add([two, one, two])
        let reopened = store()
        XCTAssertEqual(reopened.entries.map(\.url), [two, one])
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: storage.path)[.posixPermissions] as? Int, 0o600)
    }

    func testAMovedFileIsFollowedAndADeletedOneIsMissing() throws {
        let one = try file("one.txt"), two = try file("two.txt"), three = try file("three.txt")
        let shelf = store()
        shelf.add([one, two, three])
        try move(one, to: "elsewhere/renamed.txt")
        try FileManager.default.removeItem(at: two)
        try move(three, to: ".Trash/three.txt")
        shelf.refresh()
        XCTAssertEqual(shelf.entries.map { $0.url?.lastPathComponent }, ["renamed.txt", nil, nil])
        XCTAssertEqual(shelf.entries.map(\.item.name), ["renamed.txt", "two.txt", "three.txt"])
        XCTAssertEqual(store().entries.map { $0.url?.lastPathComponent }, ["renamed.txt", nil, nil])
        try move(root.appendingPathComponent(".Trash/three.txt"), to: "three.txt")
        shelf.refresh()
        XCTAssertEqual(shelf.entries[2].url, three, "a file put back is found again")
    }

    func testRemovingTakesOnlyTheReferenceAndReleasesAccess() throws {
        let one = try file("one.txt"), two = try file("two.txt")
        var shelf: FileShelfStore? = store()
        shelf?.add([one, two])
        shelf?.refresh()
        XCTAssertEqual(open, ["one.txt": 1, "two.txt": 1], "refreshing opens nothing twice")
        shelf?.remove([try XCTUnwrap(shelf?.entries.first?.id)])
        XCTAssertEqual(open, ["one.txt": 0, "two.txt": 1])
        shelf?.clear()
        XCTAssertEqual(open, ["one.txt": 0, "two.txt": 0])
        XCTAssertEqual(try String(contentsOf: one, encoding: .utf8), "one.txt")
        XCTAssertEqual(try String(contentsOf: two, encoding: .utf8), "two.txt")
        shelf?.add([one])
        shelf = nil
        XCTAssertEqual(open["one.txt"], 0)
    }

    func testOneFileThatCannotBeAddedDoesNotStopTheRest() throws {
        let one = try file("one.txt"), locked = try file("locked.txt"), two = try file("two.txt")
        refused = ["locked.txt"]
        let shelf = store()
        shelf.add([one, locked, two, try XCTUnwrap(URL(string: "https://example.com/a.txt"))])
        XCTAssertEqual(shelf.entries.map(\.url), [one, two])
        XCTAssertEqual(shelf.problem?.contains("locked.txt"), true)
    }

    func testAnUnreadableShelfIsSetAsideNotOverwritten() throws {
        try Data("not json".utf8).write(to: storage)
        store().add([try file("one.txt")])
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("shelf.unreadable.json"), encoding: .utf8), "not json")
        XCTAssertEqual(store().entries.count, 1)
    }

    /// The real bookmarks, on files this process can already reach.
    func testRealBookmarksFollowAMove() throws {
        let one = try file("one.txt")
        let access = FileShelfStore.Access(bookmark: { try $0.bookmarkData() }, resolve: { data in
            var stale = false
            return (try? URL(resolvingBookmarkData: data, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &stale)).map { ($0, stale) }
        })
        FileShelfStore(storage: storage, access: access).add([one])
        try FileManager.default.moveItem(at: one, to: root.appendingPathComponent("moved.txt"))
        XCTAssertEqual(FileShelfStore(storage: storage, access: access).entries.first?.url?.lastPathComponent, "moved.txt")
    }

    func testDraggingOutNeverOffersAMove() {
        for risky: NSDragOperation in [.move, .delete, .generic] { XCTAssertFalse(FileShelfDrag.out.contains(risky)) }
        XCTAssertTrue(FileShelfDrag.out.contains(.copy))
        XCTAssertEqual(FileShelfDrag.accepting([.copy, .move, .generic]), .copy)
        XCTAssertEqual(FileShelfDrag.accepting(.link), .link)
        XCTAssertEqual(FileShelfDrag.accepting(.move), [], "a drag that could only move the file is refused")
    }

    @MainActor func testTheListOffersFoundFilesAndReadsDroppedOnes() throws {
        let one = try file("one.txt"), two = try file("two.txt")
        let shelf = store()
        shelf.add([one, two])
        try FileManager.default.removeItem(at: two)
        shelf.refresh()
        let controller = FileShelfController(store: shelf)
        controller.show(shelf.entries)
        XCTAssertEqual(controller.tableView(controller.table, pasteboardWriterForRow: 0) as? URL, one)
        XCTAssertNil(controller.tableView(controller.table, pasteboardWriterForRow: 1))
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("shelf-test-" + UUID().uuidString))
        defer { pasteboard.releaseGlobally() }
        pasteboard.writeObjects([one as NSURL, try XCTUnwrap(NSURL(string: "https://example.com"))])
        XCTAssertEqual(FileShelfController.files(on: pasteboard).map(\.lastPathComponent), ["one.txt"])
        controller.table.selectRowIndexes([1], byExtendingSelection: false)
        controller.removeSelected(nil)
        XCTAssertEqual(shelf.entries.map(\.url), [one])
    }

    func testTheShelfOpensBesideThePointerAndOnScreen() {
        let area = NSRect(x: 0, y: 0, width: 1000, height: 800), size = NSSize(width: 280, height: 340)
        XCTAssertEqual(FileShelfPanel.origin(beside: NSPoint(x: 200, y: 400), size: size, in: area), NSPoint(x: 224, y: 230))
        XCTAssertEqual(FileShelfPanel.origin(beside: NSPoint(x: 950, y: 400), size: size, in: area).x, 646, "left of the pointer near the right edge")
        for pointer in [NSPoint(x: 5, y: 5), NSPoint(x: 995, y: 795)] {
            XCTAssertTrue(area.contains(NSRect(origin: FileShelfPanel.origin(beside: pointer, size: size, in: area), size: size)))
        }
    }
}
