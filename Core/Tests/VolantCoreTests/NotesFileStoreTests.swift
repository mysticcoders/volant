import XCTest
@testable import VolantCore

/// The shared notes store against a temporary folder: what a reload keeps, and what a reload that
/// reads the folder off the main thread does with changes made while it reads.
@MainActor
final class NotesFileStoreTests: XCTestCase {
    private var folder: URL!
    private var changes = 0

    /// A store whose subclass counts the changes it is told about, as each app's observable store does.
    private final class CountingStore: NotesFileStore {
        var onChange: () -> Void = {}
        override func stateWillChange() { onChange() }
    }

    private static let messages = NotesFileStore.Messages(
        unreadableNote: "unreadable note", unreadableFolder: "unreadable folder",
        unreadableCount: { "\($0) unreadable" }, couldNotCreate: { "create: \($0)" },
        couldNotSave: { "save: \($0)" }, couldNotTrash: { "trash: \($0)" })

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("volant-core-notes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        changes = 0
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func put(_ name: String, _ text: String) throws {
        try text.write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }

    private func makeStore() -> NotesFileStore {
        let store = CountingStore(directory: folder, messages: Self.messages)
        store.onChange = { [weak self] in self?.changes += 1 }
        return store
    }

    private func note(_ id: String, in store: NotesFileStore) -> Note? { store.notes.first { $0.id == id } }

    /// Lets a background reload, and one rerun of it, read the folder and apply the result.
    private func settle() async throws { try await Task.sleep(for: .milliseconds(400)) }

    func testListsNotesWithoutKeepingTheirText() throws {
        try put("a.md", "# Alpha\n\nfirst line")
        try put("b.md", "second\nthird")
        try put("ignored.txt", "not a note")
        let store = makeStore()
        XCTAssertEqual(Set(store.notes.map(\.id)), ["a.md", "b.md"])
        XCTAssertEqual(note("a.md", in: store)?.heading, "Alpha")
        XCTAssertEqual(note("a.md", in: store)?.excerpt, "first line")
        XCTAssertEqual(note("b.md", in: store)?.heading, "second")
        XCTAssertTrue(store.notes.allSatisfy { $0.text == nil })
    }

    func testAStoreCanBeBuiltOffTheMainThread() async throws {
        try put("a.md", "# Alpha")
        let folder = folder!, messages = Self.messages
        let store = await Task.detached { NotesFileStore(directory: folder, messages: messages) }.value
        XCTAssertEqual(store.notes.map(\.id), ["a.md"])
    }

    func testTellsItsSubclassBeforeEachChange() throws {
        let store = makeStore()
        changes = 0
        let created = store.create(initialText: "# New")
        XCTAssertGreaterThan(changes, 0)
        changes = 0
        store.update(created.id, text: "# New\nmore")
        XCTAssertGreaterThan(changes, 0)
        store.flush()
    }

    func testOneKeystrokeChangesTheListOnce() throws {
        let store = makeStore()
        let created = store.create(initialText: "# New")
        let before = store.generation
        store.update(created.id, text: "# New\nmore")
        XCTAssertEqual(store.generation, before + 1)
        store.flush()
    }

    func testCreatedNotesUseTheDatedNameAndTrashingRemovesTheFile() throws {
        let store = makeStore()
        let created = store.create(initialText: "# New")
        XCTAssertNotNil(created.id.range(of: #"^\d{4}-\d{2}-\d{2}-[0-9A-F]{8}\.md$"#, options: .regularExpression))
        XCTAssertTrue(FileManager.default.fileExists(atPath: created.url.path))
        store.delete(created.id)
        XCTAssertTrue(store.notes.isEmpty)
        XCTAssertNil(store.lastError)
        XCTAssertFalse(FileManager.default.fileExists(atPath: created.url.path))
    }

    func testAnUnreadableFolderKeepsTheListAndUsesTheAppsWords() throws {
        try put("a.md", "# Alpha")
        let store = makeStore()
        try FileManager.default.removeItem(at: folder)
        store.reload()
        XCTAssertEqual(store.loadError, "unreadable folder")
        XCTAssertEqual(store.loadMessage, "unreadable folder")
        XCTAssertEqual(store.notes.count, 1)
    }

    func testAnUnreadableNoteUsesTheAppsWords() throws {
        try Data([0xFF, 0xFE, 0xFD]).write(to: folder.appendingPathComponent("bad.md"))
        let store = makeStore()
        XCTAssertEqual(note("bad.md", in: store)?.readError, "unreadable note")
        XCTAssertEqual(store.loadMessage, "1 unreadable")
    }

    func testRelocatingListsTheNewFolder() throws {
        try put("a.md", "# Alpha")
        let store = makeStore()
        let other = folder.appendingPathComponent("Other", isDirectory: true)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try "# Elsewhere".write(to: other.appendingPathComponent("z.md"), atomically: true, encoding: .utf8)
        XCTAssertTrue(store.relocate(to: other))
        XCTAssertEqual(store.directory, other)
        XCTAssertEqual(store.notes.map(\.id), ["z.md"])
    }

    func testABackgroundReloadReturnsAtOnceAndThenFindsChanges() async throws {
        try put("a.md", "# Alpha")
        let store = makeStore()
        try put("b.md", "# Beta")
        try put("a.md", "# Alpha changed, and longer than before")
        store.reloadInBackground()
        XCTAssertEqual(store.notes.count, 1)
        try await settle()
        XCTAssertEqual(store.notes.count, 2)
        XCTAssertEqual(note("a.md", in: store)?.heading, "Alpha changed, and longer than before")
        try FileManager.default.removeItem(at: folder.appendingPathComponent("b.md"))
        store.reloadInBackground()
        try await settle()
        XCTAssertNil(note("b.md", in: store))
    }

    func testAnUnsavedEditWinsOverTheDiskCopyAndStillReachesDisk() async throws {
        try put("a.md", "# Alpha")
        let store = makeStore()
        store.update("a.md", text: "# Typed\n\nunsaved")
        try put("a.md", "# From disk")
        store.reloadInBackground()
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(note("a.md", in: store)?.heading, "Typed")
        try await Task.sleep(for: .milliseconds(800))
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("a.md"), encoding: .utf8), "# Typed\n\nunsaved")
        store.reloadInBackground()
        try await settle()
        XCTAssertEqual(note("a.md", in: store)?.heading, "Typed")
    }

    func testAnEditTypedWhileTheFolderIsReadIsKept() async throws {
        try put("a.md", "# Alpha")
        let store = makeStore()
        store.reloadInBackground()
        store.update("a.md", text: "# Typed during the read")
        try await settle()
        XCTAssertEqual(note("a.md", in: store)?.heading, "Typed during the read")
        store.flush()
    }

    func testNotesCreatedDeletedOrOpenedWhileTheFolderIsReadAreRespected() async throws {
        try put("a.md", "# Alpha")
        try put("b.md", "# Beta")
        let store = makeStore()
        store.reloadInBackground()
        let created = store.create(initialText: "# Created during the read")
        try await settle()
        XCTAssertNotNil(note(created.id, in: store))
        XCTAssertEqual(store.notes.count, 3)

        store.reloadInBackground()
        store.delete("b.md")
        try await settle()
        XCTAssertNil(note("b.md", in: store))

        store.reloadInBackground()
        store.open("a.md")
        try await settle()
        XCTAssertNotNil(note("a.md", in: store)?.text)
        store.reloadInBackground()
        try await settle()
        XCTAssertEqual(store.notes.filter { $0.text != nil }.map(\.id), ["a.md"])
    }

    func testRepeatedRequestsSettleOnOneList() async throws {
        try put("a.md", "# Alpha")
        let store = makeStore()
        try put("b.md", "# Beta")
        for _ in 0..<5 { store.reloadInBackground() }
        try await settle()
        XCTAssertEqual(store.notes.count, 2)
        XCTAssertNil(store.loadError)
    }
}
