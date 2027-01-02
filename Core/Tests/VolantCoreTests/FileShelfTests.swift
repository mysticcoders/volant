import XCTest

@testable import VolantCore

/// What the shelf holds: one reference per file, in order, until removed.
final class FileShelfTests: XCTestCase {
    private func item(_ path: String) -> ShelfItem { ShelfItem(bookmark: Data(path.utf8), path: path) }

    func testItemsKeepTheirOrderAndAppearOnce() {
        var shelf = FileShelf()
        XCTAssertEqual(shelf.add(item("/a/one.txt")), .added)
        XCTAssertEqual(shelf.add(item("/b/one.txt")), .added, "the same name in another folder is another file")
        XCTAssertEqual(shelf.add(item("/a/one.txt")), .duplicate)
        XCTAssertEqual(shelf.items.map(\.folderName), ["a", "b"])
        XCTAssertEqual(shelf.items.map(\.name), ["one.txt", "one.txt"])
        shelf.remove([shelf.items[0].id])
        XCTAssertEqual(shelf.items.map(\.path), ["/b/one.txt"])
    }

    func testTheShelfFills() {
        var shelf = FileShelf()
        for index in 0..<FileShelf.limit { XCTAssertEqual(shelf.add(item("/a/\(index)")), .added) }
        XCTAssertEqual(shelf.add(item("/a/more")), .full)
    }

    func testAMovedItemKeepsItsPlaceAndSurvivesSaving() throws {
        var shelf = FileShelf()
        _ = shelf.add(item("/a/one.txt"))
        _ = shelf.add(item("/a/two.txt"))
        var moved = shelf.items[0]
        XCTAssertFalse(shelf.update(moved))
        moved.path = "/c/one.txt"
        XCTAssertTrue(shelf.update(moved))
        XCTAssertFalse(shelf.update(item("/nowhere")))
        XCTAssertEqual(try JSONDecoder().decode(FileShelf.self, from: JSONEncoder().encode(shelf)), shelf)
        XCTAssertEqual(shelf.items.map(\.path), ["/c/one.txt", "/a/two.txt"])
    }

    func testTrash() {
        XCTAssertTrue(FileShelf.isTrashed("/Users/fixture/.Trash/one.txt"))
        XCTAssertTrue(FileShelf.isTrashed("/Volumes/Disk/.Trashes/501/one.txt"))
        XCTAssertFalse(FileShelf.isTrashed("/Users/fixture/Trash/one.txt"))
    }
}
