import Foundation
import XCTest
@testable import VolantCore

/// The fixed list of other apps' settings the launcher may flip, and how a saved value is read.
final class AppSettingToggleTests: XCTestCase {
    func testStreamConnectionNamesOneBooleanKeyInStreamsDomain() {
        XCTAssertEqual(AppSettingToggle.streamConnection.domain, "com.sandbar.dock")
        XCTAssertEqual(AppSettingToggle.streamConnection.key, "connectionEnabled")
        XCTAssertEqual(AppSettingToggle.forHotKey(configurationKey: "streamConnectionHotKey"), .streamConnection)
        XCTAssertNil(AppSettingToggle.forHotKey(configurationKey: "focusHotKey"))
    }

    func testOnlySavedBooleansAreRead() {
        let toggle = AppSettingToggle.streamConnection
        XCTAssertEqual(toggle.state(fromStoredValue: kCFBooleanTrue), true)
        XCTAssertEqual(toggle.state(fromStoredValue: kCFBooleanFalse), false)
        XCTAssertEqual(toggle.state(fromStoredValue: true), true, "a Swift Bool bridges to CFBoolean")
        XCTAssertNil(toggle.state(fromStoredValue: nil), "a key the app never saved is unknown")
        XCTAssertNil(toggle.state(fromStoredValue: NSNumber(value: 1)), "an integer is not a boolean")
        XCTAssertNil(toggle.state(fromStoredValue: 0))
        XCTAssertNil(toggle.state(fromStoredValue: "true"))
    }

    func testSearchMatchesFromThreeCharacters() {
        XCTAssertEqual(AppSettingToggle.search("stream"), [.streamConnection])
        XCTAssertEqual(AppSettingToggle.search("Stream off"), [.streamConnection])
        XCTAssertEqual(AppSettingToggle.search("toggle stream"), [.streamConnection])
        XCTAssertEqual(AppSettingToggle.search("sandbar"), [.streamConnection])
        XCTAssertTrue(AppSettingToggle.search("st").isEmpty)
        XCTAssertTrue(AppSettingToggle.search("dark mode").isEmpty)
    }

    func testShortcutDefaultsToUnsetAndDecodesFromConfiguration() throws {
        XCTAssertEqual(Preferences().streamConnectionHotKey, "")
        let decoded = try JSONDecoder().decode(Preferences.self, from: Data(#"{"streamConnectionHotKey": "ctrl+option+s"}"#.utf8))
        XCTAssertEqual(decoded.streamConnectionHotKey, "ctrl+option+s")
        XCTAssertFalse(SettingsSync.keys.contains("streamConnectionHotKey"), "app shortcuts stay on this Mac")
    }
}
