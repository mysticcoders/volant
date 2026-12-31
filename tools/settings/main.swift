import AppKit
import CryptoKit
import SQLite3
import SwiftUI
import VolantCore

let app = NSApplication.shared
app.setActivationPolicy(.regular)
app.appearance = NSAppearance(named: CommandLine.arguments.contains("dark") ? .darkAqua : .aqua)
/// A layout run from render-vm.py, such as `language=pseudo` with `-AppleLanguages (en-XA)`. Its
/// renders carry the layout as a suffix and are named by section case rather than translated title.
let language = CommandLine.arguments.first { $0.hasPrefix("language=") }.map { String($0.dropFirst("language=".count)) }
let root = FileManager.default.temporaryDirectory.appendingPathComponent("volant-settings-" + UUID().uuidString)
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
let configURL = root.appendingPathComponent("config.json")
try Data(#"{"aliases":{"safari":"/Applications/Safari.app"},"appHotKeys":[],"syncSettingsWithICloud":true,"widgets":{"placements":[{"id":"calendar","width":6},{"id":"weather","width":3},{"id":"focus","width":3}],"weatherPlace":"Harbor City"},"focus":{"lastSetup":{"categories":["social","news"],"apps":["com.apple.mail"],"websites":["example.com"]}}}"#.utf8).write(to: configURL)
let apps = [AppEntry(id: "/System/Applications/Calculator.app", name: "Calculator", url: URL(fileURLWithPath: "/System/Applications/Calculator.app"), lastUsed: nil), AppEntry(id: "/Applications/Safari.app", name: "Safari", url: URL(fileURLWithPath: "/Applications/Safari.app"), lastUsed: nil)]
/// Stands in for the input helper so the preview never launches it or prompts for Accessibility.
/// It reports Accessibility as not allowed until `trusted` is set, answering at once: the renders run
/// inside a main-queue block, where a reply queued on the main queue would arrive only after them.
final class PreviewInputHost: InputHostClient {
    var trusted = false
    func status(prompt: Bool, completion: @escaping (InputHostStatus?) -> Void) {
        completion(InputHostStatus(trusted: trusted, secureInput: false))
    }
    func beginSession(completion: @escaping (InputSessionStart?) -> Void) { completion(InputSessionStart(refusal: .notTrusted)) }
    func insert(phrase: String, token: Data, completion: @escaping (InputInsertion?) -> Void) { completion(.refused(.notTrusted)) }
    func endSession(token: Data) {}
    func disconnect() {}
}
let previewInputHost = PreviewInputHost()
let dictationAccess = DictationTypingAccess(client: previewInputHost)
let menuItemsAccess = MenuItemsAccess(client: previewInputHost)
/// Fictional usage for Settings › Your Volant: a fixed pattern of daily counts over the last 30 days
/// and ranking rows for system apps, commands and the bundled Hello extension.
func seedFictionalUsage(at url: URL) {
    var db: OpaquePointer?
    guard sqlite3_open(url.path, &db) == SQLITE_OK else { return }
    defer { sqlite3_close(db) }
    sqlite3_exec(db, "CREATE TABLE usage (key TEXT PRIMARY KEY, score REAL NOT NULL, last REAL NOT NULL); CREATE TABLE query_choice (query TEXT PRIMARY KEY, key TEXT NOT NULL, last REAL NOT NULL); CREATE TABLE daily_use (day TEXT PRIMARY KEY, uses INTEGER NOT NULL)", nil, nil, nil)
    let pattern = [12, 18, 0, 22, 31, 9, 0, 14, 27, 35, 19, 24, 6, 0, 0, 17, 21, 29, 33, 15, 11, 0, 26, 38, 30, 22, 18, 25, 19, 8]
    let today = Calendar.current.startOfDay(for: Date())
    for (offset, uses) in pattern.enumerated() where uses > 0 {
        let day = UsageStats.dayKey(Calendar.current.date(byAdding: .day, value: offset - (pattern.count - 1), to: today)!)
        sqlite3_exec(db, "INSERT INTO daily_use VALUES ('\(day)', \(uses))", nil, nil, nil)
    }
    let now = Date().timeIntervalSince1970
    let rows: [(String, Double)] = [("app:/System/Applications/Calculator.app", 9.5), ("app:/Applications/Safari.app", 14), ("app:/System/Applications/Notes.app", 6),
                                    ("app:/System/Applications/Calendar.app", 4.5), ("app:/System/Applications/Music.app", 2), ("core:clipboard", 11), ("core:translate", 5),
                                    ("core:notes", 7.5), ("system-action:lockScreen", 3), ("command:settings", 1.5), ("ext:com.mysticcoders.volant.hello:", 2.5)]
    for (key, score) in rows {
        sqlite3_exec(db, "INSERT INTO usage VALUES ('\(key)', \(score), \(now - 3600))", nil, nil, nil)
    }
}
let usageURL = root.appendingPathComponent("settings-usage.sqlite")
seedFictionalUsage(at: usageURL)
/// Fictional breaks for Settings › Your Volant: today two taken, one time away and one skip, and a
/// varied week before it, beside the fictional usage file where Settings looks for them.
func seedFictionalBreaks(in folder: URL) {
    let today = Calendar.current.startOfDay(for: Date())
    func at(_ day: Int, _ hour: Double) -> Date { Calendar.current.date(byAdding: .day, value: day, to: today)!.addingTimeInterval(hour * 3600) }
    var records = [BreakRecord(kind: .taken, start: at(0, 9.8), seconds: 300, planned: 300), BreakRecord(kind: .away, start: at(0, 11.2), seconds: 840),
                   BreakRecord(kind: .skipped, start: at(0, 12.1), seconds: 0), BreakRecord(kind: .taken, start: at(0, 13.4), seconds: 190, planned: 300)]
    for (offset, minutes) in [(-6, [5, 5, 12]), (-5, [5]), (-4, [5, 5, 5, 20]), (-3, []), (-2, [5, 3]), (-1, [5, 5, 5])] {
        for (index, length) in minutes.enumerated() {
            records.append(BreakRecord(kind: length > 5 ? .away : .taken, start: at(offset, 10 + Double(index) * 1.5), seconds: TimeInterval(length * 60), planned: length > 5 ? 0 : 300))
        }
    }
    records.append(BreakRecord(kind: .skipped, start: at(-2, 15), seconds: 0))
    _ = try? JSONEncoder().encode(records).write(to: folder.appendingPathComponent("break-history.json"))
}
seedFictionalBreaks(in: root)
var controller: SettingsWindowController!
controller = SettingsWindowController(configURL: configURL, usageURL: usageURL, dictationAccess: dictationAccess, menuItemsAccess: menuItemsAccess, editFocus: {}) {
    HotKeyCenter.shared.unregisterAll()
    AppHotKeys.register((try? JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL)))?.appHotKeys ?? [])
    controller.refresh(try! JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL)), apps: apps)
}
controller.refresh(try JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL)), apps: apps)
controller.state.iCloudStatus = ICloudSettingsSync.Status.synced(Calendar.current.date(bySettingHour: 9, minute: 41, second: 0, of: Date())!).text
let clipboard = ClipboardStore(retention: 10, storageURL: root.appendingPathComponent("clipboard.sqlite"), encryptionKey: SymmetricKey(size: .bits256))
let notes = NotesStore(directory: root.appendingPathComponent("Notes"))
let usage = UsageStore(url: root.appendingPathComponent("usage.sqlite"))
final class PreviewPowerAssertions: CaffeinateAssertions {
    func create(display: Bool, timeout: TimeInterval) throws -> UInt32 { 1 }
    func release(_ id: UInt32) throws { }
}
let previewCaffeinate = CaffeinateService(assertions: PreviewPowerAssertions(), automaticTimer: false)
let panel = LauncherPanel(index: AppIndex(entries: apps), clipboard: clipboard, notes: notes, config: Preferences(), usage: usage, positionStore: UserDefaults(suiteName: "volant.settings.preview")!, caffeinate: previewCaffeinate) { action in
    if case .editApp(let entry) = action { controller.edit(entry) }
}
panel.model.searchesSecondarySources = false
panel.model.copyText = { print("Fictional preview copied: \($0)"); fflush(stdout) }
final class PreviewActions: NSObject {
    let show: () -> Void
    init(show: @escaping () -> Void) { self.show = show }
    @objc func showLauncher() { show() }
    @objc func settings() { controller.showWindow(nil) }
    @objc func updates() {}
}
let actions = PreviewActions { panel.toggle(); panel.setQuery("Calculator") }
let menu = NSMenu()
let item = NSMenuItem()
let submenu = NSMenu()
let launchItem = submenu.addItem(withTitle: "Show Launcher", action: #selector(PreviewActions.showLauncher), keyEquivalent: "l")
launchItem.target = actions
submenu.addItem(withTitle: "Quit Preview", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
item.submenu = submenu; menu.addItem(item); app.mainMenu = menu
let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
statusItem.isVisible = CommandLine.arguments.contains("--menu")
statusItem.button?.image = NSImage(named: "VolantWing")
statusItem.button?.image?.size = NSSize(width: 16, height: 16)
statusItem.button?.image?.isTemplate = true
statusItem.button?.setAccessibilityLabel("Volant Settings Preview")
statusItem.menu = StatusMenu.make(target: actions, show: #selector(PreviewActions.showLauncher), settings: #selector(PreviewActions.settings), update: #selector(PreviewActions.updates))
controller.window?.setFrame(NSWindow.frameRect(forContentRect: NSRect(x: 100, y: 100, width: 680, height: 500), styleMask: controller.window!.styleMask), display: true)
var destinationWindow: NSWindow?
if CommandLine.arguments.contains("--dictionary") || CommandLine.arguments.contains("--render-dictionary") || CommandLine.arguments.contains("--native-dictionary") {
    panel.model.dictionary.debounce = .zero
    panel.model.dictionary.lookup = { term in
        if term == "missing" { return nil }
        if term == "error" { throw CocoaError(.fileReadUnknown) }
        return DictionaryEntry(term: term, definition: "serendipity | ˌserənˈdipədē |\nnoun\nThe occurrence and development of events by chance in a happy or beneficial way.\n\nA fortunate discovery while looking for something else.")
    }
    if CommandLine.arguments.contains("--native-dictionary") {
        panel.model.dictionary.lookup = { try await NativeDictionaryLookup.shared.lookup($0) }
    }
    panel.model.query = "define"
    let host = NSHostingView(rootView: LauncherView(model: panel.model, agents: panel.model.agents).background(Color(nsColor: .windowBackgroundColor)))
    destinationWindow = NSWindow(contentRect: NSRect(origin: .zero, size: LauncherPanel.size), styleMask: [.titled, .closable], backing: .buffered, defer: false)
    destinationWindow?.title = "Volant Dictionary Preview"
    destinationWindow?.contentView = host
    destinationWindow?.center()
    destinationWindow?.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
} else if CommandLine.arguments.contains("--translation") || CommandLine.arguments.contains("--render-translation") || CommandLine.arguments.contains("--native-translation") {
    if !CommandLine.arguments.contains("--native-translation") {
    panel.model.translation.loadLanguages = { ["en", "es", "fr", "de", "ja", "ar"] }
    panel.model.translation.availability = { _ in .installed }
    panel.model.translation.translateFixture = { _ in TranslationResult(text: "Hola\n¿Cómo estás?", source: "en") }
    }
    panel.model.query = "translate"
    let host = NSHostingView(rootView: LauncherView(model: panel.model, agents: panel.model.agents).background(Color(nsColor: .windowBackgroundColor)))
    destinationWindow = NSWindow(contentRect: NSRect(origin: .zero, size: LauncherPanel.size), styleMask: [.titled, .closable], backing: .buffered, defer: false)
    destinationWindow?.title = "Volant Translation Preview"
    destinationWindow?.contentView = host
    destinationWindow?.center()
    destinationWindow?.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
} else if CommandLine.arguments.contains("--core") || CommandLine.arguments.contains("--render-core") {
    panel.model.query = "caffeinate"
    let host = NSHostingView(rootView: LauncherView(model: panel.model, agents: panel.model.agents).background(Color(nsColor: .windowBackgroundColor)))
    destinationWindow = NSWindow(contentRect: NSRect(origin: .zero, size: LauncherPanel.size), styleMask: [.titled, .closable], backing: .buffered, defer: false)
    destinationWindow?.title = "Volant Core Commands Preview"
    destinationWindow?.contentView = host
    destinationWindow?.center()
    destinationWindow?.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
} else if CommandLine.arguments.contains("--snap") {
    _ = NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { _ in
        print("Snap fixture position: \(panel.frame.origin)"); fflush(stdout)
    }
    // Retain this isolated fixture when computer-use inspection shifts app focus.
    // No connectivity operation is started; ordinary blur is tested in check-launcher.
    panel.model.connectivityBusy = true
    DispatchQueue.main.async {
        app.activate(ignoringOtherApps: true)
        panel.toggle()
        panel.setQuery("Calculator")
    }
} else if CommandLine.arguments.contains("--destinations") {
    panel.model.query = "settings login"
    let host = NSHostingView(rootView: LauncherView(model: panel.model, agents: panel.model.agents).background(Color(nsColor: .windowBackgroundColor)))
    destinationWindow = NSWindow(contentRect: NSRect(origin: .zero, size: LauncherPanel.size), styleMask: [.titled, .closable], backing: .buffered, defer: false)
    destinationWindow?.title = "Settings Destination Preview"
    destinationWindow?.contentView = host
    destinationWindow?.center()
    destinationWindow?.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
} else if !CommandLine.arguments.contains("--render") {
    controller.showWindow(nil)
    app.activate(ignoringOtherApps: true)
}
print("Settings preview ready; isolated config: \(configURL.path)")
fflush(stdout)
if CommandLine.arguments.contains("--menu") {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
        statusItem.menu?.popUp(positioning: nil, at: NSPoint(x: 40, y: 100), in: controller.window?.contentView)
    }
}
if CommandLine.arguments.contains("--render-dictionary") {
    Task { @MainActor in
        for scale in [1.0, 0.8] {
            LauncherPanel.scale = scale
            destinationWindow?.contentView = NSHostingView(rootView: LauncherView(model: panel.model, agents: panel.model.agents).background(Color(nsColor: .windowBackgroundColor)))
            destinationWindow?.setContentSize(LauncherPanel.size)
            for theme in ["light", "dark"] {
                app.appearance = NSAppearance(named: theme == "dark" ? .darkAqua : .aqua)
                destinationWindow?.appearance = app.appearance
                for (name, term) in [("empty", ""), ("result", "serendipity"), ("missing", "missing"), ("error", "error"), ("limit", String(repeating: "a", count: 257))] {
                    panel.model.dictionary.input = term
                    try! await Task.sleep(for: .milliseconds(300))
                    precondition(name != "result" || panel.model.dictionary.entry != nil)
                    precondition(name != "error" || panel.model.dictionary.failed)
                    let view = destinationWindow!.contentView!
                    view.layoutSubtreeIfNeeded()
                    let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                    view.cacheDisplay(in: view.bounds, to: bitmap)
                    try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "/tmp/volant-dictionary-\(name)-\(theme)\(scale == 1 ? "" : "-small").png"))
                }
            }
        }
        NSApp.terminate(nil)
    }
}
if CommandLine.arguments.contains("--render-translation") {
    Task { @MainActor in
        for scale in [1.0, 0.8] {
        LauncherPanel.scale = scale
        destinationWindow?.contentView = NSHostingView(rootView: LauncherView(model: panel.model, agents: panel.model.agents).background(Color(nsColor: .windowBackgroundColor)))
        destinationWindow?.setContentSize(LauncherPanel.size)
        for theme in ["light", "dark"] {
            app.appearance = NSAppearance(named: theme == "dark" ? .darkAqua : .aqua)
            destinationWindow?.appearance = app.appearance
            for name in ["empty", "result", "unsupported", "caffeinate"] {
                previewCaffeinate.stop()
                if name == "caffeinate" { previewCaffeinate.perform(CaffeinateCommand(minutes: 30, display: false, stop: false)) }
                let translator = panel.model.translation
                translator.clear()
                if name != "empty" {
                    translator.text = "Hello\nHow are you?"
                    translator.target = "es"
                    translator.availability = { _ in name == "unsupported" ? .unsupported : .installed }
                    translator.start()
                }
                try! await Task.sleep(for: .milliseconds(400))
                precondition(name != "result" || !translator.output.isEmpty, "Translation result fixture must complete before capture")
                precondition(name != "unsupported" || translator.pairState == .unsupported, "Unsupported fixture must settle before capture")
                let view = destinationWindow!.contentView!
                view.layoutSubtreeIfNeeded()
                let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                view.cacheDisplay(in: view.bounds, to: bitmap)
                try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "/tmp/volant-translation-\(name)-\(theme)\(scale == 1 ? "" : "-small").png"))
            }
        }
        }
        NSApp.terminate(nil)
    }
}
if CommandLine.arguments.contains("--render-core") {
    DispatchQueue.main.async {
        for theme in ["light", "dark"] {
            app.appearance = NSAppearance(named: theme == "dark" ? .darkAqua : .aqua)
            destinationWindow?.appearance = app.appearance
            for (name, query) in [("commands", ""), ("caffeinate", "caffeinate"), ("active", "caffeinate 30m"), ("emoji", ":"), ("emoji-search", ":cat"), ("emoji-empty", ":nonexistent-fixture-emoji")] {
                if name == "active" { previewCaffeinate.perform(CaffeinateCommand.parse(query)[0]) }
                else { previewCaffeinate.stop() }
                panel.model.query = query
                if query.isEmpty { panel.model.reset() }
                RunLoop.main.run(until: Date().addingTimeInterval(0.25))
                let view = destinationWindow!.contentView!
                view.layoutSubtreeIfNeeded()
                let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                view.cacheDisplay(in: view.bounds, to: bitmap)
                try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "/tmp/volant-branded-\(name)-\(theme).png"))
                print("Rendered core \(name) \(theme)")
            }
        }
        app.terminate(nil)
    }
}
if CommandLine.arguments.contains("--render") {
    DispatchQueue.main.async {
        let output = URL(fileURLWithPath: "/tmp/volant-settings-renders")
        try! FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        // Offscreen caching draws the glass sidebar selection as a black capsule, so renders come from the
        // window server. An app may capture its own windows without Screen Recording; the symbol is looked up
        // at runtime because it is marked unavailable from macOS 15.
        typealias WindowImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        let windowImage = dlsym(dlopen(nil, RTLD_NOW), "CGWindowListCreateImage").map { unsafeBitCast($0, to: WindowImage.self) }
        controller.window!.orderFrontRegardless()
        func selectionViews(_ view: NSView) -> [NSVisualEffectView] {
            let own = (view as? NSVisualEffectView).flatMap { $0.material == .selection && !$0.isHidden ? [$0] : nil } ?? []
            return own + view.subviews.flatMap(selectionViews)
        }
        func verifySidebarSelection(_ rep: NSBitmapImageRep, window: NSWindow, name: String) {
            let selections = selectionViews(window.contentView!)
            precondition(selections.count == 1, "\(name): expected one sidebar selection, found \(selections.count)")
            let frame = selections[0].convert(selections[0].bounds, to: nil)
            let scale = CGFloat(rep.pixelsWide) / window.frame.width
            func brightness(x: CGFloat, y: CGFloat) -> CGFloat {
                let color = rep.colorAt(x: Int(x * scale), y: Int((window.frame.height - y) * scale))!.usingColorSpace(.deviceRGB)!
                return (color.redComponent + color.greenComponent + color.blueComponent) / 3
            }
            let selected = brightness(x: frame.maxX - 8, y: frame.midY)
            let unselected = brightness(x: frame.maxX - 8, y: frame.minY - frame.height > 0 ? frame.midY - frame.height : frame.midY + frame.height)
            let dark = window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            precondition(selected > (dark ? 0.12 : 0.6), "\(name): sidebar selection draws black (\(selected))")
            precondition(abs(selected - unselected) > 0.02, "\(name): sidebar selection does not stand out (\(selected) vs \(unselected))")
        }
        func capture(_ base: String, selection: Bool = true) {
            let name = base + (language.map { "-" + $0 } ?? "")
            let window = controller.window!
            let view = window.contentView!
            view.layoutSubtreeIfNeeded()
            if let windowImage, let image = windowImage(.null, 1 << 3, UInt32(window.windowNumber), 1 | 8)?.takeRetainedValue() {
                let rep = NSBitmapImageRep(cgImage: image)
                try! rep.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name + ".png"))
                // The selection check samples beside the sidebar's trailing edge assuming a left-to-right
                // window; a right-to-left layout run mirrors the sidebar, so it is checked by eye instead.
                if selection && window.contentView?.userInterfaceLayoutDirection != .rightToLeft { verifySidebarSelection(rep, window: window, name: name) }
            } else {
                let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                view.cacheDisplay(in: view.bounds, to: rep)
                try! rep.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name + ".png"))
                print("No window-server capture for \(name); its sidebar selection is an offscreen artifact")
            }
        }
        // Every control must lie inside the window at its narrowest. A control too wide for the form
        // makes SwiftUI lay the whole page out wider and center it, which pushed the sidebar off the
        // left edge and cut controls on the right (the AI page's segmented control, December 2026).
        func verifyFits(_ name: String) {
            let window = controller.window!
            let bounds = window.contentView!.bounds
            func controls(_ view: NSView) -> [NSView] {
                guard !view.isHiddenOrHasHiddenAncestor else { return [] }
                let own: [NSView] = view is NSControl || view is NSTableView ? [view] : []
                return own + view.subviews.flatMap(controls)
            }
            for control in controls(window.contentView!) {
                let frame = control.convert(control.bounds, to: nil)
                precondition(frame.minX >= bounds.minX - 1 && frame.maxX <= bounds.maxX + 1,
                             "\(name): \(type(of: control)) spans \(Int(frame.minX))–\(Int(frame.maxX)), outside the \(Int(bounds.width))-point window")
                // A push button narrower than its title cuts the title short, as Open Accessibility
                // Settings did beside a long explanation at this width.
                if let button = control as? NSButton, type(of: button) == NSButton.self, !button.title.isEmpty, button.bezelStyle == .push {
                    precondition(button.frame.width + 1 >= button.intrinsicContentSize.width,
                                 "\(name): “\(button.title)” is \(Int(button.frame.width)) points wide but needs \(Int(button.intrinsicContentSize.width))")
                }
            }
        }
        for theme in ["light", "dark"] {
            app.appearance = NSAppearance(named: theme == "dark" ? .darkAqua : .aqua)
            for section in SettingsSection.allCases {
                controller.state.section = section
                controller.window!.setFrame(NSWindow.frameRect(forContentRect: NSRect(x: 100, y: 100, width: 680, height: 500), styleMask: controller.window!.styleMask), display: true)
                RunLoop.main.run(until: Date().addingTimeInterval(0.15))
                let view = controller.window!.contentView!
                view.layoutSubtreeIfNeeded()
                precondition(abs(view.bounds.width - 680) < 1 && abs(view.bounds.height - 500) < 1, "Settings fixture changed size")
                func recorders(_ view: NSView) -> [RecorderButton] {
                    (view as? RecorderButton).map { [$0] } ?? view.subviews.flatMap(recorders)
                }
                if section == .keyboardShortcuts {
                    let event = NSEvent.mouseEvent(with: .mouseMoved, location: .zero, modifierFlags: [], timestamp: 0,
                                                   windowNumber: controller.window!.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!
                    for recorder in recorders(view) where !recorder.value.isEmpty {
                        recorder.mouseEntered(with: event)
                        precondition(recorder.subviews.contains { !$0.isHidden && ($0 as? NSButton)?.toolTip == String(localized: "Remove shortcut") })
                    }
                }
                let sectionName = language == nil ? section.title : "\(section)"
                verifyFits(theme + "-" + sectionName)
                capture(theme + "-" + sectionName)
                print("Rendered \(theme) \(sectionName): \(view.bounds.size)")
                if section == .data || section == .appearance || section == .extensions || section == .yourVolant || section == .ai {
                    func scrollViews(_ view: NSView) -> [NSScrollView] {
                        (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews)
                    }
                    let rightToLeft = view.userInterfaceLayoutDirection == .rightToLeft
                    for scroll in scrollViews(view) where rightToLeft ? scroll.convert(scroll.bounds, to: nil).maxX < view.bounds.width - 200 : scroll.convert(scroll.bounds, to: nil).minX > 200 {
                        guard let document = scroll.documentView else { continue }
                        document.scroll(NSPoint(x: 0, y: document.isFlipped ? document.bounds.height : 0))
                    }
                    RunLoop.main.run(until: Date().addingTimeInterval(0.15))
                    capture(theme + "-" + sectionName + "-bottom")
                }
            }
        }
        // The sidebar search for "focus": the sections it matches and, under each, the settings whose
        // names matched. The text goes in through the field editor, as typing does. The open section,
        // General, isn't among the matches, so no sidebar row is selected.
        for theme in ["light", "dark"] {
            app.appearance = NSAppearance(named: theme == "dark" ? .darkAqua : .aqua)
            controller.state.section = .general
            func fields(_ view: NSView) -> [NSTextField] {
                (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
            }
            guard let field = fields(controller.window!.contentView!).first(where: { $0.isEditable && $0.convert($0.bounds, to: nil).maxX < 240 }) else {
                print("No sidebar search field to render"); break
            }
            controller.window!.makeFirstResponder(field)
            field.currentEditor()?.insertText("focus")
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            verifyFits(theme + "-search-results")
            capture(theme + "-search-results", selection: false)
            field.currentEditor()?.selectAll(nil)
            field.currentEditor()?.deleteBackward(nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            print("Rendered \(theme) sidebar search")
        }
        // A search match opening its setting: "close matches" lists Also fix close matches under
        // Dictation, and choosing it opens Dictation scrolled to that switch, lit for a moment. The
        // capture is taken while the highlight shows.
        for theme in ["light", "dark"] {
            app.appearance = NSAppearance(named: theme == "dark" ? .darkAqua : .aqua)
            controller.state.section = .general
            func fields(_ view: NSView) -> [NSTextField] {
                (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
            }
            guard let field = fields(controller.window!.contentView!).first(where: { $0.isEditable && $0.convert($0.bounds, to: nil).maxX < 240 }) else {
                print("No sidebar search field to render"); break
            }
            controller.window!.makeFirstResponder(field)
            let term = SettingAnchor.closeMatches.title
            field.currentEditor()?.insertText(term)
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            precondition(SettingsSection.dictation.matchingSettings(term) == [.closeMatches], "\(term) should match one Dictation setting")
            controller.state.open(.dictation, at: .closeMatches)
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            verifyFits(theme + "-search-highlight")
            capture(theme + "-search-highlight")
            field.currentEditor()?.selectAll(nil)
            field.currentEditor()?.deleteBackward(nil)
            controller.state.highlight = nil
            RunLoop.main.run(until: Date().addingTimeInterval(2.4))
            // Clearing the search keeps Dictation open, its sidebar row must still show selected, and
            // the highlight has faded.
            capture(theme + "-search-cleared")
            controller.state.section = .general
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            print("Rendered \(theme) search highlight")
        }
        // Dictation output states, with the fake input host: typing chosen but not allowed, allowed,
        // and copying again after typing was turned off. No helper runs and nothing prompts.
        for theme in ["light", "dark"] {
            app.appearance = NSAppearance(named: theme == "dark" ? .darkAqua : .aqua)
            controller.state.section = .dictation
            for (name, output, trusted) in [("typing-not-allowed", DictationOutput.type, false), ("typing-allowed", .type, true), ("copy-after-typing", .copy, true)] {
                previewInputHost.trusted = trusted
                try! Preferences.updateDictationOutput(output, at: configURL)
                controller.refresh(try! JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL)), apps: apps)
                dictationAccess.chose(output)
                RunLoop.main.run(until: Date().addingTimeInterval(0.3))
                capture(theme + "-Dictation-" + name)
                print("Rendered \(theme) Dictation \(name)")
            }
        }
        // Search Menu Items in Search, with the fake input host: off, on but not allowed, and on and
        // allowed, scrolled to the section at the bottom. No helper runs and nothing prompts.
        for theme in ["light", "dark"] {
            app.appearance = NSAppearance(named: theme == "dark" ? .darkAqua : .aqua)
            controller.state.section = .search
            for (name, enabled, trusted) in [("menu-items-off", false, false), ("menu-items-not-allowed", true, false), ("menu-items-allowed", true, true)] {
                previewInputHost.trusted = trusted
                try! Preferences.updateBoolean("searchMenuItems", value: enabled, at: configURL)
                controller.refresh(try! JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL)), apps: apps)
                menuItemsAccess.chose(enabled)
                RunLoop.main.run(until: Date().addingTimeInterval(0.3))
                func scrollViews(_ view: NSView) -> [NSScrollView] {
                    (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews)
                }
                let view = controller.window!.contentView!
                for scroll in scrollViews(view) where scroll.convert(scroll.bounds, to: nil).minX > 200 {
                    guard let document = scroll.documentView else { continue }
                    document.scroll(NSPoint(x: 0, y: document.isFlipped ? document.bounds.height : 0))
                }
                let deadline = Date().addingTimeInterval(2)
                repeat { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) } while menuItemsAccess.state == .checking && Date() < deadline
                RunLoop.main.run(until: Date().addingTimeInterval(0.3))
                precondition(!enabled || menuItemsAccess.state == (trusted ? .allowed : .notAllowed), "Search Menu Items shows \(menuItemsAccess.state)")
                capture(theme + "-Search-" + name)
                print("Rendered \(theme) Search \(name)")
            }
        }
        try! Preferences.updateBoolean("searchMenuItems", value: false, at: configURL)
        controller.refresh(try! JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL)), apps: apps)
        // Connected Apps, turned on, with fictional connected apps (one disconnected). The section is
        // taller than this window, so it is drawn on its own, in Settings' form style. Nothing listens:
        // the preview has no MCP listener.
        let mcpOff = try! JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL)).mcpServer
        let mcpOn = MCPPreferences(enabled: true, writesNotes: true, controlsFocus: true, sharesClipboard: true, alwaysAllowed: ["claude-code/search_clipboard"],
                                   knownClients: ["claude-code", "cursor"], disconnectedClients: ["cursor"])
        try! Preferences.updateMCPServer(mcpOn, expected: mcpOff, at: configURL)
        for theme in ["light", "dark"] {
            let section = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 620, height: 1000), styleMask: [.titled], backing: .buffered, defer: false)
            app.appearance = NSAppearance(named: theme == "dark" ? .darkAqua : .aqua)
            section.appearance = app.appearance
            section.contentView = NSHostingView(rootView: ThemedRoot(paletteText: false) {
                Form { MCPSettingsSection(configURL: configURL, onChange: {}) }.formStyle(.settings)
                    .background(Color(nsColor: .windowBackgroundColor))
            })
            section.orderFront(nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            let view = section.contentView!
            view.layoutSubtreeIfNeeded()
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            try! rep.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(theme + "-AI-connected-apps.png"))
            section.orderOut(nil)
            print("Rendered \(theme) AI connected apps")
        }
        try! Preferences.updateMCPServer(mcpOff, expected: mcpOn, at: configURL)
        // The approval prompt for a fictional clipboard search, drawn on its own. Nothing runs a tool.
        let approvals = MCPApprovals()
        approvals.show = { _ in }
        approvals.hide = { _ in }
        approvals.showForFixture(client: "claude-code", tool: "search_clipboard", summary: "Search your clipboard history for “invoice”")
        for theme in ["light", "dark"] {
            app.appearance = NSAppearance(named: theme == "dark" ? .darkAqua : .aqua)
            let prompt = NSWindow(contentRect: NSRect(x: 100, y: 100, width: MCPApprovalPanel.width + 40, height: 180), styleMask: [.titled], backing: .buffered, defer: false)
            prompt.appearance = app.appearance
            prompt.contentView = NSHostingView(rootView: ThemedRoot(paletteText: false) {
                MCPApprovalView(approvals: approvals).padding(20).background(Color(nsColor: .windowBackgroundColor))
            })
            prompt.orderFront(nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            let view = prompt.contentView!
            view.layoutSubtreeIfNeeded()
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            try! rep.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(theme + "-AI-approval-prompt.png"))
            prompt.orderOut(nil)
            print("Rendered \(theme) AI approval prompt")
        }
        for (colorTheme, mode) in [("volant", Appearance.Theme.light), ("catppuccin-mocha", .dark), ("rose-pine-dawn", .light)] {
            ThemeStore.shared.apply(Appearance(theme: mode, colorTheme: colorTheme))
            controller.state.section = .appearance
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            capture("theme-" + colorTheme + "-Appearance")
            print("Rendered Appearance in \(colorTheme)")
        }
        let imported = try! RaycastTheme.parse("raycast://theme?name=Harbor%20Night&appearance=dark&colors=%23101418,%230C1014,%23E8ECF0,%232A3440,%237A8490,%23F06060,%23F09050,%23E8C860,%2370C080,%236CA8F0,%23A890F0,%23E080C8")
        let before = try! JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL)).appearance
        try! Preferences.saveCustomTheme(imported.customTheme, select: true, expected: before, at: configURL)
        let withImport = try! JSONDecoder().decode(Preferences.self, from: Data(contentsOf: configURL))
        controller.refresh(withImport, apps: apps)
        ThemeStore.shared.apply(withImport.appearance)
        controller.state.section = .appearance
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        let importedView = controller.window!.contentView!
        func allScrollViews(_ view: NSView) -> [NSScrollView] {
            (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(allScrollViews)
        }
        for scroll in allScrollViews(importedView) where scroll.convert(scroll.bounds, to: nil).minX > 200 {
            guard let document = scroll.documentView else { continue }
            document.scroll(NSPoint(x: 0, y: document.isFlipped ? document.bounds.height * 0.45 : document.bounds.height * 0.55))
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        capture("theme-imported-Appearance")
        print("Rendered Appearance with an imported theme")
        app.terminate(nil)
    }
}
app.run()
