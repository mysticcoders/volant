import AppKit
import CryptoKit
import SwiftUI
import VolantCore

/// Renders the launcher's widget row (docs/launcher-widgets.md) above the real home results, in light
/// and dark, with fictional cards: the proposed default row, the same row with a card selected and its
/// number shortcuts showing, a second layout, and the loading, empty and status states. Every card is
/// fixture data handed to the shipping views; nothing here reads a calendar, forecast or note.
/// Images go to /tmp/volant-widgets-<scenario>-<mode>.png.
setbuf(stdout, nil)
let app = NSApplication.shared
let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : NSTemporaryDirectory())
    .appendingPathComponent("volant-widgets-" + UUID().uuidString)
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
let clipboard = ClipboardStore(retention: 10, storageURL: root.appendingPathComponent("clipboard.sqlite"), encryptionKey: SymmetricKey(size: .bits256))
let usage = UsageStore(url: root.appendingPathComponent("usage.sqlite"))
let notesDirectory = root.appendingPathComponent("Notes")
try FileManager.default.createDirectory(at: notesDirectory, withIntermediateDirectories: true)
try "# Trip checklist\n\nPack the blue bag.\n".write(to: notesDirectory.appendingPathComponent("Trip checklist.md"), atomically: true, encoding: .utf8)
try "# Standup\n\nFictional notes.\n".write(to: notesDirectory.appendingPathComponent("Standup.md"), atomically: true, encoding: .utf8)
let notes = NotesStore(directory: notesDirectory)
let model = LauncherModel(index: AppIndex(), clipboard: clipboard, notes: notes, config: Preferences(), usage: usage) { _ in }
model.searchesSecondarySources = false
model.isPresented = true
var dismissedIntro = Preferences()
dismissedIntro.widgets.introDismissed = true
model.config = dismissedIntro
model.actionConfigURL = root.appendingPathComponent("config.json")
try Data("{}".utf8).write(to: model.actionConfigURL)

let host = NSHostingView(rootView: ThemedRoot { ThemedLauncher(model: model) })
let window = NSWindow(contentRect: NSRect(origin: .zero, size: LauncherPanel.size), styleMask: [.borderless], backing: .buffered, defer: false)
window.contentView = host
window.makeKeyAndOrderFront(nil)

typealias WindowImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
let windowImage = dlsym(dlopen(nil, RTLD_NOW), "CGWindowListCreateImage").map { unsafeBitCast($0, to: WindowImage.self) }

/// Captures the window through the window server, so the launcher's material composites as on screen,
/// falling back to an offscreen render and saying so.
func captureWindow(_ name: String) throws {
    window.orderFrontRegardless()
    RunLoop.main.run(until: Date().addingTimeInterval(1.0))
    let url = URL(fileURLWithPath: "/tmp/volant-widgets-\(name).png")
    if let windowImage, let image = windowImage(.null, 1 << 3, UInt32(window.windowNumber), 1 | 8)?.takeRetainedValue() {
        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: url)
    } else {
        print("Window-server capture unavailable for \(name); using an offscreen render")
        host.layoutSubtreeIfNeeded()
        let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(to: url)
    }
}

let now = Date()
let calendar = WidgetCard(id: "calendar", title: "Next Meeting", symbol: "calendar", width: .half, content: .list([
    WidgetListItem(id: "e1", title: "Design review", subtitle: "10:30 – 11:00", symbol: "video", accessory: "in 12 min", color: .rgb(0.2, 0.55, 0.95)),
    WidgetListItem(id: "e2", title: "Lunch with Priya", subtitle: "12:30", symbol: "fork.knife", accessory: "12:30", color: .rgb(0.3, 0.75, 0.35)),
    WidgetListItem(id: "e3", title: "Release planning", subtitle: "3:00 – 3:45", symbol: "video", accessory: "3:00", color: .rgb(0.2, 0.55, 0.95)),
]))
let weather = WidgetCard(id: "weather", title: "Weather", symbol: "cloud.sun", width: .quarter, content: .forecast(WidgetForecast(
    place: "Harbor City", temperature: "64°", condition: "Partly Cloudy", symbol: "cloud.sun.fill", range: "H 68° L 55°",
    hourly: [58, 59, 61, 63, 64, 66, 68, 67, 65, 62], legalURL: "https://weatherkit.apple.com/legal-attribution.html")))
let focus = WidgetCard(id: "focus", title: "Focus", symbol: "scope", width: .quarter, content: .timer(WidgetTimer(
    title: "Deep work", subtitle: "Slack and Mail hidden", endsAt: now.addingTimeInterval(24 * 60 + 13), duration: 50 * 60)))

let recentNotes = WidgetCard(id: "notes", title: "Recent Notes", symbol: "note.text", width: .third, content: .list([
    WidgetListItem(id: "n1", title: "Trip checklist", symbol: "doc.text", accessory: "2m"),
    WidgetListItem(id: "n2", title: "Standup", symbol: "doc.text", accessory: "1h"),
]))
let servers = WidgetCards.servers([
    ListeningServer(pid: 41, port: 3000, process: "node", executable: "/usr/local/bin/node", directory: "/fictional/orbit-web", exposed: false),
    ListeningServer(pid: 42, port: 8080, process: "python3", executable: "/usr/bin/python3", directory: "/fictional/atlas-api", exposed: false),
], loading: false, width: .third).card
let worktreesCard = WidgetCards.worktrees([
    Worktree(repository: "/fictional/atlas", path: "/fictional/atlas-search", branch: "search", head: nil),
    Worktree(repository: "/fictional/atlas", path: "/fictional/atlas-auth", branch: "auth", head: nil),
    Worktree(repository: "/fictional/orbit", path: "/fictional/orbit-old", branch: "old", head: nil, stale: true),
], sizes: ["/fictional/atlas-search": 1_400_000_000, "/fictional/atlas-auth": 820_000_000], measuring: false, loading: false, width: .third).card
let breaks = WidgetCard(id: "breaks", title: "Breaks", symbol: "cup.and.saucer", width: .third, content: .timer(WidgetTimer(
    title: "Next break", subtitle: "Every 50 min", endsAt: now.addingTimeInterval(18 * 60 + 40), duration: 50 * 60)))

let chatOwner = NSObject(), otherChat = NSObject()
let agentChat = WidgetCards.aiChat([
    WidgetConversation(id: ObjectIdentifier(chatOwner), provider: "Claude", status: "Wants to run the test suite", needsPermission: true),
    WidgetConversation(id: ObjectIdentifier(otherChat), provider: "Codex", status: "Reading the design doc…", needsPermission: false),
], width: .half).card
let herdrCard = WidgetCards.herdr(WidgetHerdrState(connected: true, busy: false, message: "", sessions: [
    AgentSession(agent: "claude", agentStatus: "blocked", paneID: "w1:p1", terminalID: "fixture-1", cwd: "/fictional/orbit"),
    AgentSession(agent: "codex", agentStatus: "working", paneID: "w1:p2", terminalID: "fixture-2", cwd: "/fictional/atlas"),
    AgentSession(agent: "claude", agentStatus: "working", paneID: "w1:p3", terminalID: "fixture-3", cwd: "/fictional/nova"),
]), width: .half).card
let rexPanes = try JSONDecoder().decode([RexPane].self, from: Data(#"""
[{"sessionID":"s1","sessionLabel":"orbit","blockID":"b1","label":"agent","cwd":"/fictional/orbit","status":{"state":"blocked","app":"claude-code"}},
 {"sessionID":"s1","sessionLabel":"orbit","blockID":"b2","label":"tests","cwd":"/fictional/atlas","status":{"state":"working","app":"codex"}},
 {"sessionID":"s1","sessionLabel":"orbit","blockID":"b4","label":"review","cwd":"/fictional/orbit","status":{"state":"error","app":"codex"}},
 {"sessionID":"s2","sessionLabel":"nova","blockID":"b3","label":"shell","cwd":"/fictional/nova"}]
"""#.utf8))
let rexCard = WidgetCards.rex(WidgetRexState(connected: true, loading: false, problem: nil, panes: rexPanes), width: .half).card
let statusCard = WidgetCards.extensionWidget(WidgetExtensionState(
    extensionID: "community.fictional.status", extensionName: "Fictional Status",
    widget: ExtensionWidget(name: "services", title: "Service Status", color: "green"), ready: true,
    items: [ExtensionItem(title: "Orbit API", subtitle: "All Systems Operational", url: "https://status.example.com", tone: "positive"),
            ExtensionItem(title: "Atlas Search", subtitle: "Partially Degraded Service", url: "https://status.example.com/atlas",
                          badges: [ExtensionItemBadge(text: "1 incident")], tone: "warning"),
            ExtensionItem(title: "Nova Storage", subtitle: "All Systems Operational", url: "https://status.example.com/nova", tone: "positive")],
    failure: nil), placementID: "extension:community.fictional.status/services", width: .half).card
let yearProgress = WidgetCards.extensionWidget(WidgetExtensionState(
    extensionID: "community.fictional.progress", extensionName: "Fictional Progress",
    widget: ExtensionWidget(name: "year", title: "Year Progress", color: "teal", template: "stats"), ready: true,
    items: [ExtensionItem(title: "2026", badges: [ExtensionItemBadge(text: "95%")], progress: 0.954),
            ExtensionItem(title: "December", progress: 0.452),
            ExtensionItem(title: "This week", progress: 0.143)],
    failure: nil), placementID: "extension:community.fictional.progress/year", width: .half).card
var yearQuarter = yearProgress
yearQuarter.id += "-quarter"
yearQuarter.width = .quarter
func boxesCard(_ name: String, width: WidgetWidth, rows: [ExtensionItem]) -> WidgetCard {
    WidgetCards.extensionWidget(WidgetExtensionState(
        extensionID: "community.fictional.progress", extensionName: "Fictional Progress",
        widget: ExtensionWidget(name: name, title: "Year in Boxes", color: "teal", template: "boxes"), ready: true, items: rows, failure: nil),
        placementID: "extension:community.fictional.progress/\(name)", width: width).card
}
let yearRow = ExtensionItem(title: "2026", badges: [ExtensionItemBadge(text: "95%")], progress: 0.954, boxes: ProgressBoxes(total: 365, filled: 348, rows: 7, leading: 4))
let monthRow = ExtensionItem(title: "December", badges: [ExtensionItemBadge(text: "45%")], progress: 0.452, boxes: ProgressBoxes(total: 31, filled: 14, columns: 7, leading: 2))
let weekRow = ExtensionItem(title: "This Week", badges: [ExtensionItemBadge(text: "28%")], progress: 0.286, boxes: ProgressBoxes(total: 7, filled: 2))
let dayRow = ExtensionItem(title: "Today", badges: [ExtensionItemBadge(text: "91%")], progress: 0.916, boxes: ProgressBoxes(total: 24, filled: 22))
let yearBoxes = boxesCard("year", width: .half, rows: [yearRow])
let monthBoxes = boxesCard("month", width: .quarter, rows: [monthRow])
let smallBoxes = boxesCard("small", width: .quarter, rows: [dayRow])
let wideBoxes = boxesCard("wide", width: .full, rows: [yearRow, monthRow, weekRow])
let loadingCalendar = WidgetCard(id: "calendar", title: "Next Meeting", symbol: "calendar", width: .half, content: .list([]), isLoading: true)
let locationOff = WidgetCard(id: "weather", title: "Weather", symbol: "cloud.sun", width: .quarter,
                             content: .status(title: "Set a place", subtitle: "Choose a city in Configure Widget"))
let buildStatus = WidgetCard(id: "extension:fixture/build", title: "Build Status", symbol: "puzzlepiece.extension", width: .quarter, content: .stats([
    WidgetStat(id: "passing", title: "Passing", value: "12/14", fraction: 12.0 / 14.0),
]))
let noMeetings = WidgetCard(id: "calendar-empty", title: "Next Meeting", symbol: "calendar", width: .half, content: .list([]),
                            emptyTitle: "No more meetings today", emptySubtitle: "Tomorrow starts with Standup at 9:30")

let scenarios: [(String, [WidgetCard], String?)] = [
    ("home", [calendar, weather, focus], nil),
    ("selected", [calendar, weather, focus], "calendar"),
    ("developer", [recentNotes, servers, breaks], nil),
    ("tools", [servers, worktreesCard, breaks], nil),
    ("agents", [agentChat, herdrCard], nil),
    ("rex", [rexCard, worktreesCard], nil),
    ("extension", [statusCard, focus, weather], nil),
    ("progress", [yearProgress, yearQuarter, weather], nil),
    ("boxes", [yearBoxes, monthBoxes, smallBoxes], nil),
    ("boxes-wide", [wideBoxes], nil),
    ("states", [loadingCalendar, locationOff, buildStatus], nil),
    ("empty", [noMeetings, weather, focus], nil),
]

model.query = "a"
RunLoop.main.run(until: Date().addingTimeInterval(0.3))
model.query = ""
let warmUp = Date().addingTimeInterval(8)
while model.selectedRow == nil && Date() < warmUp { RunLoop.main.run(until: Date().addingTimeInterval(0.2)) }
precondition(model.selectedRow != nil, "the home results never loaded")

for mode in ["light", "dark"] {
    MainActor.assumeIsolated { ThemeStore.shared.apply(Appearance(theme: mode == "dark" ? .dark : .light, colorTheme: ColorTheme.systemID)) }
    window.appearance = NSApp.appearance
    for (name, cards, selected) in scenarios {
        model.query = ""
        model.selection = 0
        let palette: [String: WidgetColor] = ["calendar": .red, "calendar-empty": .red, "weather": .blue, "focus": .teal, "notes": .yellow,
                                              "servers": .indigo, "worktrees": .orange, "breaks": .green, "extension:fixture/build": .purple, "ai-chat": .pink, "herdr": .purple, "rex": .mint]
        model.widgetCards = cards.map { card in var colored = card; colored.color = card.color ?? palette[card.id]; return colored }
        model.selectedWidgetID = selected
        precondition(WidgetLayout.fits(cards.map(\.width)), "\(name): the cards overflow the row")
        try captureWindow("\(name)-\(mode)")
        print("Rendered \(name)-\(mode)")
    }
    model.query = ""
    model.config = dismissedIntro
    let busyRex = WidgetCards.rex(WidgetRexState(connected: true, loading: false, problem: nil, panes: rexPanes + rexPanes.map {
        RexPane(sessionID: $0.sessionID + "-2", sessionLabel: $0.sessionLabel == "orbit" ? "atlas" : "comet", blockID: $0.blockID, label: $0.label, cwd: $0.cwd, status: $0.status)
    }), width: .half).card
    var pagedRex = busyRex
    pagedRex.color = .mint
    model.widgetCards = [pagedRex, worktreesCard].map { card in var colored = card; colored.color = colored.color ?? .orange; return colored }
    precondition(pagedRex.pageCount > 1, "paged: the busy Rex card has one page")
    model.selectedWidgetID = "rex"
    model.showWidgetPage("rex", 1)
    try captureWindow("paged-\(mode)")
    model.showWidgetPage("rex", 0)
    _ = model.moveWidgetItem(1)
    _ = model.moveWidgetItem(1)
    precondition(model.selectedWidgetItemID != nil, "rows: no row is highlighted")
    try captureWindow("rows-\(mode)")
    model.selectedWidgetID = nil
    print("Rendered paged-\(mode)")

    var actionsConfig = Preferences()
    actionsConfig.widgets = WidgetPreferences(placements: [WidgetPlacement(id: "calendar", width: .half), WidgetPlacement(id: "weather", width: .quarter),
                                                           WidgetPlacement(id: "focus", width: .quarter)], introDismissed: true)
    model.config = actionsConfig
    model.widgetCards = [calendar, weather, focus].map { card in var colored = card; colored.color = WidgetKind(rawValue: card.id)?.color; return colored }
    model.selectedWidgetID = "calendar"
    model.widgetActionsOpen = true
    precondition(model.widgetMenu(for: "calendar").contains(.configure), "actions: the menu has no Configure entry")
    try captureWindow("actions-\(mode)")
    model.widgetActionsOpen = false
    model.selectedWidgetID = nil
    model.config = dismissedIntro
    print("Rendered actions-\(mode)")
    model.widgetCards = [calendar, weather, focus]
    model.query = "saf"
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    try captureWindow("typing-\(mode)")
    print("Rendered typing-\(mode)")

    model.query = ""
    model.config = Preferences()
    model.widgetCards = []
    model.selectedWidgetID = LauncherModel.widgetIntroID
    precondition(model.showsWidgetIntro, "intro: Get Started with Widgets is not offered")
    try captureWindow("intro-\(mode)")
    model.openWidgetGallery()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    precondition(model.galleryCards.count == WidgetKind.allCases.count, "gallery: expected a preview of every widget")
    try captureWindow("gallery-\(mode)")
    model.addWidget("notes")
    model.addWidget("focus")
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    try captureWindow("gallery-added-\(mode)")
    model.closeWidgetGallery()
    try Data("{}".utf8).write(to: model.actionConfigURL)
    model.config = dismissedIntro
    model.widgetCards = []
    print("Rendered intro and gallery-\(mode)")
}
print("PASS: rendered \(scenarios.count + 4) widget scenarios in light and dark")
exit(0)
