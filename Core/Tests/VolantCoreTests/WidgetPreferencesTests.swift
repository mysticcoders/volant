import Foundation
import Testing
@testable import VolantCore

@Suite struct WidgetPreferencesTests {
    private func temporaryConfig(_ json: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("widgets-\(UUID().uuidString).json")
        try Data(json.utf8).write(to: url)
        return url
    }

    @Test func decodingDropsBadWidthsDuplicatesAndOverflow() throws {
        let json = #"{"widgets":{"placements":[{"id":"calendar","width":6},{"id":"weather","width":5},{"id":"calendar","width":3},{"id":"focus","width":3},{"id":"notes","width":4},{"id":"x","width":3}],"weatherPlace":"Lisbon"}}"#
        let widgets = try JSONDecoder().decode(Preferences.self, from: Data(json.utf8)).widgets
        #expect(widgets.placements == [WidgetPlacement(id: "calendar", width: .half), WidgetPlacement(id: "focus", width: .quarter),
                                       WidgetPlacement(id: "x", width: .quarter)])
        #expect(widgets.weatherPlace == "Lisbon")
    }

    @Test func introShowsOnlyBeforeAnyWidgetAndUntilDismissed() throws {
        #expect(WidgetPreferences().offersIntro)
        #expect(!WidgetPreferences(introDismissed: true).offersIntro)
        #expect(try #require(WidgetPreferences().adding(.notes)).offersIntro == false)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("widgets-\(UUID().uuidString).json")
        try Data("{}".utf8).write(to: url)
        try Preferences.updateWidgets(WidgetPreferences(introDismissed: true), expected: WidgetPreferences(), at: url)
        #expect(try JSONDecoder().decode(Preferences.self, from: Data(contentsOf: url)).widgets.introDismissed)
    }

    @Test func missingOrMalformedBlockMeansNoWidgets() throws {
        #expect(try JSONDecoder().decode(Preferences.self, from: Data("{}".utf8)).widgets == WidgetPreferences())
        #expect(try JSONDecoder().decode(Preferences.self, from: Data(#"{"widgets":7}"#.utf8)).widgets == WidgetPreferences())
    }

    @Test func addingUsesPreferredWidthThenWhatFitsAndRefusesDuplicates() throws {
        let one = try #require(WidgetPreferences().adding(.calendar))
        #expect(one.placements == [WidgetPlacement(id: "calendar", width: .half)])
        #expect(one.adding(.calendar) == nil)
        let full = try #require(one.adding(.weather)?.adding(.focus))
        #expect(full.adding(.notes) == nil)
        let tight = try #require(WidgetPreferences(placements: [WidgetPlacement(id: "calendar", width: .threeQuarters)]).adding(.notes))
        #expect(tight.placements.last == WidgetPlacement(id: "notes", width: .quarter))
    }

    @Test func movingAndResizingStayInsideTheRow() throws {
        let row = WidgetPreferences(placements: [WidgetPlacement(id: "calendar", width: .half), WidgetPlacement(id: "weather", width: .quarter),
                                                 WidgetPlacement(id: "focus", width: .quarter)])
        #expect(row.moving("weather", by: -1)?.placements.map(\.id) == ["weather", "calendar", "focus"])
        #expect(row.moving("calendar", by: -1) == nil)
        #expect(row.resizing("weather", to: .half) == nil)
        #expect(row.resizing("calendar", to: .quarter)?.placements.first?.width == .quarter)
        #expect(row.removing("weather").placements.map(\.id) == ["calendar", "focus"])
    }

    @Test func updateKeepsUnknownFieldsAndRefusesStaleSnapshots() throws {
        let url = try temporaryConfig(#"{"future":1,"widgets":{"later":"kept","placements":[{"id":"calendar","width":6,"calendars":["Work"]}]}}"#)
        let current = try JSONDecoder().decode(Preferences.self, from: Data(contentsOf: url)).widgets
        let next = try #require(current.adding(.weather))
        try Preferences.updateWidgets(next, expected: current, at: url)
        let object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        #expect(object["future"] as? Int == 1)
        let block = try #require(object["widgets"] as? [String: Any])
        #expect(block["later"] as? String == "kept")
        let placements = try #require(block["placements"] as? [[String: Any]])
        #expect(placements.first?["calendars"] as? [String] == ["Work"])
        #expect(placements.map { $0["id"] as? String } == ["calendar", "weather"])
        #expect(throws: CocoaError.self) { try Preferences.updateWidgets(current, expected: current, at: url) }
    }

    @Test func updateRefusesAConfigItCannotReadRatherThanStartingOver() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("widgets-dir-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(throws: (any Error).self) { try Preferences.updateWidgets(WidgetPreferences(introDismissed: true), expected: WidgetPreferences(), at: folder) }
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("widgets-missing-\(UUID().uuidString).json")
        try Preferences.updateWidgets(WidgetPreferences(introDismissed: true), expected: WidgetPreferences(), at: missing)
        #expect(try JSONDecoder().decode(Preferences.self, from: Data(contentsOf: missing)).widgets.introDismissed)
    }
}
