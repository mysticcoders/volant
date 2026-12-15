import CoreLocation
import CryptoKit
import EventKit
import VolantCore
import XCTest
@testable import Volant

/// The launcher's built-in widgets: the cards each state builds, the controller that keeps them current
/// only while the launcher is shown, and the launcher's widget keys. The calendar, location and forecasts
/// are fakes, Focus never hides an app, and every note is fictional, so no test reads the owner's data.
@MainActor
final class WidgetControllerTests: XCTestCase {
    private var root: URL!
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("widgets-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private func focusController() -> FocusController {
        FocusController(stateURL: root.appendingPathComponent("focus-\(UUID().uuidString).json"),
                        defaults: UserDefaults(suiteName: "widgets-\(UUID().uuidString)")!, clock: { [now] in now },
                        hide: { _ in false }, frontmost: { nil }, automaticTimer: false, restore: false, browserQueue: nil)
    }

    private func breakController(_ preferences: BreakPreferences = BreakPreferences()) -> BreakController {
        BreakController(preferences: preferences, stateURL: root.appendingPathComponent("breaks-\(UUID().uuidString).json"), clock: { [now] in now },
                        idleSeconds: { 0 }, inCall: { false }, microphoneApps: { [] }, automaticTimer: false, restore: false)
    }

    private func event(_ id: String, _ title: String, startsIn minutes: Double, length: Double = 30, join: Bool = false) -> EventEntry {
        let start = now.addingTimeInterval(minutes * 60)
        return EventEntry(id: id, title: title, start: start, end: start.addingTimeInterval(length * 60), isAllDay: false,
                          joinURL: join ? URL(string: "https://meet.example.com/fixture") : nil, calendar: "Fixture")
    }

    func testCalendarCardListsTodaysRemainingMeetingsWithHowSoon() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let events = [event("past", "Over already", startsIn: -90), event("now", "Design review", startsIn: -5, join: true),
                      event("soon", "Lunch", startsIn: 20), event("later", "Planning", startsIn: 120)]
        let built = WidgetCards.calendar(.events(events), width: .half, now: now, calendar: calendar)
        guard case .list(let items) = built.card.content else { return XCTFail("expected a list") }
        XCTAssertEqual(items.map { $0.id.components(separatedBy: "@")[0] }, ["now", "soon", "later"])
        XCTAssertEqual(items[0].accessory, WidgetCards.soon(events[1], now: now))
        XCTAssertEqual(items[0].symbol, "video")
        XCTAssertNotNil(items[1].accessory)
        XCTAssertNil(items[2].accessory)
        XCTAssertEqual(built.items[items[1].id], .openEvent(events[2]))
        XCTAssertEqual(built.primary, .openCalendar)
    }

    func testCalendarCardAsksOrExplainsInsteadOfReading() {
        XCTAssertEqual(WidgetCards.calendar(.notDetermined, width: .half, now: now).primary, .requestCalendarAccess)
        XCTAssertEqual(WidgetCards.calendar(.denied, width: .half, now: now).primary, .openCalendarPrivacy)
        XCTAssertTrue(WidgetCards.calendar(.loading, width: .half, now: now).card.isLoading)
        XCTAssertNil(WidgetCards.calendarState(.fullAccess))
        XCTAssertEqual(WidgetCards.calendarState(.denied), .denied)
    }

    func testEmptyCalendarNamesTomorrowsFirstMeeting() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let tomorrow = calendar.startOfDay(for: now).addingTimeInterval(86_400 + 9 * 3600)
        let entry = EventEntry(id: "t", title: "Standup", start: tomorrow, end: tomorrow.addingTimeInterval(900), isAllDay: false, joinURL: nil, calendar: "Fixture")
        let card = WidgetCards.calendar(.events([entry]), width: .half, now: now, calendar: calendar).card
        XCTAssertTrue(card.isEmpty)
        XCTAssertNotNil(card.emptyTitle)
        XCTAssertTrue(card.emptySubtitle?.contains("Standup") == true)
    }

    func testFocusCardShowsTheSessionThenBreaksThenNothing() {
        let focus = focusController()
        let breaks = breakController(BreakPreferences(enabled: true, mode: .clockTime, intervalMinutes: 45))
        let idle = WidgetCards.focus(session: nil, schedule: breaks.schedule, breaks: breaks.preferences, width: .quarter, now: now)
        guard case .timer(let next) = idle.card.content else { return XCTFail("expected the next break") }
        XCTAssertEqual(next.endsAt, now.addingTimeInterval(45 * 60))
        XCTAssertEqual(idle.primary, .query("breaks"))

        focus.start(FocusSetup(goal: "Write the brief", minutes: 25))
        let running = WidgetCards.focus(session: focus.session, schedule: breaks.schedule, breaks: breaks.preferences, width: .quarter, now: now.addingTimeInterval(60))
        guard case .timer(let timer) = running.card.content else { return XCTFail("expected a Focus timer") }
        XCTAssertEqual(timer.title, "Write the brief")
        XCTAssertEqual(timer.seconds(at: now.addingTimeInterval(60)), 24 * 60, accuracy: 0.5)
        XCTAssertEqual(running.primary, .query("focus"))

        let nothing = WidgetCards.focus(session: nil, schedule: BreakSchedule(at: now), breaks: BreakPreferences(), width: .quarter, now: now)
        guard case .status = nothing.card.content else { return XCTFail("expected a status") }
    }

    func testNotesCardListsNewestFirstAndOpensByIdentity() {
        let notes = [Note(id: "a", url: root.appendingPathComponent("a.md"), text: "# Older", modified: now.addingTimeInterval(-3600)),
                     Note(id: "b", url: root.appendingPathComponent("b.md"), text: "# Newer", modified: now.addingTimeInterval(-60))]
        let built = WidgetCards.notes(notes, width: .third)
        XCTAssertEqual(built.card.visibleListItems.map(\.title), ["Newer", "Older"])
        XCTAssertEqual(built.items["a"], .openNote("a"))
    }

    func testControllerBuildsOnlyWhileShownAndReadsTheCalendarOnlyWhenAllowed() {
        var loads = 0
        var status = EKAuthorizationStatus.notDetermined
        let events = [event("e1", "Design review", startsIn: 10)]
        let controller = WidgetController(focus: focusController(), breaks: breakController(), notes: NotesStore(directory: root.appendingPathComponent("Notes")),
                                          calendarStatus: { status }, loadEvents: { loads += 1; $0(events) },
                                          requestCalendar: { status = .fullAccess; $0(true) }, locationStatus: { .denied }, now: { [now] in now })
        var received: [[WidgetCard]] = []
        controller.onChange = { received.append($0) }
        controller.update(WidgetPreferences(placements: [WidgetPlacement(id: "calendar", width: .half)]))
        XCTAssertTrue(received.isEmpty)

        controller.start()
        XCTAssertEqual(loads, 0)
        XCTAssertEqual(controller.command(for: WidgetActivation(cardID: "calendar", itemID: nil)), .requestCalendarAccess)

        controller.requestCalendarAccess()
        XCTAssertEqual(loads, 1)
        XCTAssertEqual(received.last?.first?.visibleListItems.map(\.title), ["Design review"])
        XCTAssertEqual(controller.command(for: WidgetActivation(cardID: "calendar", itemID: received.last?.first?.visibleListItems.first?.id)), .openEvent(events[0]))

        controller.stop()
        controller.requestCalendarAccess()
        XCTAssertEqual(loads, 1)
    }

    func testWeatherWaitsForTheOwnerBeforeLocating() {
        var locates = 0
        let weather = WeatherStore(fetch: { _, _, done in done(nil, nil) }, locate: { locates += 1; $0(nil) })
        let controller = WidgetController(focus: focusController(), breaks: breakController(), notes: NotesStore(directory: root.appendingPathComponent("Notes")),
                                          weather: weather, calendarStatus: { .denied }, loadEvents: { $0([]) }, requestCalendar: { $0(false) },
                                          locationStatus: { .notDetermined }, now: { [now] in now })
        controller.update(WidgetPreferences(placements: [WidgetPlacement(id: "weather", width: .quarter)]))
        controller.start()
        XCTAssertEqual(controller.command(for: WidgetActivation(cardID: "weather", itemID: nil)), .useLocation)
        RunLoop.main.run(until: Date().addingTimeInterval(WeatherStore.pause + 0.2))
        XCTAssertEqual(locates, 0)

        controller.useLocation()
        RunLoop.main.run(until: Date().addingTimeInterval(WeatherStore.pause + 0.3))
        XCTAssertEqual(locates, 1)
        XCTAssertEqual(controller.command(for: WidgetActivation(cardID: "weather", itemID: nil)), .openSettings)
    }

    func testLauncherKeysSelectAWidgetAndOpenItsItemsByNumber() throws {
        let notesDirectory = root.appendingPathComponent("Notes")
        try FileManager.default.createDirectory(at: notesDirectory, withIntermediateDirectories: true)
        try "# Trip checklist\n".write(to: notesDirectory.appendingPathComponent("Trip checklist.md"), atomically: true, encoding: .utf8)
        var opened: [String] = []
        var config = Preferences()
        config.widgets = WidgetPreferences(placements: [WidgetPlacement(id: "focus", width: .quarter), WidgetPlacement(id: "notes", width: .third)])
        let model = LauncherModel(index: AppIndex(entries: []),
                                  clipboard: ClipboardStore(retention: 10, storageURL: root.appendingPathComponent("clips.sqlite"), encryptionKey: SymmetricKey(size: .bits256)),
                                  notes: NotesStore(directory: notesDirectory), config: config,
                                  usage: UsageStore(url: root.appendingPathComponent("usage.sqlite")),
                                  focus: focusController(), breaks: breakController()) { action in
            if case .open(let id) = action { opened.append(id) }
        }
        model.searchesSecondarySources = false
        model.dismiss = {}
        model.isPresented = true
        XCTAssertEqual(model.widgetCards.map(\.id), ["focus", "notes"])
        XCTAssertTrue(model.showsWidgetRow)

        XCTAssertTrue(model.selectWidgetRow())
        XCTAssertEqual(model.selectedWidgetID, "focus")
        model.moveWidgetSelection(1)
        model.moveWidgetSelection(1)
        XCTAssertEqual(model.selectedWidgetID, "notes")
        XCTAssertFalse(model.activateWidgetItem(number: 2))
        XCTAssertTrue(model.activateWidgetItem(number: 1))
        XCTAssertEqual(opened.count, 1)
        XCTAssertNil(model.selectedWidgetID)

        XCTAssertTrue(model.selectWidgetRow())
        model.activateWidget(WidgetActivation(cardID: "focus", itemID: nil))
        XCTAssertEqual(model.query, "focus")
        XCTAssertFalse(model.showsWidgetRow)
        XCTAssertFalse(model.selectWidgetRow())

        model.query = ""
        model.isPresented = false
        XCTAssertNil(model.selectedWidgetID)
    }

    func testGalleryPreviewsOnlyWidgetsNotInTheRowAndAsksForNothing() {
        var requests = 0
        let controller = WidgetController(focus: focusController(), breaks: breakController(), notes: NotesStore(directory: root.appendingPathComponent("Notes")),
                                          calendarStatus: { .notDetermined }, loadEvents: { $0([]) }, requestCalendar: { requests += 1; $0(false) },
                                          locationStatus: { .notDetermined }, now: { [now] in now })
        var previews: [[WidgetCard]] = []
        controller.onGalleryChange = { previews.append($0) }
        controller.update(WidgetPreferences(placements: [WidgetPlacement(id: "notes", width: .third)]))
        controller.start()
        XCTAssertTrue(previews.isEmpty)
        controller.setGallery(true)
        XCTAssertEqual(previews.last?.map(\.id), WidgetKind.allCases.map(\.rawValue).filter { $0 != "notes" })
        XCTAssertEqual(requests, 0)
        XCTAssertEqual(previews.last?.map(\.color), WidgetKind.allCases.filter { $0 != .notes }.map { Optional($0.color) })
        controller.setGallery(false)
        XCTAssertEqual(previews.last, [])
    }

    func testIntroLeadsTheHomeResultsUntilDismissedAndTheGalleryAddsWidgets() throws {
        let configURL = root.appendingPathComponent("config.json")
        try Data("{}".utf8).write(to: configURL)
        let model = LauncherModel(index: AppIndex(entries: []),
                                  clipboard: ClipboardStore(retention: 10, storageURL: root.appendingPathComponent("clips.sqlite"), encryptionKey: SymmetricKey(size: .bits256)),
                                  notes: NotesStore(directory: root.appendingPathComponent("Notes")), config: Preferences(),
                                  usage: UsageStore(url: root.appendingPathComponent("usage.sqlite")),
                                  focus: focusController(), breaks: breakController()) { _ in }
        model.actionConfigURL = configURL
        model.extensions = ExtensionManager(configURL: configURL, roots: [], dataDirectory: root.appendingPathComponent("ExtensionData"))
        model.searchesSecondarySources = false
        model.dismiss = {}
        model.isPresented = true
        XCTAssertTrue(model.showsWidgetIntro)
        XCTAssertEqual(model.selectedWidgetID, LauncherModel.widgetIntroID)

        model.activateWidget(WidgetActivation(cardID: LauncherModel.widgetIntroID, itemID: nil))
        XCTAssertTrue(model.showingWidgetGallery)
        XCTAssertFalse(model.showsWidgetIntro)
        XCTAssertEqual(model.galleryCards.map(\.id), WidgetKind.allCases.map(\.rawValue))
        model.moveGallerySelection(2)
        model.addSelectedGalleryWidget()
        XCTAssertEqual(model.widgetCards.map(\.id), ["focus"])
        XCTAssertEqual(model.galleryCards.map(\.id), WidgetKind.allCases.map(\.rawValue).filter { $0 != "focus" })
        XCTAssertEqual(try JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL)).widgets.placements.map(\.id), ["focus"])
        model.removeWidget("focus")
        XCTAssertTrue(model.widgetCards.isEmpty)

        model.query = "x"
        XCTAssertFalse(model.showingWidgetGallery)
        model.query = ""
        XCTAssertTrue(model.selectWidgetRow())
        model.dismissWidgetIntro()
        XCTAssertNil(model.selectedWidgetID)
        XCTAssertFalse(model.showsWidgetIntro)
        XCTAssertTrue(try JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL)).widgets.introDismissed)
    }

    func testServersAndWorktreesCardsSummarizeWhatTheHelperFound() {
        let servers = [ListeningServer(pid: 41, port: 3000, process: "node", executable: "/usr/local/bin/node", directory: "/fictional/orbit-web", exposed: false),
                       ListeningServer(pid: 42, port: 5000, process: "ControlCenter", executable: "/System/Library/CoreServices/ControlCenter.app/Contents/MacOS/ControlCenter", directory: nil, exposed: true)]
        let built = WidgetCards.servers(servers, loading: false, width: .third)
        XCTAssertEqual(built.card.visibleListItems.map(\.title), ["orbit-web"])
        XCTAssertEqual(built.card.visibleListItems.first?.accessory, ":3000")
        XCTAssertEqual(built.items["41:3000"], .openURL(URL(string: "http://localhost:3000")!))
        XCTAssertTrue(WidgetCards.servers([], loading: false, width: .third).card.isEmpty)

        let trees = [Worktree(repository: "/fictional/atlas", path: "/fictional/atlas-a", branch: "a", head: nil, locked: false, stale: false),
                     Worktree(repository: "/fictional/atlas", path: "/fictional/atlas-b", branch: "b", head: nil, locked: false, stale: true)]
        guard case .stats(let stats) = WidgetCards.worktrees(trees, sizes: ["/fictional/atlas-a": 2_000_000], measuring: true, loading: false, width: .third).card.content
        else { return XCTFail("expected stats") }
        XCTAssertEqual(stats.map(\.id), ["worktrees", "disk", "stale"])
        XCTAssertEqual(stats[0].value, "1")
        XCTAssertEqual(stats[2].value, "1")
        XCTAssertTrue(stats[1].isStale)
    }

    func testAIChatAndHerdrCardsPutWhatNeedsTheOwnerFirst() {
        let quiet = NSObject(), asking = NSObject()
        let conversations = [WidgetConversation(id: ObjectIdentifier(quiet), provider: "Claude", status: "Thinking…", needsPermission: false),
                             WidgetConversation(id: ObjectIdentifier(asking), provider: "Codex", status: "Wants to edit a file", needsPermission: true)]
        let chat = WidgetCards.aiChat(conversations, width: .third)
        XCTAssertEqual(chat.card.visibleListItems.map(\.title), ["Codex", "Claude"])
        XCTAssertEqual(chat.card.visibleListItems.first?.color, .orange)
        XCTAssertEqual(chat.items[chat.card.visibleListItems[0].id], .openConversation(ObjectIdentifier(asking)))
        XCTAssertEqual(WidgetCards.aiChat([], width: .third).primary, .openAIChat)

        func pane(_ status: String, _ id: String) -> AgentSession {
            AgentSession(agent: "claude", agentStatus: status, paneID: "w1:p" + id, terminalID: "fixture-" + id, cwd: "/fictional/project-" + id)
        }
        let sessions = [pane("working", "1"), pane("idle", "2"), pane("blocked", "3")]
        let herdr = WidgetCards.herdr(WidgetHerdrState(connected: true, busy: false, message: "", sessions: sessions), width: .third)
        XCTAssertEqual(herdr.card.visibleListItems.map(\.title), ["project-3", "project-1"])
        XCTAssertEqual(herdr.card.visibleListItems.map(\.color), [.orange, .green])
        XCTAssertEqual(herdr.items[sessions[2].id], .focusPane(sessions[2]))
        guard case .status = WidgetCards.herdr(WidgetHerdrState(connected: false, busy: false, message: "Connect first.", sessions: []), width: .third).card.content
        else { return XCTFail("expected a status while disconnected") }
        XCTAssertTrue(WidgetCards.herdr(WidgetHerdrState(connected: false, busy: true, message: "", sessions: []), width: .third).card.isLoading)
    }

    func testWidgetActionsOfferOnlyWhatFitsAndRefuseStaleEntries() throws {
        let configURL = root.appendingPathComponent("config.json")
        try Data(#"{"widgets":{"placements":[{"id":"focus","width":3},{"id":"notes","width":6}]}}"#.utf8).write(to: configURL)
        let config = try JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL))
        var copied: [String] = []
        let model = LauncherModel(index: AppIndex(entries: []),
                                  clipboard: ClipboardStore(retention: 10, storageURL: root.appendingPathComponent("clips.sqlite"), encryptionKey: SymmetricKey(size: .bits256)),
                                  notes: NotesStore(directory: root.appendingPathComponent("Notes")), config: config,
                                  usage: UsageStore(url: root.appendingPathComponent("usage.sqlite")),
                                  focus: focusController(), breaks: breakController()) { _ in }
        model.actionConfigURL = configURL
        model.copyText = { copied.append($0) }
        model.searchesSecondarySources = false
        model.dismiss = {}
        model.isPresented = true
        XCTAssertTrue(model.selectWidgetRow())
        model.toggleWidgetActions()
        XCTAssertTrue(model.widgetActionsOpen)
        XCTAssertEqual(model.widgetMenu(for: "focus").map(\.id), ["open", "move-right", "larger", "configure", "remove"])
        XCTAssertEqual(model.widgetMenu(for: "notes").map(\.id), ["open", "move-left", "smaller", "larger", "configure", "remove"])

        model.performWidgetAction(.moveRight, cardID: "focus")
        XCTAssertFalse(model.widgetActionsOpen)
        XCTAssertEqual(model.config.widgets.placements.map(\.id), ["notes", "focus"])
        model.performWidgetAction(.resize(.third, larger: true), cardID: "focus")
        XCTAssertEqual(model.config.widgets.placements.last?.width, .third)
        model.performWidgetAction(.moveRight, cardID: "focus")
        XCTAssertEqual(model.config.widgets.placements.map(\.id), ["notes", "focus"], "a move the menu no longer offers is refused")
        model.performWidgetAction(.remove, cardID: "notes")
        XCTAssertEqual(try JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL)).widgets.placements.map(\.id), ["focus"])
        XCTAssertNil(model.selectedWidgetID)
        XCTAssertTrue(copied.isEmpty)
    }

    func testRexCardGroupsPanesBySessionWithPendingTerminalsUnderneath() throws {
        let json = #"""
        [{"sessionID":"s1","sessionLabel":"orbit","blockID":"b1","label":"shell","cwd":"/fictional/orbit"},
         {"sessionID":"s1","sessionLabel":"orbit","blockID":"b2","label":"agent","cwd":"/fictional/atlas","status":{"state":"blocked","app":"claude-code"}},
         {"sessionID":"s2","sessionLabel":"nova","blockID":"b3","label":"build","cwd":"/fictional/nova","status":{"state":"working"}}]
        """#
        let panes = try JSONDecoder().decode([RexPane].self, from: Data(json.utf8))
        let built = WidgetCards.rex(WidgetRexState(connected: true, loading: false, problem: nil, panes: panes), width: .half)
        XCTAssertEqual(built.card.visibleListItems.map(\.title), ["orbit", "agent", "nova"])
        XCTAssertEqual(built.card.visibleListItems.map(\.indented), [false, true, false])
        XCTAssertEqual(built.card.visibleListItems.map(\.color), [.orange, .orange, .green])
        XCTAssertEqual(built.card.visibleListItems[1].subtitle, "Claude Code")
        XCTAssertEqual(built.card.visibleListItems[1].accessory, RexState.blocked.title)
        XCTAssertEqual(built.items["session:s1"], .focusRexPane(panes[1]), "a session row focuses its most urgent pane")
        XCTAssertEqual(built.items["s1/b2"], .focusRexPane(panes[1]))
        XCTAssertTrue(WidgetCards.rex(WidgetRexState(connected: false, loading: false, problem: nil, panes: []), width: .third).card.isLoading)
        guard case .status = WidgetCards.rex(WidgetRexState(connected: true, loading: false, problem: "Rex isn't running.", panes: []), width: .third).card.content
        else { return XCTFail("expected a status for a problem") }
    }

    func testRecurringOccurrencesGetTheirOwnRowsAndShortcuts() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let first = event("standup", "Standup", startsIn: 30), second = event("standup", "Standup", startsIn: 240)
        let card = WidgetCards.calendar(.events([first, second]), width: .half, now: now, calendar: calendar).card
        XCTAssertEqual(Set(card.visibleListItems.map(\.id)).count, 2)
        XCTAssertEqual(card.numberShortcuts.values.sorted(), [1, 2])
    }

    func testWidgetEditsRetryAgainstSettingsAnotherWindowChanged() throws {
        let configURL = root.appendingPathComponent("config.json")
        try Data(#"{"widgets":{"placements":[{"id":"focus","width":3}]}}"#.utf8).write(to: configURL)
        let model = LauncherModel(index: AppIndex(entries: []),
                                  clipboard: ClipboardStore(retention: 10, storageURL: root.appendingPathComponent("clips.sqlite"), encryptionKey: SymmetricKey(size: .bits256)),
                                  notes: NotesStore(directory: root.appendingPathComponent("Notes")),
                                  config: try JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL)),
                                  usage: UsageStore(url: root.appendingPathComponent("usage.sqlite")),
                                  focus: focusController(), breaks: breakController()) { _ in }
        model.actionConfigURL = configURL
        model.searchesSecondarySources = false
        try Data(#"{"widgets":{"placements":[{"id":"focus","width":3},{"id":"notes","width":4}]}}"#.utf8).write(to: configURL)
        model.addWidget("servers")
        XCTAssertEqual(try JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL)).widgets.placements.map(\.id), ["focus", "notes", "servers"])
        XCTAssertEqual(model.config.widgets.placements.map(\.id), ["focus", "notes", "servers"])
    }

    func testWeatherKeepsItsLastForecastWhileAskingAgain() throws {
        var clock = Date()
        let report = WeatherReport(forecast: ExtensionItemForecast(place: "Harbor City", condition: "Clear", temperature: 18))
        var fetches = 0
        let weather = WeatherStore(fetch: { _, _, done in fetches += 1; done(try? JSONEncoder().encode(report), nil) }, locate: { $0(nil) }, now: { clock })
        let controller = WidgetController(focus: focusController(), breaks: breakController(), notes: NotesStore(directory: root.appendingPathComponent("Notes")),
                                          weather: weather, calendarStatus: { .denied }, loadEvents: { $0([]) }, requestCalendar: { $0(false) },
                                          locationStatus: { .denied }, now: { clock })
        var cards: [[WidgetCard]] = []
        controller.onChange = { cards.append($0) }
        controller.update(WidgetPreferences(placements: [WidgetPlacement(id: "weather", width: .quarter)], weatherPlace: "Harbor City"))
        controller.start()
        RunLoop.main.run(until: Date().addingTimeInterval(WeatherStore.pause + 0.3))
        guard case .forecast = cards.last?.first?.content else { return XCTFail("expected a forecast") }
        clock = clock.addingTimeInterval(WeatherStore.lifetime + 1)
        controller.rebuild()
        guard case .forecast = cards.last?.first?.content else { return XCTFail("the forecast was dropped while asking again") }
        XCTAssertFalse(cards.last?.first?.isLoading ?? true)
    }

    func testSelectedCardTurnsPagesWithinItsItemsAndStartsOverEachSummon() {
        let model = LauncherModel(index: AppIndex(entries: []),
                                  clipboard: ClipboardStore(retention: 10, storageURL: root.appendingPathComponent("clips.sqlite"), encryptionKey: SymmetricKey(size: .bits256)),
                                  notes: NotesStore(directory: root.appendingPathComponent("Notes")), config: Preferences(),
                                  usage: UsageStore(url: root.appendingPathComponent("usage.sqlite")),
                                  focus: focusController(), breaks: breakController()) { _ in }
        model.searchesSecondarySources = false
        let items = (1...5).map { WidgetListItem(id: "i\($0)", title: "Item \($0)") }
        model.widgetCards = [WidgetCard(id: "rex", title: "Rex", symbol: "rectangle", width: .third, content: .list(items))]
        XCTAssertFalse(model.turnWidgetPage(1), "nothing is selected")
        model.selectedWidgetID = "rex"
        XCTAssertTrue(model.turnWidgetPage(1))
        XCTAssertEqual(model.widgetPage("rex"), 1)
        XCTAssertTrue(model.turnWidgetPage(5))
        XCTAssertEqual(model.widgetPage("rex"), 2, "pages stop at the last")
        model.showWidgetPage("rex", -3)
        XCTAssertEqual(model.widgetPage("rex"), 0)
        model.showWidgetPage("rex", 2)
        model.isPresented = true
        XCTAssertEqual(model.widgetPage("rex"), 0, "each summon starts on the first page")
    }

    func testArrowsMoveThroughACardsRowsAcrossPagesAndBackOut() {
        let model = LauncherModel(index: AppIndex(entries: []),
                                  clipboard: ClipboardStore(retention: 10, storageURL: root.appendingPathComponent("clips.sqlite"), encryptionKey: SymmetricKey(size: .bits256)),
                                  notes: NotesStore(directory: root.appendingPathComponent("Notes")), config: Preferences(),
                                  usage: UsageStore(url: root.appendingPathComponent("usage.sqlite")),
                                  focus: focusController(), breaks: breakController()) { _ in }
        model.searchesSecondarySources = false
        let items = (1...3).map { WidgetListItem(id: "i\($0)", title: "Item \($0)") }
        let timer = WidgetCard(id: "focus", title: "Focus", symbol: "scope", width: .quarter, content: .timer(WidgetTimer(title: "Deep work", startedAt: now)))
        model.widgetCards = [WidgetCard(id: "rex", title: "Rex", symbol: "rectangle", width: .third, content: .list(items)), timer]
        model.selectedWidgetID = "rex"
        XCTAssertTrue(model.moveWidgetItem(1))
        XCTAssertEqual(model.selectedWidgetItemID, "i1")
        _ = model.moveWidgetItem(1)
        _ = model.moveWidgetItem(1)
        XCTAssertEqual(model.widgetPage("rex"), 1, "past the page's last row the next page opens")
        XCTAssertEqual(model.selectedWidgetItemID, "i3")
        _ = model.moveWidgetItem(-1)
        XCTAssertEqual(model.widgetPage("rex"), 0)
        XCTAssertEqual(model.selectedWidgetItemID, "i2", "back across the page to its last row")
        _ = model.moveWidgetItem(-1)
        _ = model.moveWidgetItem(-1)
        XCTAssertNil(model.selectedWidgetItemID, "above the first row the whole card is selected again")
        XCTAssertEqual(model.selectedWidgetID, "rex")
        model.moveWidgetSelection(1)
        XCTAssertEqual(model.selectedWidgetID, "focus")
        _ = model.moveWidgetItem(1)
        XCTAssertNil(model.selectedWidgetID, "a card without rows leaves for the results")
        model.selectedWidgetID = "rex"
        model.showWidgetPage("rex", 1)
        _ = model.moveWidgetItem(1)
        _ = model.moveWidgetItem(1)
        XCTAssertNil(model.selectedWidgetID, "past the last row of the last page the row is left")
        model.selectedWidgetID = "rex"
        model.showWidgetPage("rex", 1)
        XCTAssertNil(model.selectedWidgetItemID)
        _ = model.moveWidgetItem(-1)
        XCTAssertEqual(model.widgetPage("rex"), 0, "up with nothing highlighted on a later page goes back a page")
        XCTAssertEqual(model.selectedWidgetItemID, "i2")
    }
}
