import XCTest

@testable import VolantCore

/// The `local-time` permission, the `localTime` request field, row progress and the stats widget
/// template: what an offline extension like Year Progress needs to tell the owner's day from UTC's.
final class ExtensionLocalTimeTests: XCTestCase {
    private func manifest(output: String? = "items", permissions: [String]? = nil) -> ExtensionManifest {
        var manifest = ExtensionManifest(id: "community.fictional.progress", name: "Fictional Progress", version: "1", module: "progress.wasm",
                                         capabilities: [], sha256: String(repeating: "a", count: 64), output: output)
        manifest.permissions = permissions
        return manifest
    }

    func testOffsetAndFirstWeekdayFollowTheZoneAndCalendarAtThatInstant() throws {
        let pacific = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var monday = Calendar(identifier: .gregorian); monday.firstWeekday = 2
        let winter = Date(timeIntervalSince1970: 1_796_000_000), summer = Date(timeIntervalSince1970: 1_784_000_000)
        XCTAssertEqual(ExtensionLocalTime.current(at: winter, timeZone: pacific, calendar: monday), ExtensionLocalTime(utcOffset: -28_800, firstWeekday: 2))
        XCTAssertEqual(ExtensionLocalTime.current(at: summer, timeZone: pacific, calendar: monday).utcOffset, -25_200, "Daylight saving moves the offset")
        let kolkata = try XCTUnwrap(TimeZone(identifier: "Asia/Kolkata"))
        XCTAssertEqual(ExtensionLocalTime.current(at: winter, timeZone: kolkata, calendar: Calendar(identifier: .gregorian)).utcOffset, 19_800)
    }

    func testPermissionIsKnownAndNeedsJSONRequests() {
        XCTAssertNoThrow(try manifest(permissions: ["local-time"]).validate())
        XCTAssertTrue(manifest(permissions: ["local-time"]).wantsLocalTime)
        XCTAssertFalse(manifest().wantsLocalTime)
        var json = manifest(output: nil, permissions: ["local-time"]); json.input = "json"
        XCTAssertNoThrow(try json.validate(), "A JSON text extension may ask for it too")
        XCTAssertThrowsError(try manifest(output: nil, permissions: ["local-time"]).validate(), "A plain text extension gets no request to carry it")
    }

    func testAddingThePermissionInAnUpdateNeedsApprovalAgain() {
        XCTAssertFalse(manifest(permissions: ["local-time"]).requestsNoMoreThan(manifest()))
        XCTAssertTrue(manifest().requestsNoMoreThan(manifest(permissions: ["local-time"])))
    }

    func testRequestCarriesLocalTimeOnlyWhenGiven() throws {
        let now = Date(timeIntervalSince1970: 0)
        let with = try ExtensionNetwork.request(phase: "plan", query: "", now: now, units: "metric",
                                                localTime: ExtensionLocalTime(utcOffset: -28_800, firstWeekday: 1))
        XCTAssertTrue(with.contains(#""localTime":{"firstWeekday":1,"utcOffset":-28800}"#), with)
        XCTAssertFalse(try ExtensionNetwork.request(phase: "plan", query: "", now: now, units: "metric").contains("localTime"))
        XCTAssertFalse(with.contains("America"), "Never the zone's name")
    }

    func testProgressIsClampedAndUnknownValuesDropped() throws {
        func progress(_ value: Double?) -> Double? { ExtensionItem(title: "Year", progress: value).sanitized()?.progress }
        XCTAssertEqual(progress(0.42), 0.42)
        XCTAssertEqual(progress(1.7), 1)
        XCTAssertEqual(progress(-3), 0)
        XCTAssertNil(progress(.nan))
        XCTAssertNil(progress(.infinity))
        XCTAssertNil(progress(nil))
        let reply = try ExtensionNetwork.reply(from: #"{"items":[{"title":"2026","progress":0.958}]}"#, for: manifest())
        XCTAssertEqual(reply.items?.first?.progress, 0.958)
    }

    func testWidgetTemplateIsListOrStats() {
        var stats = manifest(); stats.widgets = [ExtensionWidget(name: "year", title: "Year Progress", template: "stats")]
        XCTAssertNoThrow(try stats.validate())
        XCTAssertTrue(stats.declaredWidgets[0].drawsStats)
        var list = manifest(); list.widgets = [ExtensionWidget(name: "year", title: "Year Progress", template: "list")]
        XCTAssertNoThrow(try list.validate())
        XCTAssertFalse(list.declaredWidgets[0].drawsStats)
        var chart = manifest(); chart.widgets = [ExtensionWidget(name: "year", title: "Year Progress", template: "chart")]
        XCTAssertThrowsError(try chart.validate())
    }
}
