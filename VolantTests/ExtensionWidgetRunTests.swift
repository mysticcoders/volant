import VolantCore
import XCTest
@testable import Volant

/// Extension widgets: which extensions offer them and whether they can run, a widget refresh going
/// through the same plan, fetch and render steps as a launcher run without taking its run slot, and the
/// card the rows become. The module and fetch helper are fakes; every file is temporary and fictional.
@MainActor
final class ExtensionWidgetRunTests: XCTestCase {
    private var root: URL!
    private var config: URL { root.appendingPathComponent("config.json") }
    private var folder: URL { root.appendingPathComponent("status", isDirectory: true) }
    private let host = "status.example.com"

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("extension-widgets-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"extensions":{},"communityExtensionsAllowed":true}"#.utf8).write(to: config)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private func manager(enabled: Bool = true, approveHosts: Bool = true) throws -> (ExtensionManager, InstalledExtension) {
        let module = Data([0, 97, 115, 109, 1, 0, 0, 0, 5, 4, 1, 1, 1, 1])
        try module.write(to: folder.appendingPathComponent("status.wasm"))
        let manifest = ExtensionManifest(id: "community.fictional.status", name: "Fictional Status", version: "1", module: "status.wasm",
                                         capabilities: [], timeoutSeconds: 2, sha256: Integrity.sha256(module), hosts: [host], output: "items",
                                         widgets: [ExtensionWidget(name: "services", title: "Service Status", color: "green")])
        try JSONEncoder().encode(manifest).write(to: folder.appendingPathComponent("manifest.json"))
        let manager = ExtensionManager(configURL: config, roots: [folder], dataDirectory: root.appendingPathComponent("ExtensionData"))
        manager.reload()
        let ext = try XCTUnwrap(manager.extensions.first)
        if enabled { try manager.setEnabled(ext, true) }
        if approveHosts { try ExtensionHostApprovals.approve([host], at: config) }
        return (manager, ext)
    }

    func testWidgetSourcesListDeclaredWidgetsAndReadinessFollowsApprovals() throws {
        let (manager, ext) = try manager(enabled: false, approveHosts: false)
        XCTAssertEqual(manager.widgetSources().map(\.widget.name), ["services"])
        XCTAssertFalse(manager.widgetReady(ext), "off")
        try manager.setEnabled(ext, true)
        try ExtensionHostApprovals.approve([host], at: config)
        XCTAssertTrue(manager.widgetReady(ext))
        try ExtensionHostApprovals.remove(host, at: config)
        XCTAssertFalse(manager.widgetReady(ext), "a host the owner took back stops the widget")
        try ExtensionHostApprovals.approve([host], at: config)
        manager.reload()
        let enabled = try XCTUnwrap(manager.extensions.first)
        try manager.setEnabled(enabled, false)
        var ran = false
        XCTAssertFalse(manager.runWidget(enabled, query: "") { _ in ran = true })
        XCTAssertFalse(ran, "a widget of an extension that's off never runs")
    }

    func testAWidgetRefreshPlansFetchesAndRendersWithoutTakingTheLaunchersRun() throws {
        let (manager, ext) = try manager()
        var phases: [String] = []
        manager.invokeOverride = { _, input, completion in
            let phase = (try? JSONSerialization.jsonObject(with: Data(input.utf8)) as? [String: Any])?["phase"] as? String ?? ""
            phases.append(phase)
            completion(.success(phase == "plan" ? #"{"fetch":["https://status.example.com/api.json"]}"#
                                                : #"{"items":[{"title":"API","subtitle":"All Systems Operational","url":"https://status.example.com","tone":"positive"}]}"#))
        }
        var fetched: [String] = []
        var items: [ExtensionItem]?
        XCTAssertTrue(manager.runWidget(ext, query: "", fetch: { requests, _, done in
            fetched = requests.map(\.url.absoluteString)
            done(requests.map { ExtensionNetwork.Response(url: $0.url.absoluteString, status: 200, body: "{}") })
        }) { result in items = try? result.get() })
        XCTAssertEqual(phases, ["plan", "render"])
        XCTAssertEqual(fetched, ["https://status.example.com/api.json"])
        XCTAssertEqual(items?.first?.tone, "positive")
        var launcherResult: Result<[ExtensionItem], Error>?
        manager.runItems(ext, query: "", fetch: { requests, _, done in done(requests.map { ExtensionNetwork.Response(url: $0.url.absoluteString, status: 200, body: "{}") }) }) {
            launcherResult = $0
        }
        XCTAssertNotNil(try? launcherResult?.get(), "the launcher's run is unaffected by a widget refresh")
    }

    func testRowsBecomeAListCardWithToneDotsAndLinks() {
        let state = WidgetExtensionState(extensionID: "community.fictional.status", extensionName: "Fictional Status",
                                         widget: ExtensionWidget(name: "services", title: "Service Status", color: "green"), ready: true,
                                         items: [ExtensionItem(title: "API", subtitle: "Operational", url: "https://status.example.com", tone: "positive"),
                                                 ExtensionItem(title: "Search", subtitle: "Degraded", url: "https://status.example.com/search",
                                                               badges: [ExtensionItemBadge(text: "1 incident")], tone: "warning")],
                                         failure: nil)
        let built = WidgetCards.extensionWidget(state, placementID: "extension:community.fictional.status/services", width: .half)
        XCTAssertEqual(built.card.color, .green)
        XCTAssertEqual(built.card.visibleListItems.map(\.color), [.green, .orange])
        XCTAssertEqual(built.card.visibleListItems[1].accessory, "1 incident")
        XCTAssertEqual(built.items[built.card.visibleListItems[0].id], .openURL(URL(string: "https://status.example.com")!))
        XCTAssertEqual(built.primary, .openExtension(id: "community.fictional.status", query: ""))

        var notReady = state; notReady.ready = false
        XCTAssertEqual(WidgetCards.extensionWidget(notReady, placementID: "x", width: .half).primary, .openExtensionSettings)
        var loading = state; loading.items = nil
        XCTAssertTrue(WidgetCards.extensionWidget(loading, placementID: "x", width: .half).card.isLoading)
        var failed = loading; failed.failure = "The site didn't answer."
        guard case .status = WidgetCards.extensionWidget(failed, placementID: "x", width: .half).card.content else { return XCTFail("expected a status") }
        guard case .status = WidgetCards.extensionWidget(nil, placementID: "x", width: .half).card.content else { return XCTFail("expected not installed") }
    }

    func testAStatsWidgetDrawsRowsAsFiguresWithRings() {
        let state = WidgetExtensionState(extensionID: "community.fictional.progress", extensionName: "Fictional Progress",
                                         widget: ExtensionWidget(name: "year", title: "Year Progress", color: "teal", template: "stats"), ready: true,
                                         items: [ExtensionItem(title: "2026", badges: [ExtensionItemBadge(text: "96%")], progress: 0.958),
                                                 ExtensionItem(title: "December", progress: 0.452),
                                                 ExtensionItem(title: "Days left", subtitle: "17"),
                                                 ExtensionItem(title: "Nothing to show as a figure")],
                                         failure: nil)
        let built = WidgetCards.extensionWidget(state, placementID: "extension:community.fictional.progress/year", width: .full)
        guard case .stats(let stats) = built.card.content else { return XCTFail("expected figures") }
        XCTAssertEqual(stats.map(\.title), ["2026", "December", "Days left"])
        XCTAssertEqual(stats.map(\.value), ["96%", 0.452.formatted(.percent.precision(.fractionLength(0))), "17"])
        XCTAssertEqual(stats.map(\.fraction), [0.958, 0.452, nil])
        XCTAssertEqual(built.card.color, .teal)
        XCTAssertTrue(built.items.isEmpty, "figures don't open rows; Return enters the extension")
        XCTAssertEqual(built.primary, .openExtension(id: "community.fictional.progress", query: ""))
    }

    func testABoxesWidgetDrawsOnlyRowsWithBoxesAsGrids() {
        let year = ProgressBoxes(total: 365, filled: 348, rows: 7, leading: 4)
        let state = WidgetExtensionState(extensionID: "community.fictional.progress", extensionName: "Fictional Progress",
                                         widget: ExtensionWidget(name: "boxes", title: "Year in Boxes", template: "boxes"), ready: true,
                                         items: [ExtensionItem(title: "2026", badges: [ExtensionItemBadge(text: "95%")], progress: 0.95, boxes: year),
                                                 ExtensionItem(title: "Ring only", progress: 0.5)],
                                         failure: nil)
        let built = WidgetCards.extensionWidget(state, placementID: "extension:community.fictional.progress/boxes", width: .half)
        guard case .stats(let figures) = built.card.content else { return XCTFail("expected figures") }
        XCTAssertEqual(figures.map(\.title), ["2026"])
        XCTAssertEqual(figures.first?.boxes, year)
        var rings = state; rings.widget.template = "stats"
        guard case .stats(let ringFigures) = WidgetCards.extensionWidget(rings, placementID: "x", width: .half).card.content else { return XCTFail("expected figures") }
        XCTAssertEqual(ringFigures.map(\.boxes), [nil, nil], "a stats widget keeps rings")
    }

    func testOnlyAnExtensionThatDeclaresLocalTimeReceivesIt() throws {
        let module = Data([0, 97, 115, 109, 1, 0, 0, 0, 5, 4, 1, 1, 1, 1])
        let progress = root.appendingPathComponent("progress", isDirectory: true)
        try FileManager.default.createDirectory(at: progress, withIntermediateDirectories: true)
        try module.write(to: progress.appendingPathComponent("progress.wasm"))
        var manifest = ExtensionManifest(id: "community.fictional.progress", name: "Fictional Progress", version: "1", module: "progress.wasm",
                                         capabilities: [], timeoutSeconds: 2, sha256: Integrity.sha256(module), output: "items")
        func requests(permissions: [String]?) throws -> [String] {
            manifest.permissions = permissions
            try JSONEncoder().encode(manifest).write(to: progress.appendingPathComponent("manifest.json"))
            let manager = ExtensionManager(configURL: config, roots: [progress], dataDirectory: root.appendingPathComponent("ExtensionData"))
            manager.reload()
            try manager.setEnabled(try XCTUnwrap(manager.extensions.first), true)
            var sent: [String] = []
            manager.invokeOverride = { _, input, completion in sent.append(input); completion(.success(#"{"items":[{"title":"2026","progress":0.5}]}"#)) }
            XCTAssertTrue(manager.runWidget(try XCTUnwrap(manager.extensions.first), query: "", fetch: { _, _, _ in XCTFail("No hosts, no fetch") }) { _ in })
            return sent
        }
        let expected = ExtensionLocalTime.current(at: Date())
        let declared = try XCTUnwrap(try requests(permissions: ["local-time"]).first)
        XCTAssertTrue(declared.contains(#""localTime":{"firstWeekday":\#(expected.firstWeekday),"utcOffset":\#(expected.utcOffset)}"#), declared)
        XCTAssertFalse(try XCTUnwrap(try requests(permissions: nil).first).contains("localTime"))
    }

    func testTheControllerRefreshesOnlyWhenShownAndNotBeforeTheInterval() {
        var clock = Date(timeIntervalSince1970: 1_800_000_000)
        var runs = 0
        let source = WidgetExtensionSource(placementID: "extension:community.fictional.status/services", extensionID: "community.fictional.status",
                                           extensionName: "Fictional Status", widget: ExtensionWidget(name: "services", title: "Service Status"), ready: true)
        let controller = WidgetController(
            focus: FocusController(stateURL: root.appendingPathComponent("focus.json"), defaults: UserDefaults(suiteName: "ext-widgets-\(UUID().uuidString)")!,
                                   hide: { _ in false }, frontmost: { nil }, automaticTimer: false, restore: false, browserQueue: nil),
            breaks: BreakController(stateURL: root.appendingPathComponent("breaks.json"), idleSeconds: { 0 }, inCall: { false }, microphoneApps: { [] },
                                    automaticTimer: false, restore: false),
            notes: NotesStore(directory: root.appendingPathComponent("Notes")), extensionSources: { [source] },
            runExtension: { _, done in runs += 1; done(.success([ExtensionItem(title: "API", tone: "positive")])); return true },
            calendarStatus: { .denied }, loadEvents: { $0([]) }, requestCalendar: { $0(false) }, locationStatus: { .denied }, now: { clock })
        var cards: [[WidgetCard]] = []
        controller.onChange = { cards.append($0) }
        controller.update(WidgetPreferences(placements: [WidgetPlacement(id: source.placementID, width: .third)]))
        XCTAssertEqual(runs, 0, "nothing runs while the launcher is hidden")
        controller.start()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        XCTAssertEqual(runs, 1)
        XCTAssertEqual(cards.last?.first?.visibleListItems.first?.title, "API")
        controller.stop(); controller.start()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        XCTAssertEqual(runs, 1, "a second summon inside the interval reuses the rows")
        clock = clock.addingTimeInterval(TimeInterval(ExtensionWidget.defaultIntervalMinutes * 60))
        controller.stop(); controller.start()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        XCTAssertEqual(runs, 2)
    }
}
