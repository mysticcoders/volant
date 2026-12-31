import CryptoKit
import VolantCore
import XCTest
@testable import Volant

/// The compact launcher (`appearance.compact`): when it collapses to the search field and widget row,
/// how ↓ and ↑ move into and out of the row, that Return does nothing while collapsed, and how the
/// setting reads from config.json. Every store is temporary and fictional; the panel's resizing is
/// covered by the launcher fixture.
@MainActor
final class LauncherCompactTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("compact-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private func model(compact: Bool, introDismissed: Bool = true) -> LauncherModel {
        var config = Preferences()
        config.appearance.compact = compact
        config.widgets.introDismissed = introDismissed
        let model = LauncherModel(index: AppIndex(entries: []),
                                  clipboard: ClipboardStore(retention: 10, storageURL: root.appendingPathComponent("clips-\(UUID().uuidString).sqlite"),
                                                            encryptionKey: SymmetricKey(size: .bits256)),
                                  notes: NotesStore(directory: root.appendingPathComponent("Notes")), config: config,
                                  usage: UsageStore(url: root.appendingPathComponent("usage-\(UUID().uuidString).sqlite")),
                                  focus: FocusController(stateURL: root.appendingPathComponent("focus-\(UUID().uuidString).json"),
                                                         defaults: UserDefaults(suiteName: "compact-\(UUID().uuidString)")!,
                                                         hide: { _ in false }, frontmost: { nil }, automaticTimer: false, restore: false, browserQueue: nil),
                                  breaks: BreakController(stateURL: root.appendingPathComponent("breaks-\(UUID().uuidString).json"), idleSeconds: { 0 },
                                                          inCall: { false }, microphoneApps: { [] }, automaticTimer: false, restore: false)) { _ in }
        model.searchesSecondarySources = false
        model.widgetCards = [WidgetCard(id: "notes", title: "Recent Notes", symbol: "note.text", width: .half,
                                        content: .list([WidgetListItem(id: "n1", title: "Trip checklist"), WidgetListItem(id: "n2", title: "Standup")]))]
        return model
    }

    func testDownLeavesGetStartedWithWidgetsForTheFirstResult() {
        let model = model(compact: false, introDismissed: false)
        model.widgetCards = []
        model.reset()
        XCTAssertTrue(model.selectWidgetRow())
        XCTAssertEqual(model.selectedWidgetID, LauncherModel.widgetIntroID)
        XCTAssertFalse(model.moveWidgetItem(-1), "↑ has nowhere to go")
        XCTAssertTrue(model.moveWidgetItem(1))
        XCTAssertNil(model.selectedWidgetID)
        XCTAssertEqual(model.selection, 0)
        XCTAssertNotNil(model.selectedRow)
        XCTAssertEqual(model.rowState.selectedID, model.selectedRow?.id, "the first result is highlighted")
        XCTAssertFalse(model.moveWidgetItem(1), "the next ↓ moves through the results")
        XCTAssertTrue(model.selectWidgetRow(), "↑ from the first result goes back")
    }

    func testCollapsesOnlyWhileCompactAndNothingIsTypedOrOpen() {
        let expanded = model(compact: false)
        XCTAssertFalse(expanded.isCollapsed, "the default launcher never collapses")
        let compact = model(compact: true)
        XCTAssertTrue(compact.isCollapsed)
        compact.query = "s"
        XCTAssertFalse(compact.isCollapsed, "the first character brings the results back")
        compact.query = ""
        XCTAssertTrue(compact.isCollapsed)
        compact.openWidgetGallery()
        XCTAssertFalse(compact.isCollapsed, "the gallery needs the full launcher")
        compact.closeWidgetGallery()
        compact.showingAppMenu = true
        XCTAssertFalse(compact.isCollapsed, "menus need room to open")
        compact.showingAppMenu = false
        compact.selectedWidgetID = "notes"
        compact.widgetActionsOpen = true
        XCTAssertFalse(compact.isCollapsed)
    }

    func testDownEntersTheRowAndUpFromTheWholeCardLeavesIt() {
        let compact = model(compact: true)
        compact.selection = 3
        XCTAssertTrue(compact.selectWidgetRow(), "while collapsed the hidden results' selection doesn't matter")
        XCTAssertEqual(compact.selectedWidgetID, "notes")
        XCTAssertTrue(compact.moveWidgetItem(1))
        XCTAssertEqual(compact.selectedWidgetItemID, "n1")
        XCTAssertFalse(compact.leaveCollapsedWidgetRow(), "a highlighted row goes back to the whole card first")
        _ = compact.moveWidgetItem(-1)
        XCTAssertNil(compact.selectedWidgetItemID)
        XCTAssertTrue(compact.leaveCollapsedWidgetRow())
        XCTAssertNil(compact.selectedWidgetID, "back to the search field")

        let expanded = model(compact: false)
        expanded.selectedWidgetID = "notes"
        XCTAssertFalse(expanded.leaveCollapsedWidgetRow(), "the full launcher keeps ↑ on the card")
    }

    func testSettingReadsAndWritesWithAppearance() throws {
        let missing = try JSONDecoder().decode(Appearance.self, from: Data(#"{"theme":"dark"}"#.utf8))
        XCTAssertFalse(missing.compact)
        let on = try JSONDecoder().decode(Appearance.self, from: Data(#"{"compact":true}"#.utf8))
        XCTAssertTrue(on.compact)
        let malformed = try JSONDecoder().decode(Appearance.self, from: Data(#"{"compact":"yes","theme":"light"}"#.utf8))
        XCTAssertFalse(malformed.compact, "a malformed value falls back on its own")
        XCTAssertEqual(malformed.theme, .light)
        let encoded = String(decoding: try JSONEncoder().encode(Appearance(compact: true)), as: UTF8.self)
        XCTAssertTrue(encoded.contains(#""compact":true"#))
    }
}
