import CryptoKit
import VolantCore
import XCTest
@testable import Volant

/// The Paste Queue in the launcher: adding from clipboard history, reordering, copying one at a time or
/// together, and the Copy Next shortcut. Items are fictional and nothing touches the real clipboard.
@MainActor
final class LauncherPasteQueueTests: XCTestCase {
    private var root: URL!
    private var copied: [String] = []
    private var images: [Data] = []
    private var dismissals = 0

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("paste-queue-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        (copied, images, dismissals) = ([], [], 0)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private func model(clips: [String] = []) -> LauncherModel {
        let clipboard = ClipboardStore(retention: 10, storageURL: root.appendingPathComponent("clips.sqlite"), encryptionKey: SymmetricKey(size: .bits256))
        clips.forEach(clipboard.record)
        let model = LauncherModel(index: AppIndex(entries: []), clipboard: clipboard, notes: NotesStore(directory: root.appendingPathComponent("Notes")),
                                  config: Preferences(), usage: UsageStore(url: root.appendingPathComponent("usage.sqlite")), files: FileSearch(home: .unavailable)) { _ in }
        model.searchesSecondarySources = false
        model.appleShortcuts.loadOverride = { $0([], nil) }
        model.copyText = { [weak self] in self?.copied.append($0) }
        model.copyImage = { [weak self] in self?.images.append($0) }
        model.dismiss = { [weak self] in self?.dismissals += 1 }
        return model
    }

    private func clip(_ id: Int64, _ text: String) -> ClipEntry { ClipEntry(id: id, kind: .text, text: text, copiedAt: Date(timeIntervalSince1970: 0), imageData: nil) }
    private func queued(_ model: LauncherModel) -> [String] { model.pasteQueue.items.map(\.text) }

    func testCommandReturnInClipboardHistoryQueuesAndStaysOpen() {
        let model = model(clips: ["first", "second"])
        model.query = "clip"
        XCTAssertEqual(model.selectedRow?.secondaryAction, "Add to Paste Queue")
        model.moveSelection(1)
        model.activateSecondary()
        model.moveSelection(-1)
        model.activateSecondary()
        XCTAssertEqual(queued(model), ["first", "second"])
        XCTAssertEqual(model.actionFeedback, "Added. Items in Paste Queue: 2")
        model.activateSecondary()
        XCTAssertEqual(model.actionFeedback, "Already in Paste Queue.")
        XCTAssertEqual(dismissals, 0)
        XCTAssertTrue(copied.isEmpty)
    }

    func testQueueListsItemsInOrderAndActionsReorderThem() {
        let model = model()
        [clip(1, "one"), clip(2, "two"), clip(3, "three")].forEach(model.addToPasteQueue)
        model.query = "queue"
        XCTAssertEqual(model.rows.map(\.id), ["queued:1", "queued:2", "queued:3", "paste-queue:copyLines", "paste-queue:copyList", "paste-queue:clear"])
        model.toggleActions()
        XCTAssertEqual(model.actionTarget?.id, "queued:1")
        model.performAction(.moveDown, target: model.rows[0])
        XCTAssertEqual(queued(model), ["two", "one", "three"])
        XCTAssertEqual(model.selectedRow?.id, "queued:1", "the moved item stays selected")
        model.activateSecondary()
        XCTAssertEqual(queued(model), ["two", "three"])
        XCTAssertEqual(model.selectedRow?.id, "queued:3", "the next item takes its place")
    }

    func testReturnCopiesAnItemAndTakesItOff() {
        let model = model()
        [clip(1, "one"), clip(2, "two")].forEach(model.addToPasteQueue)
        model.query = "paste queue"
        model.activateSelection()
        XCTAssertEqual(copied, ["one"])
        XCTAssertEqual(queued(model), ["two"])
        XCTAssertEqual(dismissals, 1)
    }

    func testCopyingAllTogetherEmptiesTheQueue() {
        let model = model()
        [clip(1, "one"), clip(2, "two\nmore")].forEach(model.addToPasteQueue)
        model.query = "queue"
        model.activate(rowID: "paste-queue:copyList")
        XCTAssertEqual(copied, ["- one\n- two\n  more"])
        XCTAssertTrue(model.pasteQueue.items.isEmpty)
        XCTAssertEqual(dismissals, 1)
        XCTAssertTrue(model.rows.isEmpty)
        XCTAssertNotNil(model.notice)
    }

    func testAnImageIsNeverDroppedFromACombinedCopy() {
        let model = model()
        model.addToPasteQueue(clip(1, "one"))
        model.addToPasteQueue(ClipEntry(id: 2, kind: .image, text: "Image", copiedAt: Date(), imageData: Data([7])))
        model.query = "queue"
        model.activate(rowID: "paste-queue:copyLines")
        XCTAssertTrue(copied.isEmpty)
        XCTAssertEqual(model.pasteQueue.items.count, 2)
        XCTAssertEqual(dismissals, 0)
        XCTAssertNotNil(model.actionFeedback)
    }

    func testCopyNextWorksThroughTheQueue() {
        let model = model()
        model.addToPasteQueue(clip(1, "one"))
        model.addToPasteQueue(ClipEntry(id: 2, kind: .image, text: "Image", copiedAt: Date(), imageData: Data([7])))
        XCTAssertEqual(model.copyNextFromPasteQueue().message, "Press ⌘V to paste. Items left: 1")
        XCTAssertTrue(model.copyNextFromPasteQueue().copied)
        XCTAssertEqual(copied, ["one"])
        XCTAssertEqual(images, [Data([7])])
        XCTAssertFalse(model.copyNextFromPasteQueue().copied)
        XCTAssertEqual(copied.count + images.count, 2, "an empty queue leaves the clipboard alone")
    }

    func testClearingHistoryClearsTheQueueAndNothingIsRemembered() {
        let model = model()
        [clip(1, "one"), clip(2, "two")].forEach(model.addToPasteQueue)
        model.query = "queue"
        model.activate(rowID: "paste-queue:clear")
        XCTAssertTrue(model.pasteQueue.items.isEmpty)
        XCTAssertTrue(copied.isEmpty)
        model.addToPasteQueue(clip(1, "one"))
        model.activate(rowID: "queued:1")
        XCTAssertEqual(model.usage.score("queued:1"), 0)
    }
}
