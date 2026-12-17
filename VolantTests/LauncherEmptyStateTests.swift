import CryptoKit
import VolantCore
import XCTest
@testable import Volant

/// The empty launcher invites typing: suggestions first, then at most four built-in commands not used
/// yet, and every other command only once typed. A search that matches nothing offers somewhere to
/// take the text instead of a bare "No results". Usage is a temporary store, never the owner's.
@MainActor
final class LauncherEmptyStateTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("empty-state-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    /// A launcher with no apps, no secondary sources and a fresh usage store.
    private func model(usage: UsageStore? = nil) -> LauncherModel {
        let model = LauncherModel(index: AppIndex(entries: []), clipboard: ClipboardStore(retention: 0, storageURL: root.appendingPathComponent("clips.sqlite"), encryptionKey: SymmetricKey(size: .bits256)),
                                  notes: NotesStore(directory: root.appendingPathComponent("Notes")), config: Preferences(),
                                  usage: usage ?? UsageStore(url: root.appendingPathComponent("usage.sqlite"))) { _ in }
        model.searchesSecondarySources = false
        model.appleShortcuts.loadOverride = { $0([], nil) }
        return model
    }

    func testEmptyLauncherOffersAFewUntriedCommandsInsteadOfEveryCommand() {
        let model = model()
        model.query = "x"
        model.query = ""
        let tryRows = model.sections.first { $0.title == LauncherModel.tryTitle }?.rows ?? []
        XCTAssertEqual(tryRows.map(\.id), LauncherModel.tryOrder.prefix(LauncherModel.tryLimit).map { "core:" + $0.rawValue })
        XCTAssertFalse(model.rows.contains { $0.id == "command:settings" || $0.id == "command:reload" }, "Settings and Reload appear once typed")
        XCTAssertLessThanOrEqual(model.rows.count, LauncherModel.tryLimit, "No apps or history yet, so only the Try rows")
    }

    func testUsedCommandsMoveFromTryToSuggestions() {
        let usage = UsageStore(url: root.appendingPathComponent("usage.sqlite"))
        usage.record(key: "core:files", query: "files")
        let model = model(usage: usage)
        model.query = "x"
        model.query = ""
        let suggestions = model.sections.first { $0.title == String(localized: "Suggestions", comment: "Launcher section title for suggested apps") }?.rows ?? []
        let tryRows = model.sections.first { $0.title == LauncherModel.tryTitle }?.rows ?? []
        XCTAssertEqual(suggestions.map(\.id), ["core:files"])
        XCTAssertFalse(tryRows.contains { $0.id == "core:files" })
        XCTAssertEqual(tryRows.count, LauncherModel.tryLimit, "The next untried command takes its place")
    }

    func testANoMatchSearchOffersWhereToTakeTheText() {
        let model = model()
        model.query = "zzqxv"
        XCTAssertEqual(model.sections.map(\.title), [LauncherModel.fallbackTitle])
        let ids = model.rows.map(\.id)
        XCTAssertEqual(ids.first, "fallback:notes", "The first row is selected, as for any new query")
        XCTAssertTrue(ids.contains("fallback:clipboard") && ids.contains("fallback:define"))
        XCTAssertEqual(model.selectedRow?.primaryAction, String(localized: "Search", comment: "Footer label for Return on a row that searches notes or clipboard history for the typed text"))
    }

    func testDefineIsOfferedOnlyForOneWord() {
        XCTAssertTrue(FallbackSearch.choices(for: "zzqxv", aiChat: false).contains(.define))
        XCTAssertFalse(FallbackSearch.choices(for: "two words", aiChat: false).contains(.define))
        XCTAssertFalse(FallbackSearch.choices(for: "1234567", aiChat: false).contains(.define))
        XCTAssertEqual(FallbackSearch.choices(for: "two words", aiChat: true), [.notes, .clipboard, .aiChat])
    }

    func testFallbacksCarryTheTypedText() {
        let model = model()
        model.query = "zzqxv"
        model.activate(rowID: "fallback:define")
        XCTAssertEqual(model.query, "define zzqxv")
        model.query = "zzqxv"
        model.activate(rowID: "fallback:clipboard")
        XCTAssertEqual(model.searchScope, .clipboard)
        XCTAssertEqual(model.query, "zzqxv")
    }

    func testAMatchingSearchOffersNoFallbacks() {
        let model = model()
        model.query = "caffeinate"
        XCTAssertFalse(model.rows.contains { $0.id.hasPrefix("fallback:") })
    }
}
