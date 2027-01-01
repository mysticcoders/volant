import XCTest

@testable import VolantCore

/// The order items leave the queue in, and how they are joined.
final class PasteQueueTests: XCTestCase {
    private struct Clip: Identifiable, Equatable { let id: Int }

    private func queue(_ ids: Int...) -> PasteQueue<Clip> {
        var queue = PasteQueue<Clip>()
        for id in ids { XCTAssertEqual(queue.add(Clip(id: id)), .added) }
        return queue
    }

    func testItemsLeaveInTheOrderTheyWereAdded() {
        var queue = queue(3, 1, 2)
        XCTAssertEqual([queue.takeFirst(), queue.takeFirst(), queue.takeFirst(), queue.takeFirst()].map { $0?.id }, [3, 1, 2, nil])
    }

    func testAnItemIsQueuedOnceAndTheQueueFills() {
        var queue = queue(1)
        XCTAssertEqual(queue.add(Clip(id: 1)), .duplicate)
        for id in 2...PasteQueue<Clip>.limit { XCTAssertEqual(queue.add(Clip(id: id)), .added) }
        XCTAssertEqual(queue.add(Clip(id: 99)), .full)
        XCTAssertEqual(queue.take(5)?.id, 5)
        XCTAssertNil(queue.take(5))
        XCTAssertEqual(queue.add(Clip(id: 99)), .added)
    }

    func testMovingStopsAtTheEnds() {
        var queue = queue(1, 2, 3)
        XCTAssertTrue(queue.move(3, by: -1))
        XCTAssertEqual(queue.items.map(\.id), [1, 3, 2])
        XCTAssertFalse(queue.move(1, by: -1))
        XCTAssertFalse(queue.move(2, by: 1))
        XCTAssertFalse(queue.move(9, by: 1))
        XCTAssertEqual(queue.items.map(\.id), [1, 3, 2])
    }

    func testCombining() {
        XCTAssertEqual(PasteQueueFormat.lines.combine(["one", "two\n", "three"]), "one\ntwo\n\nthree", "lines keep each text as copied")
        XCTAssertEqual(PasteQueueFormat.list.combine(["one\n", "two\r\nmore\n\nlast", ""]), "- one\n- two\n  more\n\n  last\n- ")
        XCTAssertEqual(PasteQueueFormat.list.combine([]), "")
    }
}
