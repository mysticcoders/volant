import CryptoKit
import VolantCore
import XCTest
@testable import Volant

/// In-memory preferences, so no test reads or writes another app's real settings.
private final class FakeAppPreferences: AppPreferencesAccessing {
    var values: [String: Any] = [:]
    var writes: [String] = []
    var refusesWrites = false
    var ignoresWrites = false

    func value(forKey key: String, domain: String) -> Any? { values[domain + "/" + key] }

    func setValue(_ value: Bool, forKey key: String, domain: String) -> Bool {
        writes.append("\(domain)/\(key)=\(value)")
        if refusesWrites { return false }
        if !ignoresWrites { values[domain + "/" + key] = value }
        return true
    }
}

/// The launcher's app setting rows and the service that flips them, against fake preferences.
@MainActor
final class LauncherAppSettingTests: XCTestCase {
    private var root: URL!
    private var dismissals = 0
    private let streamKey = "com.sandbar.dock/connectionEnabled"

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("app-settings-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        dismissals = 0
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private func model(_ preferences: FakeAppPreferences) -> LauncherModel {
        let clipboard = ClipboardStore(retention: 2, storageURL: root.appendingPathComponent("clips.sqlite"), encryptionKey: SymmetricKey(size: .bits256))
        let model = LauncherModel(index: AppIndex(entries: []), clipboard: clipboard,
                                  notes: NotesStore(directory: root.appendingPathComponent("Notes")), config: Preferences(),
                                  usage: UsageStore(url: root.appendingPathComponent("usage.sqlite"))) { _ in }
        model.dismiss = { [weak self] in self?.dismissals += 1 }
        model.appSettings = AppSettingToggleService(access: preferences)
        return model
    }

    func testRowShowsTheSavedStateAndHidesWhenNothingIsSaved() {
        let preferences = FakeAppPreferences()
        preferences.values[streamKey] = true
        let model = model(preferences)
        model.query = "stream"
        guard case .appSetting(.streamConnection, let on)? = model.rows.first(where: { $0.id == "app-setting:streamConnection" }) else { return XCTFail("no Stream row") }
        XCTAssertTrue(on)
        preferences.values[streamKey] = nil
        model.query = "stream connection"
        XCTAssertFalse(model.rows.contains { $0.id == "app-setting:streamConnection" }, "no row until Stream has saved the setting")
        preferences.values[streamKey] = 1
        model.query = "toggle stream"
        XCTAssertFalse(model.rows.contains { $0.id == "app-setting:streamConnection" }, "no row for a value that is not a boolean")
    }

    func testReturnFlipsTheSettingAndKeepsTheLauncherOpen() {
        let preferences = FakeAppPreferences()
        preferences.values[streamKey] = true
        let model = model(preferences)
        model.query = "stream"
        model.activate(rowID: "app-setting:streamConnection")
        XCTAssertEqual(preferences.writes, ["com.sandbar.dock/connectionEnabled=false"])
        XCTAssertEqual(dismissals, 0)
        guard case .appSetting(_, let on)? = model.selectedRow else { return XCTFail("selection moved") }
        XCTAssertFalse(on, "the row shows the new state")
        XCTAssertEqual(model.actionFeedback, AppSettingToggle.streamConnection.confirmation(on: false))
        model.activate(rowID: "app-setting:streamConnection")
        XCTAssertEqual(preferences.values[streamKey] as? Bool, true)
    }

    func testServiceNeverCreatesAKeyAndReportsIgnoredWrites() {
        let preferences = FakeAppPreferences()
        let service = AppSettingToggleService(access: preferences)
        XCTAssertEqual(service.toggle(.streamConnection), .failure(.notSaved))
        XCTAssertTrue(preferences.writes.isEmpty, "nothing is written for a key the app never saved")
        preferences.values[streamKey] = false
        preferences.ignoresWrites = true
        XCTAssertEqual(service.toggle(.streamConnection), .failure(.notApplied), "an ignored write is not reported as done")
        preferences.ignoresWrites = false
        preferences.refusesWrites = true
        XCTAssertEqual(service.toggle(.streamConnection), .failure(.notApplied))
        preferences.refusesWrites = false
        XCTAssertEqual(service.toggle(.streamConnection), .success(true))
    }

    func testFailureKeepsTheRowAndExplains() {
        let preferences = FakeAppPreferences()
        preferences.values[streamKey] = true
        preferences.refusesWrites = true
        let model = model(preferences)
        model.query = "stream"
        model.activate(rowID: "app-setting:streamConnection")
        XCTAssertEqual(model.selectedRow?.id, "app-setting:streamConnection")
        XCTAssertEqual(model.actionFeedback, AppSettingToggleFailure.notApplied.message(for: .streamConnection))
    }

    func testShortcutIsAGlobalBindingSavedLikeTheOthers() throws {
        let url = root.appendingPathComponent("config.json")
        try JSONEncoder().encode(Preferences()).write(to: url)
        XCTAssertEqual(GlobalShortcutStore.bindings(Preferences())["streamConnectionHotKey"], "")
        try GlobalShortcutStore.save(key: "streamConnectionHotKey", value: "control+option+s", expectedValue: "", at: url, available: { _ in true })
        let saved = try JSONDecoder().decode(Preferences.self, from: Data(contentsOf: url))
        XCTAssertEqual(saved.streamConnectionHotKey, "control+option+s")
        XCTAssertThrowsError(try GlobalShortcutStore.save(key: "focusHotKey", value: "control+option+s", expectedValue: "", at: url, available: { _ in true }),
                             "a combination already used by the Stream shortcut is refused")
    }
}
