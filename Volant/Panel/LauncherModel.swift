import AppKit
import Combine
import ImageIO
import OSLog
import VolantCore

enum LauncherAction {
    case settings
    case widgetSettings
    case extensionSettings
    case ai, aiSettings
    case reloadConfig
    case editApp(AppEntry)
    case agents
    case rexOverview
    case open(String)
    case create(String)
    case confetti
    case camera
    case systemAction(SystemAction)
    /// Settings › Search, where Search Menu Items is turned on.
    case menuItemsSettings
    case checkForUpdates, whatsNew, about, quit
    case welcome
    case fileShelf
}

/// What the launcher's search field is inside of: a list extension, or one of Volant's own sources.
enum LauncherScope: Hashable {
    case listExtension(InstalledExtension)
    case source(SearchScope)
}

/// Where a query that matched nothing can go next, offered in place of a bare "No results": the
/// sources the everyday search leaves out (notes, clipboard history), AI Chat, and the dictionary for
/// a single word. Files and contacts are left out because the everyday search already looked there.
/// A file search on its own that found nothing also offers `everywhere`, the everyday search.
enum FallbackSearch: String, CaseIterable, Hashable {
    case everywhere, notes, clipboard, aiChat, define

    /// The fallbacks for `text`: Define only for a single word, AI Chat only where Tab would open it,
    /// and Search Everywhere only after a file search on its own.
    static func choices(for text: String, aiChat: Bool, everywhere: Bool = false) -> [FallbackSearch] {
        let words = text.split(whereSeparator: \.isWhitespace)
        return allCases.filter { choice in
            switch choice {
            case .everywhere: return everywhere
            case .aiChat: return aiChat
            case .define: return words.count == 1 && words[0].contains(where: \.isLetter)
            default: return true
            }
        }
    }
}

enum ResultRow: Identifiable, Hashable {
    case core(CoreCommand)
    /// Somewhere to take a query that matched nothing, carrying the typed text.
    case fallback(FallbackSearch, String)
    case systemAction(SystemAction)
    /// Appearance or menu bar hiding, with its current state when it could be read.
    case systemToggle(SystemToggle, on: Bool?)
    /// A setting another app saved in its preferences, listed only when its saved state is known.
    case appSetting(AppSettingToggle, on: Bool)
    /// The last color picked from the screen, in one format.
    case pickedColor(PickedColor, PickedColor.Format)
    /// Opens the loupe again, listed after the picked color's formats.
    case pickAnotherColor
    /// Opens the Privacy & Security pane a refused command needs.
    case privacySettings(PrivacyPane)
    case appleShortcut(AppleShortcut)
    case server(ListeningServer)
    /// A linked git worktree, with its label and second line worked out when the rows are built.
    case worktree(Worktree, label: String, detail: String)
    /// A menu item of the app that was in front, for Search Menu Items.
    case menuItem(MenuItemEntry)
    /// Search Menu Items while its switch is off: opens the setting.
    case menuItemsOff
    case caffeinate(CaffeinateCommand)
    /// A Focus row and its subtitle, worked out when the rows are built.
    case focus(FocusRow, detail: String)
    /// A Break row and its subtitle, worked out when the rows are built.
    case breaks(BreakRow, detail: String)
    case systemSettings(SystemSettingsDestination)
    case settings
    case reloadConfig
    case connectivity(ConnectivityItem)
    case audioRoute(AudioRoute)
    case volume(VolumeCommand, detail: String)
    case agents
    /// Installed extensions with newer versions in the catalog this Mac last accepted, named for the row.
    case extensionUpdates(String)
    /// A newer Volant that Sparkle's scheduled check found and left to the launcher, named by version.
    case appUpdate(String)
    case agentSession(AgentSession)
    case herdrMachine(HerdrMachine?, enabled: Bool, busy: Bool)
    case rexPane(RexPane)
    case rexOverview
    case snippet(Snippet)
    case emoji(EmojiEntry)
    case quicklink(Quicklink, query: String)
    case extensionRun(InstalledExtension, input: String)
    case extensionResult(String)
    case extensionItem(ExtensionItem, source: InstalledExtension)
    /// The weather command's card, or the reason it has none, for `weather` or `weather <place>`.
    case weather(WeatherQuery, WeatherStore.Answer)
    case note(Note)
    case newNote(String)
    case calculation(CalculationAnswer, slot: Int)
    case app(AppEntry)
    case file(FileEntry)
    case contact(ContactEntry)
    case event(EventEntry)
    case clip(ClipEntry), queuedClip(ClipEntry, position: Int), pasteQueue(PasteQueueAction)

    var id: String {
        switch self {
        case .appleShortcut(let shortcut): return "apple-shortcut:" + shortcut.id
        case .server(let server): return "server:" + server.id
        case .worktree(let item, _, _): return "worktree:" + item.id
        case .menuItem(let entry): return "menu-item:" + entry.item.id
        case .menuItemsOff: return "command:menu-items-off"
        case .core(let command): return "core:" + command.rawValue
        case .fallback(let choice, _): return "fallback:" + choice.rawValue
        case .systemAction(let action): return "system-action:" + action.rawValue
        case .systemToggle(let toggle, _): return "system-toggle:" + toggle.rawValue
        case .appSetting(let toggle, _): return "app-setting:" + toggle.rawValue
        case .pickedColor(_, let format): return "picked-color:" + format.rawValue
        case .pickAnotherColor: return "picked-color:another"
        case .privacySettings(let pane): return "privacy:" + pane.rawValue
        case .caffeinate(let command): return "caffeinate:" + command.id
        case .focus(let row, _): return "focus:" + row.id
        case .breaks(let row, _): return "break:" + row.id
        case .agentSession(let session): return "agent:" + session.id
        case .herdrMachine(let machine, _, _): return "herdr-machine:" + (machine?.id ?? "local")
        case .rexPane(let pane): return "rex:" + pane.id
        case .rexOverview: return "command:rex-overview"
        case .connectivity(let item): return item.id
        case .audioRoute(let route): return "audio:" + route.id
        case .volume(let command, _): return "volume:" + command.id
        case .systemSettings(let pane): return "system-settings:" + pane.id
        case .settings: return "command:settings"
        case .reloadConfig: return "command:reload"
        case .agents: return "command:agents"
        case .extensionUpdates: return "command:extension-updates"
        case .appUpdate: return "command:app-update"
        case .calculation(_, let slot): return "calc:\(slot)"
        case .app(let a): return "app:\(a.id)"
        case .file(let f): return "file:\(f.id)"
        case .contact(let c): return "contact:\(c.id)"
        case .event(let e): return "event:\(e.id)"
        case .clip(let c): return "clip:\(c.id)"
        case .queuedClip(let c, _): return "queued:\(c.id)"
        case .pasteQueue(let action): return "paste-queue:" + action.rawValue
        case .note(let n): return "note:\(n.id)"
        case .newNote(let t): return "newnote:\(t)"
        case .extensionRun(let e, let i): return "ext:\(e.id):\(i)"
        case .extensionResult(let s): return "extresult:\(s)"
        case .extensionItem(let item, let source): return "extitem:\(source.id):\(item.url ?? item.title)"
        case .weather(let query, _): return "weather:" + query.key
        case .snippet(let s): return "snip:\(s.name.utf8.count):\(s.name)\(s.keyword.utf8.count):\(s.keyword)\(s.body)"
        case .emoji(let e): return "emoji:\(e.symbol)"
        case .quicklink(let q, let t): return "ql:\(q.name):\(t)"
        }
    }

    /// The title a row is matched by when past use can put it ahead of other kinds, or nil when it can't.
    /// Restart, Shut Down and Log Out never move up this way, so habit can't put them under Return.
    var favoriteTitle: String? {
        switch self {
        case .app(let app): return app.name
        case .core(let command): return command.title
        case .systemAction(let action): return [.restart, .shutDown, .logOut].contains(action) ? nil : action.title
        case .systemToggle(let toggle, _): return toggle.title
        case .appSetting(let toggle, _): return toggle.title
        case .systemSettings(let pane): return pane.title
        default: return nil
        }
    }

    /// Right-aligned kind label, as in Raycast's "Application" / "Command" column.
    var kind: String {
        switch self {
        case .appleShortcut: return String(localized: "Apple Shortcut", comment: "Result row kind label")
        case .server(let server):
            return server.exposed ? String(localized: "Network", comment: "Server row label: other machines can connect")
                : String(localized: "Local", comment: "Server row label: only this Mac can connect")
        case .worktree(_, let label, _): return label
        case .menuItem(let entry): return entry.item.shortcut?.display ?? String(localized: "Menu Item", comment: "Result row kind label for a menu item without a keyboard shortcut")
        case .core, .caffeinate, .focus, .breaks, .systemAction, .systemToggle, .appSetting, .menuItemsOff, .fallback: return String(localized: "Command", comment: "Result row kind label")
        case .pickedColor: return String(localized: "Color", comment: "Result row kind label: a color picked from the screen")
        case .pickAnotherColor: return String(localized: "Command", comment: "Result row kind label")
        case .privacySettings: return String(localized: "System Settings", comment: "Result row kind label")
        case .agentSession(let session): return session.status
        case .herdrMachine(_, let enabled, _): return enabled ? String(localized: "Enabled", comment: "Result row kind label: a Herdr machine that is on") : String(localized: "Disabled", comment: "Result row kind label: a Herdr machine that is off")
        case .rexPane(let pane): return pane.state.title
        case .rexOverview: return String(localized: "Command", comment: "Result row kind label")
        case .connectivity: return String(localized: "Connectivity", comment: "Result row kind label")
        case .audioRoute(let route): return route.current ? String(localized: "Current", comment: "Result row kind label: the audio device in use") : String(localized: "Device", comment: "Result row kind label: an audio device")
        case .volume: return String(localized: "System", comment: "Result row kind label")
        case .systemSettings: return String(localized: "System Settings", comment: "Result row kind label")
        case .settings, .reloadConfig: return String(localized: "Command", comment: "Result row kind label")
        case .agents: return String(localized: "Command", comment: "Result row kind label")
        case .extensionUpdates: return String(localized: "Extensions", comment: "Result row kind label")
        case .appUpdate: return "Volant"
        case .calculation: return String(localized: "Calculation", comment: "Result row kind label")
        case .app: return String(localized: "Application", comment: "Result row kind label")
        case .file: return String(localized: "File", comment: "Result row kind label")
        case .contact: return String(localized: "Contact", comment: "Result row kind label")
        case .event: return String(localized: "Event", comment: "Result row kind label")
        case .clip, .queuedClip: return String(localized: "Clipboard", comment: "Result row kind label")
        case .pasteQueue: return String(localized: "Command", comment: "Result row kind label")
        case .note, .newNote: return String(localized: "Note", comment: "Result row kind label")
        case .extensionRun: return String(localized: "Extension", comment: "Result row kind label")
        case .extensionResult: return String(localized: "Result", comment: "Result row kind label")
        case .extensionItem(_, let source): return source.name
        case .weather: return String(localized: "Weather", comment: "Result row kind label for the weather card")
        case .snippet: return String(localized: "Snippet", comment: "Result row kind label")
        case .emoji: return String(localized: "Emoji", comment: "Result row kind label")
        case .quicklink: return String(localized: "Quicklink", comment: "Result row kind label")
        }
    }

    var isCoreCommand: Bool {
        switch self {
        case .core, .caffeinate, .focus, .breaks, .settings, .reloadConfig, .agents, .volume, .audioRoute, .connectivity, .systemSettings, .systemAction, .systemToggle, .appSetting, .pickedColor, .pickAnotherColor, .privacySettings, .menuItemsOff: return true
        default: return false
        }
    }

    /// Footer label for return.
    var primaryAction: String {
        switch self {
        case .appleShortcut: return String(localized: "Run Shortcut", comment: "Footer and Actions label for Return")
        case .server: return String(localized: "Open in Browser", comment: "Footer and Actions label for Return on a server row")
        case .worktree(let item, _, _): return item.stale ? String(localized: "Copy Path", comment: "Footer label for Return on a stale worktree row")
            : String(localized: "Reveal in Finder", comment: "Footer label for Return on a worktree row")
        case .menuItem(let entry): return entry.item.enabled ? String(localized: "Choose Menu Item", comment: "Footer label for Return on a menu item row")
            : String(localized: "Not Available Now", comment: "Footer label for Return on a disabled menu item row")
        case .menuItemsOff: return String(localized: "Open Settings", comment: "Footer and Actions label for Return")
        case .core: return String(localized: "Open Command", comment: "Footer and Actions label for Return")
        case .fallback(let choice, _):
            switch choice {
            case .everywhere, .notes, .clipboard: return String(localized: "Search", comment: "Footer label for Return on a row that searches notes or clipboard history for the typed text")
            case .aiChat: return String(localized: "Ask AI Chat", comment: "Footer label for Return on the row that opens AI Chat with the typed text")
            case .define: return String(localized: "Look Up", comment: "Footer label for Return on the row that looks the typed word up in the dictionary")
            }
        case .systemAction(let action): return action.title.replacingOccurrences(of: "…", with: "")
        case .systemToggle(let toggle, let on): return toggle.actionTitle(on: on)
        case .appSetting(let toggle, let on): return toggle.actionTitle(on: on)
        case .pickedColor(_, let format): return String(localized: "Copy as \(format.label, format: .verbatim)", comment: "Footer and Actions label for Return on a picked color; the value is a format such as HEX or RGB")
        case .pickAnotherColor: return String(localized: "Pick Color", comment: "Footer and Actions label for Return on Pick Another Color")
        case .privacySettings: return String(localized: "Open Settings", comment: "Footer and Actions label for Return")
        case .caffeinate(let command): return command.stop ? String(localized: "Stop", comment: "Footer label for Return: stop Caffeinate") : String(localized: "Start", comment: "Footer label for Return: start Caffeinate")
        case .focus(let row, _): return row.primaryAction
        case .breaks(let row, _): return row.primaryAction
        case .agentSession: return String(localized: "Focus in Herdr", comment: "Footer and Actions label for Return")
        case .herdrMachine(let machine, let enabled, let busy):
            if busy { return String(localized: "Working…", comment: "Footer and Actions label for Return") }
            guard machine != nil else { return String(localized: "Always on", comment: "Footer and Actions label for Return") }
            return enabled ? String(localized: "Disable Machine", comment: "Footer label for Return on a Herdr machine row") : String(localized: "Enable Machine", comment: "Footer label for Return on a Herdr machine row")
        case .rexPane: return String(localized: "Focus in Rex", comment: "Footer and Actions label for Return")
        case .rexOverview: return String(localized: "Open Overview", comment: "Footer and Actions label for Return")
        case .connectivity(let item):
            if case .wifi(let network) = item { return network.current ? String(localized: "Connected", comment: "Footer label for Return on the current Wi-Fi network") : String(localized: "Join Network", comment: "Footer label for Return on a Wi-Fi network") }
            if case .refresh = item { return String(localized: "Refresh", comment: "Footer and Actions label for Return") }
            return String(localized: "Open Settings", comment: "Footer and Actions label for Return")
        case .audioRoute(let route): return route.current ? String(localized: "Keep Current Device", comment: "Footer label for Return on the audio device in use")
            : (route.direction == .output ? String(localized: "Use as Output", comment: "Footer label for Return on an audio output device") : String(localized: "Use as Input", comment: "Footer label for Return on an audio input device"))
        case .volume: return String(localized: "Apply", comment: "Footer and Actions label for Return")
        case .settings, .systemSettings: return String(localized: "Open Settings", comment: "Footer and Actions label for Return")
        case .reloadConfig: return String(localized: "Reload Configuration", comment: "Footer and Actions label for Return")
        case .agents: return String(localized: "Open Agents", comment: "Footer and Actions label for Return")
        case .extensionUpdates: return String(localized: "Open Extension Settings", comment: "Footer and Actions label for Return")
        case .appUpdate: return String(localized: "Update Volant", comment: "Footer and Actions label for Return on the Volant update row: opens the update window")
        case .calculation: return String(localized: "Copy Result", comment: "Footer and Actions label for Return")
        case .app: return String(localized: "Open Application", comment: "Footer and Actions label for Return")
        case .file: return String(localized: "Open File", comment: "Footer and Actions label for Return")
        case .contact(let c): return c.primaryField?.copyTitle ?? String(localized: "Open Contact", comment: "Footer and Actions label for Return")
        case .event(let e): return e.joinURL != nil ? String(localized: "Join Meeting", comment: "Footer and Actions label for Return") : String(localized: "Open Calendar", comment: "Footer and Actions label for Return")
        case .clip, .queuedClip: return String(localized: "Copy to Clipboard", comment: "Footer and Actions label for Return")
        case .pasteQueue(let action): return action.title
        case .note: return String(localized: "Open Note", comment: "Footer and Actions label for Return")
        case .newNote: return String(localized: "Create Note", comment: "Footer and Actions label for Return")
        case .extensionRun(let ext, _): return ext.communityBlocked ? String(localized: "Open Extension Settings", comment: "Footer and Actions label for Return") : (ext.enabled ? String(localized: "Run Extension", comment: "Footer and Actions label for Return") : String(localized: "Enable and Run…", comment: "Footer and Actions label for Return"))
        case .extensionResult: return String(localized: "Copy Result", comment: "Footer and Actions label for Return")
        case .extensionItem(let item, _):
            if item.returnCopies, let copy = item.copy { return copy.displayTitle }
            if item.forecast != nil && item.url == nil { return String(localized: "Open Weather", comment: "Footer and Actions label for Return on the weather card: opens Apple's Weather app") }
            return item.url == nil ? String(localized: "Copy Title", comment: "Footer and Actions label for Return") : String(localized: "Open Link", comment: "Footer and Actions label for Return")
        case .weather: return String(localized: "Open Weather", comment: "Footer and Actions label for Return on the weather card: opens Apple's Weather app")
        case .snippet: return String(localized: "Copy Snippet", comment: "Footer and Actions label for Return")
        case .emoji: return String(localized: "Copy Emoji", comment: "Footer and Actions label for Return")
        case .quicklink: return String(localized: "Open Link", comment: "Footer and Actions label for Return")
        }
    }

    /// Footer label for command-return, when a secondary action exists.
    var secondaryAction: String? {
        switch self {
        case .file: return String(localized: "Reveal in Finder", comment: "Footer label for Command-Return")
        case .app: return String(localized: "Reveal in Finder", comment: "Footer label for Command-Return")
        case .server: return String(localized: "Copy URL", comment: "Footer label for Command-Return on a server row")
        case .worktree(let item, _, _): return item.stale ? nil : String(localized: "Copy Path", comment: "Footer label for Command-Return on a worktree row")
        case .contact(let c): return c.secondaryField?.copyTitle
        case .clip: return LauncherItemAction.queueClip.title
        case .queuedClip: return LauncherItemAction.removeQueued.title
        case .calculation: return String(localized: "Use Answer", comment: "Footer label for Command-Return: put the calculator answer in the search field")
        case .extensionItem(let item, _): return item.secondaryURL == nil ? nil : (item.secondaryTitle ?? String(localized: "Open Second Link", comment: "Footer label for Command-Return"))
        default: return nil
        }
    }
}

struct ResultSection: Identifiable, Equatable {
    let title: String
    let rows: [ResultRow]
    /// Whether rows show their kind at the end. Off where the title already says what every row is,
    /// such as Try and the places offered after a search that matched nothing.
    var showsKinds = true
    var id: String { title }

    /// Titles the launcher also finds sections by, so building and finding use the same text.
    static let calculatorTitle = String(localized: "Calculator", comment: "Launcher section title for calculator answers")
    static let appleShortcutsTitle = String(localized: "Apple Shortcuts", comment: "Launcher section title for shortcuts from the Shortcuts app")
    static let pickedColorTitle = String(localized: "Picked Color", comment: "Launcher section title for the color picked from the screen")
}

/// What a result row draws besides its own payload: the selected identity, the current row for
/// each identity, contact thumbnails and cached icons. Rows observe this instead of the whole
/// launcher model, so notices, footer feedback and focus requests do not redraw every row, while
/// lazily created rows still observe selection directly.
final class LauncherRowState: ObservableObject {
    @Published fileprivate(set) var selectedID: String?
    @Published fileprivate(set) var rowsByID: [String: ResultRow] = [:]
    /// Rows in a section whose title already says what they are, so they leave out their kind label.
    @Published fileprivate(set) var kindlessIDs: Set<String> = []
    @Published fileprivate(set) var contactImages: [String: NSImage] = [:]
    /// Image previews for list extension rows; only rows that carry an image observe it.
    let extensionImages = ExtensionRowImages()
    /// Whether a weather card shows the week rather than today's hours, until the launcher is dismissed.
    @Published private(set) var forecastShowsWeek = false
    private let icons: IconCache
    private let clipImages = NSCache<NSNumber, NSImage>()

    /// Chooses the weather card's Today or This Week strip.
    func setForecastShowsWeek(_ week: Bool) {
        if forecastShowsWeek != week { forecastShowsWeek = week }
    }

    /// Uses the icon cache shared with Settings unless a test supplies its own.
    init(icons: IconCache = .shared) {
        self.icons = icons
        clipImages.countLimit = 32
    }

    /// Finder's icon for a path, fetched once. A fresh NSImage on every redraw would make SwiftUI
    /// treat each row as changed and refetch icons on every keystroke and arrow press.
    func icon(forFile path: String) -> NSImage { icons.icon(forFile: path) }

    /// A clipboard image's row thumbnail, decoded once per entry rather than on every redraw. Rows
    /// draw it at 24 points, so it is downsampled to `thumbnailPixels` and keeps no reference to
    /// the decrypted image bytes; `NSImage(data:)` would hold both the bytes and a full-size decode.
    func image(for clip: ClipEntry) -> NSImage? {
        if let cached = clipImages.object(forKey: NSNumber(value: clip.id)) { return cached }
        guard let data = clip.imageData, let image = Self.thumbnail(data) else { return nil }
        clipImages.setObject(image, forKey: NSNumber(value: clip.id))
        return image
    }

    static let thumbnailPixels = 72

    /// A thumbnail at most `thumbnailPixels` on its longer side, or nil if the data is not an image.
    static func thumbnail(_ data: Data) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailPixels
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }

    /// Drops cached icons after the app index changes, since an update can change an app's icon.
    /// The cache is shared, so Settings rows refetch their icons too.
    func clearIcons() { icons.clear() }
}

/// Routes a query. Prefixes force one source: `/` files, `@` contacts, `cal` or `today` agenda, `clip` history.
/// Otherwise results merge: math and units first, then apps, contacts, and files once the query is long enough.
final class LauncherModel: ObservableObject {
    @Published var query: String = "" { didSet { if oldValue != query { showingACP = false; actionTarget = nil; showingAppMenu = false; selectedWidgetID = nil; if !query.isEmpty { closeWidgetGallery() }; refresh() } } }
    private var flattenedRows: [ResultRow] = []
    @Published private var displayedSections: [ResultSection] = []
    var sections: [ResultSection] {
        get { displayedSections }
        set {
            assert(Thread.isMainThread, "Launcher results must update on the main thread")
            var seen = Set<String>()
            var normalized: [ResultSection] = []
            var duplicates = 0
            for section in newValue {
                let unique = section.rows.filter { row in
                    if seen.insert(row.id).inserted { return true }
                    duplicates += 1
                    return false
                }
                guard !unique.isEmpty else { continue }
                if let index = normalized.firstIndex(where: { $0.id == section.id }) {
                    normalized[index] = ResultSection(title: section.title, rows: normalized[index].rows + unique, showsKinds: normalized[index].showsKinds)
                } else { normalized.append(ResultSection(title: section.title, rows: unique, showsKinds: section.showsKinds)) }
            }
            if duplicates > 0 { Logger(subsystem: "com.mysticcoders.volant", category: "Launcher").warning("Duplicate result identities ignored: \(duplicates)") }
            guard normalized != displayedSections else { return }
            flattenedRows = normalized.flatMap(\.rows)
            if let target = actionTarget, !flattenedRows.contains(where: { $0.id == target.id }) { actionTarget = nil }
            displayedSections = normalized
            rowState.rowsByID = Dictionary(flattenedRows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let kindless = Set(normalized.filter { !$0.showsKinds }.flatMap { $0.rows.map(\.id) })
            if rowState.kindlessIDs != kindless { rowState.kindlessIDs = kindless }
            publishSelection()
        }
    }
    let rowState = LauncherRowState()
    @Published var searchFocusRequest = UUID()
    /// The selected row's position. Open Actions close when another row is selected, not when rows arriving
    /// above the same row move it down.
    @Published var selection: Int = 0 { didSet { if oldValue != selection { if actionTarget?.id != selectedRow?.id { actionTarget = nil }; publishSelection() } } }

    private func publishSelection() {
        let id = selectedWidgetID == nil ? selectedRow?.id : nil
        if rowState.selectedID != id { rowState.selectedID = id }
    }
    @Published var actionTarget: ResultRow?
    /// Cards for the widget row above the home results (docs/launcher-widgets.md), kept current by
    /// `widgets` while the launcher is shown; an empty list draws no row.
    @Published var widgetCards: [WidgetCard] = []
    /// The widget card the owner moved to with ↑, which shows its ⌘-number shortcuts. While one is
    /// selected the results show no highlight, so only one thing looks selected.
    @Published var selectedWidgetID: String? { didSet { if oldValue != selectedWidgetID { widgetActionsOpen = false; selectedWidgetItemID = nil; publishSelection() } } }
    /// The row highlighted inside the selected card with ↓ and ↑; nil while the card itself is selected.
    @Published private(set) var selectedWidgetItemID: String?
    /// The selected widget's Actions menu (⌘K).
    @Published var widgetActionsOpen = false
    /// The page each widget card shows, by card identity, while the launcher is open; a card not listed
    /// shows its first page.
    @Published private(set) var widgetPages: [String: Int] = [:]
    /// The selection identity of the Get Started with Widgets row, which sits in the widget row's place.
    static let widgetIntroID = "widget-intro"
    /// The Add Widgets gallery, shown in place of the results.
    @Published private(set) var showingWidgetGallery = false
    /// Previews of the widgets not yet in the row, while the gallery is open.
    @Published private(set) var galleryCards: [WidgetCard] = []
    /// The highlighted preview in the gallery, by position.
    @Published var gallerySelection = 0
    /// The launcher's own menu, opened from the Volant mark in the footer.
    @Published var showingAppMenu = false
    /// Opens a link in the default browser; fixtures and tests record it instead.
    var openURL: (URL) -> Void = { NSWorkspace.shared.open($0) }
    var actionConfigURL: URL = Preferences.configURL
    @Published var actionFeedback: String?
    let dictionary = DictionaryModel()
    var showingDictionary: Bool { DictionaryQuery.term(routedQuery) != nil }
    var showingCatalog: Bool { CatalogQuery.term(routedQuery) != nil }
    let translation = TranslationModel()
    var showingTranslation: Bool { ["translate", "translation", "translator"].contains(routedQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) }
    let caffeinate: CaffeinateService
    private var caffeinateSubscription: AnyCancellable?
    let focus: FocusController
    private var focusSubscription: AnyCancellable?
    let breaks: BreakController
    private var breaksSubscription: AnyCancellable?
    var showingEmoji: Bool { routedQuery.trimmingCharacters(in: .whitespaces).hasPrefix(":") }
    var emojiSearch: (String) -> [EmojiEntry] = { EmojiIndex.search($0, limit: Int.max) }
    var searchText: String {
        get { showingEmoji ? String(query.dropFirst()) : query }
        set { query = showingEmoji ? ":" + newValue : newValue }
    }
    static let emojiColumns = 10
    var volumeControl = VolumeControl()
    var audioRouting: AudioRouting = CoreAudioRouting()
    lazy var connectivity: ConnectivityAccess = ConnectivityService()
    @Published var wifiJoin: WiFiChoice?
    /// The open Create Snippet or Create Quicklink form, if any.
    @Published var entryForm: LauncherEntryDraft?
    @Published var connectivityBusy = false
    @Published var notice: String? = nil
    var dismiss: () -> Void = {}
    /// Shows the launcher again after something hid it to work, such as Pick Color's loupe.
    var reopen: () -> Void = {}
    /// The screen sampler behind Pick Color; tests supply a fake.
    var colorSampler: ColorSampling = ScreenColorSampler()
    /// The last color picked this session, kept in memory only and shown under the Pick Color phrases.
    @Published private(set) var pickedColor: PickedColor?
    private(set) var samplingColor = false
    var cameraAccess: CameraAccess = SystemCameraAccess()
    var systemToggles = SystemToggleService()
    private(set) var systemToggleBusy = false
    /// States written by a toggle this session, preferred over the global preferences, which can
    /// lag a moment behind System Events.
    private var systemToggleStates: [SystemToggle: Bool] = [:]
    /// Other apps' saved settings the launcher can flip; tests supply fake preferences.
    var appSettings = AppSettingToggleService()
    /// A fresh read of the global preferences domain, for the toggles' row descriptions.
    var globalDefaults: () -> [String: Any]? = { UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain) }
    let appleShortcuts = AppleShortcutsModel()
    private var shortcutsSubscription: AnyCancellable?
    private var shortcutRunQuery: String?
    var showingAppleShortcuts: Bool { AppleShortcut.queryTerm(routedQuery) != nil }
    let servers = ServersModel()
    private var serversSubscription: AnyCancellable?
    var showingServers: Bool { ListeningServers.queryTerm(routedQuery) != nil }
    let worktrees = WorktreesModel()
    private var worktreesSubscription: AnyCancellable?
    var showingWorktrees: Bool { Worktrees.queryTerm(routedQuery) != nil }
    /// The worktree whose removal the owner is being asked to confirm.
    @Published var worktreeRemoval: Worktree?
    /// Whether a removal or prune is running in the helper.
    @Published private(set) var worktreeBusy = false
    /// What the last removal or prune did, shown in place of the size total until the query changes.
    private var worktreeOutcome: String?
    /// Search Menu Items' items for this launcher session, cleared when the launcher is dismissed.
    let menuItems = MenuItemsModel()
    private var menuItemsSubscription: AnyCancellable?
    var showingMenuItems: Bool { MenuItemsQuery.term(routedQuery) != nil }
    let agents: AgentsModel
    let conversations = ACPConversations()
    /// The conversation AI Chat shows; everything that acts on "the" conversation acts on this one.
    var acp: ACPModel { conversations.current }
    private var conversationSubscription: AnyCancellable?
    @Published private(set) var showingACP = false
    @Published var promotedHarness: String?
    var isPresented = false {
        didSet {
            guard isPresented != oldValue else { return }
            prefixBranch = nil
            if !isPresented { clipboard.endSearchSession() }
            widgetPages = [:]
            if isPresented {
                refreshWidgetExtensionSources()
                connectHerdrForWidgets()
                widgets.start()
                if showsWidgetIntro { selectedWidgetID = Self.widgetIntroID }
            } else {
                closeWidgetGallery()
                widgets.stop()
                selectedWidgetID = nil
            }
        }
    }
    private var agentSubscription: AnyCancellable?
    let rex: RexModel
    private var rexSubscription: AnyCancellable?
    /// `rex` lists the panes of this Mac's Rex server, kept apart from Herdr's `agents` list.
    var showingRex: Bool {
        let q = routedQuery.trimmingCharacters(in: .whitespaces).lowercased()
        return q == "rex" || q.hasPrefix("rex ")
    }
    var showsRexStatus: Bool { config.statusBar.sources.contains("rex") }
    func resumeRexIfNeeded() {
        if showsRexStatus && !rex.connected { rex.connect() }
    }
    func setRexStatusShown(_ shown: Bool) {
        do {
            try Preferences.updateStatusBar(source: "rex", enabled: shown)
            config.statusBar.sources.removeAll { $0 == "rex" }
            if shown { config.statusBar.sources.append("rex") }
            if shown && isPresented { rex.connect() }
        } catch { notice = String(localized: "Couldn’t save status bar: \(error.localizedDescription)", comment: "Launcher notice when saving the status bar setting fails") }
    }
    /// A trailing term filters by project, session, program, state or message. Open Rex Overview
    /// comes first, and appears with no panes only when asked for by name, so a loading or stopped
    /// Rex still shows its message. Model changes call
    /// this too, so it never connects: only a query change does, which keeps a failing helper from
    /// being retried in a loop.
    private func refreshRexResults() {
        guard showingRex else { return }
        let selectedID = selectedRow?.id
        let parts = query.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1)
        let term = parts.count > 1 ? String(parts[1]) : ""
        let panes = rex.panes.filter {
            term.isEmpty || [$0.project, $0.sessionLabel, $0.label, $0.program ?? "", $0.state.title, $0.status?.message ?? ""]
                .joined(separator: " ").localizedCaseInsensitiveContains(term)
        }
        let asksForOverview = !term.isEmpty && ("overview".hasPrefix(term.lowercased()) || "grid".hasPrefix(term.lowercased()))
        let overviewMatches = asksForOverview || (term.isEmpty && !rex.panes.isEmpty)
        sections = (overviewMatches ? [ResultSection(title: "Rex", rows: [.rexOverview])] : [])
            + (panes.isEmpty ? [] : [ResultSection(title: String(localized: "Rex panes", comment: "Launcher section title; Rex is a product name"), rows: panes.map(ResultRow.rexPane))])
        notice = panes.isEmpty && !rex.panes.isEmpty ? String(localized: "No matching panes", comment: "Launcher notice when no Rex or Herdr pane matches the typed filter") : rex.message
        if let selectedID, let index = rows.firstIndex(where: { $0.id == selectedID }) { selection = index }
        else { selection = min(selection, max(0, rows.count - 1)) }
    }
    private var indexSubscription: AnyCancellable?
    var showingAgents: Bool {
        let q = routedQuery.trimmingCharacters(in: .whitespaces).lowercased()
        return q == "agents" || q == "herdr" || q.hasPrefix("agents ") || q.hasPrefix("herdr ")
    }
    /// `herdr machine` lists saved destinations instead of panes, so enabling one is reachable
    /// without leaving the launcher. A trailing term filters by label.
    var showingMachines: Bool {
        let q = routedQuery.trimmingCharacters(in: .whitespaces).lowercased()
        return ["agents machine", "herdr machine", "agents machines", "herdr machines"].contains(q)
            || ["agents machine ", "herdr machine ", "agents machines ", "herdr machines "].contains(where: q.hasPrefix)
    }
    var promotedTitle: String { Preferences.harnessOptions.first { $0.id == promotedHarness }?.title ?? String(localized: "Agents", comment: "Footer status title for coding agents") }
    var promotedSessions: [AgentSession] { agents.sessions.filter { promotedHarness == "all" || $0.agent == promotedHarness } }
    func promoteHarness(_ id: String?) {
        do {
            try Preferences.updatePromotedHarness(id)
            config.promotedHarness = id
            if id != nil && isPresented && !agents.connected { agents.connect() }
        } catch { notice = String(localized: "Couldn’t save status bar: \(error.localizedDescription)", comment: "Launcher notice when saving the status bar setting fails") }
    }
    func resumeAgentsIfNeeded() {
        if promotedHarness != nil && !agents.connected { agents.connect() }
    }
    /// The footer's Herdr status opens the `herdr` list, which puts waiting panes first, narrowed
    /// to the agent chosen in Settings when there is one.
    func showPromotedAgents() {
        guard let filter = promotedHarness else { query = "herdr"; return }
        query = filter == "all" ? "herdr" : "herdr " + filter
    }
    private func refreshMachineResults() {
        let selectedID = selectedRow?.id
        let parts = query.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 2)
        let term = parts.count > 2 ? String(parts[2]) : ""
        var rows: [ResultRow] = []
        let localMatches = term.isEmpty || "local".localizedCaseInsensitiveContains(term)
        if localMatches { rows.append(.herdrMachine(nil, enabled: true, busy: false)) }
        for machine in agents.profiles where term.isEmpty || machine.label.localizedCaseInsensitiveContains(term) || machine.id.localizedCaseInsensitiveContains(term) {
            rows.append(.herdrMachine(machine, enabled: machine.enabled, busy: agents.machineToggleInFlight == machine.id))
        }
        sections = rows.isEmpty ? [] : [ResultSection(title: String(localized: "Herdr machines", comment: "Launcher section title; Herdr is a product name"), rows: rows)]
        if !agents.connected { notice = agents.message }
        else if rows.isEmpty { notice = agents.profiles.isEmpty ? String(localized: "No machines saved in Herdr. Add one with herdr machine add.", comment: "Launcher notice; herdr machine add is a terminal command and stays in English") : String(localized: "No matching machines", comment: "Launcher notice when no Herdr machine matches the typed filter") }
        else { notice = agents.actionMessage }
        if let selectedID, let index = self.rows.firstIndex(where: { $0.id == selectedID }) { selection = index }
        else { selection = min(selection, max(0, self.rows.count - 1)) }
    }

    private func refreshAgentResults() {
        guard showingAgents else { return }
        if showingMachines { refreshMachineResults(); return }
        let selectedID = selectedRow?.id
        let parts = query.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1)
        let term = parts.count > 1 ? String(parts[1]) : ""
        let sessions = agents.sessions.filter {
            term.isEmpty || [$0.machineLabel, $0.project, $0.provider, $0.agent, $0.status, $0.cwd ?? "", $0.terminalTitle ?? ""].joined(separator: " ").localizedCaseInsensitiveContains(term)
        }
        sections = sessions.isEmpty ? [] : [ResultSection(title: String(localized: "Herdr panes", comment: "Launcher section title; Herdr is a product name"), rows: sessions.map(ResultRow.agentSession))]
        notice = agents.connected ? (agents.busy && agents.sessions.isEmpty ? String(localized: "Loading Herdr panes…") : (sessions.isEmpty && !agents.sessions.isEmpty ? String(localized: "No matching panes", comment: "Launcher notice when no Rex or Herdr pane matches the typed filter") : agents.message)) : agents.message
        if let selectedID, let index = rows.firstIndex(where: { $0.id == selectedID }) { selection = index }
        else { selection = min(selection, max(0, rows.count - 1)) }
    }


    var rows: [ResultRow] { flattenedRows }
    var selectedRow: ResultRow? { rows.indices.contains(selection) ? rows[selection] : nil }

    private let index: AppIndex
    private var clipboardSubscription: AnyCancellable?
    private let clipboard: ClipboardStore
    private let notes: NotesStore
    /// Clipboard items waiting to be pasted in order (see `LauncherPasteQueue.swift`); memory only.
    var pasteQueue = PasteQueue<ClipEntry>()
    private let onNote: (LauncherAction) -> Void
    var extensions = ExtensionManager()
    @Published var pendingExtension: ExtensionPermissionRequest?
    @Published private(set) var extensionRunning = false
    /// The Extension Catalog shown for `catalog` queries. It keeps the loaded catalog for the session.
    let catalog = ExtensionCatalogModel()
    /// The input of the list run whose rows are showing, sent with their actions.
    private var extensionItemsQuery = ""
    /// The dropdown filter of the list run whose rows are showing, sent with their actions.
    private var extensionItemsFilter: String?
    /// The chosen entry of the scoped extension's dropdown, when its manifest declares `filters`.
    @Published private(set) var scopeFilter: String?
    /// Each extension's last chosen filter while Volant runs, so entering it again keeps the choice.
    private var chosenFilters: [String: String] = [:]
    /// What the launcher is inside, if anything: a list extension, whose query the field's text is
    /// (every edit runs it again, and no other source sees the text), or one of Volant's own sources,
    /// searched through its typed shortcut. Escape or Delete on an empty field leaves either.
    @Published private(set) var scope: LauncherScope?
    /// The list extension the launcher is inside, if any.
    var scopedExtension: InstalledExtension? { if case .listExtension(let ext)? = scope { return ext }; return nil }
    /// The built-in source the launcher is inside, if any.
    var searchScope: SearchScope? { if case .source(let source)? = scope { return source }; return nil }
    /// The scoped run waiting for typing to pause.
    private var scopeRun: DispatchWorkItem?
    /// Set when the scoped query changed while the extension was still running, so it runs again after.
    private var scopeRerun = false
    /// Set on entering a scope, so its first run starts without waiting for typing to pause.
    private var scopeRunsNow = false
    /// How long typing must pause before a scoped extension runs again; each run may fetch.
    static let scopeDelay: TimeInterval = 0.3
    /// The query the launcher's own sources route on: empty inside an extension, whose text is its own.
    /// Inside a built-in scope, or for a one-go query such as `contacts jane`, it is the matching typed
    /// shortcut (`@jane`), so both ways in search the same way.
    private var routedQuery: String {
        switch scope {
        case .listExtension?: return ""
        case .source(let source)?: return source.shortcutQuery(query.trimmingCharacters(in: .whitespaces))
        case nil: return SearchScope.oneShot(query).map { $0.scope.shortcutQuery($0.term) } ?? query
        }
    }
    /// The search field's prompt: the scoped extension's own, emoji search, or the launcher's.
    var searchPlaceholder: String {
        if let ext = scopedExtension { return ext.manifest.placeholder ?? String(localized: "Search \(ext.name)…", comment: "Search field placeholder inside a list extension") }
        if let source = searchScope { return source.placeholder }
        return showingEmoji ? Self.emojiSearchPlaceholder : Self.defaultSearchPlaceholder
    }
    static let defaultSearchPlaceholder = String(localized: "Search for apps, files, contacts, or calculate…", comment: "Launcher search field placeholder")
    static let emojiSearchPlaceholder = String(localized: "Search emoji…", comment: "Launcher search field placeholder while searching emoji")
    let usage: UsageStore
    var config: Preferences { didSet { promotedHarness = config.promotedHarness; extensions.invalidateCatalog(); useFSearch(); widgets.update(config.widgets) } }
    /// Points file search at fsearch while Use fsearch is on; Spotlight otherwise.
    private func useFSearch() { files.fsearch = config.fileSearchUsesFSearch ? fsearchClient : nil }
    var fsearchClient = FSearchClient.shared
    var searchesSecondarySources = true
    let files: FileSearch
    @Published private(set) var filesUnavailable = false
    /// True while a file search is in flight, has been for `fileSearchStatusDelay`, and no file rows
    /// show yet. Alone (`/term`, the Files scope) it is the empty state; in merged search the view
    /// adds one quiet line after the results, so nothing above it moves.
    @Published private(set) var searchingFiles = false
    /// True from the start of a `/term` or Files scope search until its reply, so the empty list
    /// shows nothing rather than "No results" before the answer or the status arrives.
    @Published private(set) var awaitingFilesAlone = false
    /// Turns `searchingFiles` on once the delay passes, so fast replies never flicker it.
    private var fileSearchStatusWork: DispatchWorkItem?
    /// True from asking for files until the reply, so a query that matched nothing else offers its
    /// fallback rows only once files have answered and never swaps them out from under the owner.
    private var filesPending = false
    /// How long after asking before "Searching files…" shows: the search's own 150 ms typing pause
    /// plus about 150 ms more for the reply.
    static let fileSearchStatusDelay: TimeInterval = 0.3
    private var indexStateSubscription: AnyCancellable?
    private let contacts = ContactSearch()
    /// Searches Contacts for a term, asking for access only when the second argument is true (the
    /// `@` shortcut and the Contacts scope). Tests replace it so no host ever prompts.
    lazy var searchContacts: (String, Bool, @escaping ([ContactEntry]) -> Void) -> Void = { [contacts] term, ask, completion in
        contacts.search(term, askIfNeeded: ask, completion: completion)
    }
    let dictation = SpeechDictation()
    var dictationVolume = DictationVolumeDuck()
    var dictationSounds = DictationSounds()
    private var previousDictationPhase = SpeechDictation.Phase.idle
    private var dictationPhaseSubscription: AnyCancellable?
    private var dictationTranscriptSubscription: AnyCancellable?
    /// A volume problem from this dictation, repeated in its final message so a quiet Mac is explained.
    private var dictationVolumeProblem: String?
    /// Where the current dictation reports: the launcher's feedback line, or the floating
    /// indicator used when dictation starts from the global hotkey.
    enum DictationSurface { case launcher, indicator }
    private(set) var dictationSurface = DictationSurface.launcher
    let dictationIndicator = DictationIndicatorModel()
    /// The input helper used when hotkey dictation types at the cursor. Nil leaves dictation
    /// copying, which is how tests and fixtures run unless they inject a fake.
    var inputHost: InputHostClient?
    /// The current dictation's typing, when it types at the cursor rather than copying.
    private(set) var dictationTyping: DictationTypingSession?
    /// Set once a dictation's final message is shown, so a failure reported by both the phase
    /// change and the completion callback appears once.
    private var dictationReported = false
    private let agenda = CalendarAgenda()
    private var searchesAppIndex = false
    private var generation = 0
    private var immediate: [ResultSection] = []
    private var contactRows: [ResultRow] = []
    private var fileRows: [ResultRow] = []
    /// The term of a file search on its own (`/term` or the Files scope) that found nothing, so the
    /// list offers somewhere else to take it rather than a bare line.
    private var fileFallbackTerm: String?
    private var notesSearch: NotesSearchTask?
    /// The prefix source the last refresh routed to (`ext`, `notes`, `clip`), so a source reloads
    /// from disk when it is entered rather than on every keystroke inside it.
    private var prefixBranch: String?
    /// The last query that produced a calculator answer, and that answer.
    private var calculationAnchor: (query: String, answer: CalculationAnswer)?
    private var holdExpiry: DispatchWorkItem?
    /// While an expression is briefly incomplete (`5+` on the way to `5+3`), the last answer stays
    /// in place, dimmed, for up to `calculationHoldDuration`, so the list below does not jump up by
    /// a card's height and back on each keystroke. It is not a row: it cannot be selected or
    /// activated, so Return never acts on an answer that no longer matches the query.
    @Published private(set) var heldCalculation: CalculationAnswer?
    var calculationHoldDuration: TimeInterval = 0.6

    init(index: AppIndex, clipboard: ClipboardStore, notes: NotesStore, config: Preferences, usage: UsageStore = UsageStore(), caffeinate: CaffeinateService = CaffeinateService(), focus: FocusController = FocusController(stateURL: FileManager.default.temporaryDirectory.appendingPathComponent("volant-focus-\(UUID().uuidString).json"), automaticTimer: false, restore: false), breaks: BreakController = BreakController(stateURL: FileManager.default.temporaryDirectory.appendingPathComponent("volant-breaks-\(UUID().uuidString).json"), idleSeconds: { 0 }, inCall: { false }, automaticTimer: false, restore: false), files: FileSearch = FileSearch(), agents: AgentsModel = AgentsModel(), rex: RexModel = RexModel(), onNote: @escaping (LauncherAction) -> Void) {
        self.agents = agents
        self.rex = rex
        self.files = files
        self.caffeinate = caffeinate
        self.focus = focus
        self.breaks = breaks
        self.usage = usage
        self.index = index
        self.clipboard = clipboard
        self.notes = notes
        self.config = config
        self.onNote = onNote
        self.promotedHarness = config.promotedHarness
        rowState.extensionImages.load = { [weak self] ext, url, done in
            guard let self else { done(.stopped); return }
            self.extensions.loadRowImage(ext, url: url, completion: done)
        }
        rowState.extensionImages.authorize = { [weak self] ext, url in self?.extensions.rowImageURL(ext, url) != nil }
        useFSearch()
        clipboardSubscription = clipboard.changes.receive(on: DispatchQueue.main).sink { [weak self] in
            guard let self, self.showingClipboard else { return }
            self.objectWillChange.send()
            self.refreshClipboardResults()
        }
        dictationPhaseSubscription = dictation.$phase.removeDuplicates().sink { [weak self] phase in
            self?.dictationPhaseChanged(phase)
        }
        dictationTranscriptSubscription = dictation.$transcript.removeDuplicates().sink { [weak self] text in
            guard let self, self.dictationSurface == .indicator else { return }
            self.dictationIndicator.heard(text)
        }
        focusSubscription = focus.$session.map { $0.map { [$0.isPaused] } }.removeDuplicates().dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, FocusCommand.parse(self.query) != nil, self.entryForm == nil else { return }
                self.refreshFocusResults()
            }
        }
        breaksSubscription = breaks.$schedule.map { "\($0.phase.rawValue)/\($0.pausedUntil == nil)" }
            .combineLatest(breaks.$preferences.map(\.enabled)).map { "\($0)/\($1)" }.removeDuplicates().dropFirst().sink { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self, BreakCommand.parse(self.query) != nil else { return }
                    self.refreshBreakResults()
                }
            }
        caffeinateSubscription = caffeinate.$command.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if CaffeinateCommand.matches(self.query) { self.refreshCaffeinateResults() }
            }
        }
        indexStateSubscription = index.$unavailable.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        // Spotlight may finish after the first window is already visible.
        // Receive on the next main turn, after @Published has assigned index.apps.
        indexSubscription = index.$apps.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            self?.refreshForAppIndex()
        }
        shortcutsSubscription = appleShortcuts.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.objectWillChange.send()
                if self.isPresented { self.refreshShortcutResults() }
                if self.shortcutRunQuery == self.query, let message = self.appleShortcuts.runMessage { self.actionFeedback = message }
            }
        }
        serversSubscription = servers.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshServerResults(); self?.refreshWorktreeResults() }
        }
        worktreesSubscription = worktrees.objectWillChange.sink { [weak self] _ in
            Task { @MainActor in self?.refreshWorktreeResults() }
        }
        menuItemsSubscription = menuItems.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshMenuResults(keepingSelection: true) }
        }
        agentSubscription = agents.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshAgentResults() }
        }
        rexSubscription = rex.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshRexResults() }
        }
        // Switching conversations redraws the launcher. Changes inside a conversation reach only the
        // views that observe it, so a streamed reply never redraws the whole launcher.
        conversationSubscription = conversations.$current.dropFirst().sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    /// Enables the extension the owner just approved, saving any tokens and server addresses they typed
    /// first, and runs it.
    func enablePendingExtension(secrets: [String: String] = [:], servers: [String: String] = [:], localServers: [String: ExtensionLocalServer] = [:]) {
        guard let request = pendingExtension else { return }
        pendingExtension = nil
        guard !extensionRunning else { notice = String(localized: "An extension is already running."); return }
        do {
            if !servers.isEmpty {
                let current = extensions.serverAddresses(request.extensionItem)
                let typed = servers.filter { ExtensionOrigin.parse($0.value) != nil }
                try extensions.saveServerAddresses(request.extensionItem, current.merging(typed) { $1 }, expected: current)
            }
            if !localServers.isEmpty {
                let current = extensions.localServers(request.extensionItem)
                try extensions.saveLocalServers(request.extensionItem, current.merging(localServers) { $1 }, expected: current)
            }
            try extensions.saveSecrets(request.extensionItem, secrets)
            if request.location { try extensions.allowLocation(request.extensionItem) }
            try extensions.setEnabled(request.extensionItem, true)
            guard let enabled = extensions.extensions.first(where: { $0.id == request.extensionItem.id }) else { throw ExtensionManager.ExtensionError.changed }
            if enabled.manifest.listsItems { enterScope(enabled, input: request.input); return }
            sections = [ResultSection(title: String(localized: "Extensions", comment: "Launcher section title"), rows: [.extensionRun(enabled, input: request.input)])]
            runExtension(enabled, input: request.input)
        } catch { notice = error.localizedDescription }
    }
    /// Runs an extension and shows its result, or its failure in place of the rows, since the
    /// launcher shows a notice only when there are none. `keepingSelection` redraws a list after an
    /// action without moving the selection back to the top.
    private func runExtension(_ ext: InstalledExtension, input: String, keepingSelection: Bool = false) {
        guard !extensionRunning else { return }
        extensionItemsQuery = input
        extensionItemsFilter = scopedExtension?.id == ext.id ? scopeFilter : nil
        extensionRunning = true
        let gen = generation
        let selectedID = keepingSelection ? selectedRow?.id : nil
        notice = keepingSelection ? nil : String(localized: "Running \(ext.name)…", comment: "Launcher notice while an extension runs")
        if ext.manifest.listsItems {
            extensions.runItems(ext, query: input, filter: extensionItemsFilter) { [weak self] result in
                guard let self else { return }
                guard !self.finishExtensionRun(), gen == self.generation else { return }
                switch result {
                case .success(let items):
                    self.notice = items.isEmpty ? String(localized: "\(ext.name) returned nothing.", comment: "Launcher notice when an extension returns no rows") : nil
                    self.showExtensionItems(items, from: ext)
                    self.selection = selectedID.flatMap { id in self.rows.firstIndex { $0.id == id } } ?? 0
                case .failure(let error):
                    guard !ExtensionManager.ExtensionError.isCancellation(error) else { return }
                    if self.scopedExtension != nil { self.sections = [] }
                    self.notice = String(localized: "Extension failed: \(error.localizedDescription)")
                }
            }
            return
        }
        extensions.runText(ext, input: input) { [weak self] result in
            guard let self else { return }
            self.extensionRunning = false
            guard gen == self.generation else { return }
            switch result {
            case .success(let outcome):
                guard let text = outcome.text else {
                    self.sections = []
                    self.notice = outcome.notice ?? String(localized: "\(ext.name) returned nothing.", comment: "Launcher notice when an extension returns no rows")
                    return
                }
                if let notice = outcome.notice { self.actionFeedback = notice }
                self.notice = nil
                self.sections = [ResultSection(title: ext.name, rows: [.extensionResult(text)])]
            case .failure(let error):
                self.sections = []
                self.notice = String(localized: "Extension failed: \(error.localizedDescription)")
            }
        }
    }
    /// Marks the running extension finished. When the scoped query changed while it ran, runs it again
    /// for the new text and returns true, so the caller drops its now stale result.
    private func finishExtensionRun() -> Bool {
        extensionRunning = false
        guard scopeRerun else { return false }
        scopeRerun = false
        runScoped()
        return true
    }

    /// Enters a list extension. The field holds only the text typed after its keyword, a Back chip names
    /// the extension, and from then on every edit runs it, until Back, or Escape or Delete on an empty field.
    func enterScope(_ ext: InstalledExtension, input: String) {
        scopeRun?.cancel()
        scope = .listExtension(ext)
        let filters = ext.manifest.declaredFilters
        scopeFilter = chosenFilters[ext.id].flatMap { id in filters.contains { $0.id == id } ? id : nil } ?? filters.first?.id
        scopeRunsNow = true
        if query == input { refresh() } else { query = input }
        searchFocusRequest = UUID()
    }

    /// Enters one of Volant's own sources with `input` in the field. Contacts and files wait for
    /// typing, so entering never asks for Contacts access; clipboard lists recent items at once.
    func enterSearchScope(_ source: SearchScope, input: String = "") {
        if scopedExtension != nil { scopeRun?.cancel(); scopeRerun = false; extensions.cancelItemsRun(); scopeFilter = nil }
        scope = .source(source)
        if query == input { refresh() } else { query = input }
        searchFocusRequest = UUID()
    }

    /// Tab on a scope's command row enters it, as Return does. False when the selected row is not one.
    /// Whether Tab switches the selected row: a weather card with both a Today and a This Week strip.
    var selectedForecastToggles: Bool {
        guard actionTarget == nil, entryForm == nil else { return false }
        let forecast: ExtensionItemForecast?
        switch selectedRow {
        case .extensionItem(let item, _)?: forecast = item.forecast
        case .weather(_, .report(let report))?: forecast = report.forecast
        default: forecast = nil
        }
        guard let forecast else { return false }
        return !(forecast.hours ?? []).isEmpty && !(forecast.days ?? []).isEmpty
    }

    /// Switches the selected weather card between Today and This Week, for Tab.
    func toggleSelectedForecast() {
        guard selectedForecastToggles else { return }
        rowState.setForecastShowsWeek(!rowState.forecastShowsWeek)
    }

    /// Opens Apple's Weather app and closes the launcher, for Return on a weather card.
    private func openWeatherApp() {
        if let weatherApp = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.weather") {
            NSWorkspace.shared.openApplication(at: weatherApp, configuration: NSWorkspace.OpenConfiguration())
        }
        dismiss()
    }

    func enterSelectedSearchScope() -> Bool {
        guard scope == nil, case .core(let command)? = selectedRow, let source = SearchScope(command: command) else { return false }
        usage.record(key: "core:" + command.rawValue, query: query)
        enterSearchScope(source)
        return true
    }

    /// Leaves the scoped extension or built-in source for the launcher's own search, with an empty field.
    func exitScope() {
        guard scope != nil else { return }
        scopeRun?.cancel()
        scopeRerun = false
        extensions.cancelItemsRun()
        rowState.extensionImages.reset()
        scope = nil
        scopeFilter = nil
        if query.isEmpty { refresh() } else { query = "" }
        searchFocusRequest = UUID()
    }

    /// Shows a list extension's rows as a new list, so image previews still loading for the rows it
    /// replaces are dropped when they arrive.
    private func showExtensionItems(_ items: [ExtensionItem], from ext: InstalledExtension) {
        rowState.extensionImages.reset()
        sections = [ResultSection(title: ext.name, rows: items.map { .extensionItem($0, source: ext) })]
    }

    /// Chooses an entry in the scoped extension's dropdown and runs it at once for the field's text.
    func chooseScopeFilter(_ id: String) {
        guard let ext = scopedExtension, id != scopeFilter, ext.manifest.declaredFilters.contains(where: { $0.id == id }) else { return }
        scopeFilter = id
        chosenFilters[ext.id] = id
        scopeRunsNow = true
        refresh()
    }

    /// Command-P inside an extension with a dropdown: chooses its next entry, wrapping to the first.
    /// False when there is no dropdown.
    func cycleScopeFilter() -> Bool {
        guard let filters = scopedExtension?.manifest.declaredFilters, !filters.isEmpty else { return false }
        let current = filters.firstIndex { $0.id == scopeFilter } ?? -1
        chooseScopeFilter(filters[(current + 1) % filters.count].id)
        return true
    }

    /// Escape inside a scope: clears typed text first, then leaves. False outside one.
    func backOutOfScope() -> Bool {
        guard scope != nil else { return false }
        if query.isEmpty { exitScope() } else { query = "" }
        return true
    }

    /// Shows the scoped extension's rows for `input`: at once on entering it or clearing the field,
    /// otherwise once typing pauses. A search extension shows its prompt until something is typed.
    private func refreshScope(_ ext: InstalledExtension, input: String, generation gen: Int) {
        let now = scopeRunsNow || input.isEmpty
        scopeRunsNow = false
        if input.isEmpty && ext.manifest.waitsForInput {
            sections = []
            notice = ext.manifest.placeholder ?? String(localized: "Type to search \(ext.name)", comment: "Launcher notice inside a search extension before anything is typed")
            return
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self, gen == self.generation else { return }
            self.runScoped()
        }
        scopeRun = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (now ? 0 : Self.scopeDelay), execute: work)
    }

    /// Runs the scoped extension for the field's text. While a list run is still going it is cancelled,
    /// and this runs once it stops.
    private func runScoped() {
        guard let ext = scopedExtension else { return }
        guard !extensionRunning else { scopeRerun = true; extensions.cancelItemsRun(); return }
        runExtension(ext, input: query.trimmingCharacters(in: .whitespaces))
    }

    func reset() {
        scopeRun?.cancel()
        scopeRerun = false
        extensions.cancelItemsRun()
        rowState.extensionImages.reset()
        rowState.setForecastShowsWeek(false)
        weatherStore.cancel()
        scope = nil
        scopeFilter = nil
        pendingExtension = nil
        showingACP = false
        actionTarget = nil
        showingAppMenu = false
        wifiJoin = nil
        if !worktreeBusy { worktreeRemoval = nil }
        worktreeOutcome = nil
        entryForm = nil
        actionFeedback = nil
        systemToggleStates = [:]
        files.cancel()
        notesSearch?.cancel()
        if showingTranslation { translation.clear() }
        // Changing the query already refreshes suggestions. Empty-query reopens still
        // refresh recency, which may have changed while the panel was hidden.
        if query.isEmpty { showSuggestions() }
        else { query = "" }
        selection = 0
    }

    /// Sees every typed query before calculator answers are built; the app uses it to fetch
    /// exchange rates the first time a currency conversion is typed. Fixtures leave it empty.
    var onCalculationQuery: (String) -> Void = { _ in }

    /// Redraws answers when exchange rates arrive for the query still being typed, keeping the
    /// selected row as same-query asynchronous updates do.
    /// Only the merged results are rebuilt: contacts and files already found for this query stay,
    /// and their searches are not restarted.
    func refreshForCurrencyRates() {
        guard isPresented, searchesAppIndex else { return }
        rebuildMergedResults()
    }

    /// Forecasts for the weather command, asked for once typing pauses.
    lazy var weatherStore: WeatherStore = {
        let store = WeatherStore()
        store.onUpdate = { [weak self] in self?.refreshForWeather() }
        return store
    }()

    /// Redraws the results when a forecast arrives for the weather query still typed. The card takes
    /// the selection when the owner has not moved it from the first row; otherwise the selected row is
    /// kept, as same-query asynchronous updates do.
    func refreshForWeather() {
        guard isPresented, searchesAppIndex, WeatherQuery.parse(query.trimmingCharacters(in: .whitespaces)) != nil else { return }
        rebuildMergedResults(preservingSelection: selection != 0)
    }

    func refreshForAppIndex() {
        rowState.clearIcons()
        guard isPresented, scope == nil, query.isEmpty || searchesAppIndex else { return }
        if query.isEmpty {
            let selectedID = selectedRow?.id
            showSuggestions()
            if let selectedID, let offset = rows.firstIndex(where: { $0.id == selectedID }) { selection = offset }
            else { selection = 0 }
        } else {
            rebuildMergedResults()
        }
    }

    /// Recomputes the synchronous sections for the current query and merges them with the
    /// asynchronous ones already delivered, keeping the selected row by identity.
    private func rebuildMergedResults(preservingSelection: Bool = true) {
        immediate = mergedSections(for: query.trimmingCharacters(in: .whitespaces))
        if immediate.contains(where: { $0.title == ResultSection.calculatorTitle }) { releaseHeldCalculation() }
        compose(preservingSelection: preservingSelection)
    }

    private func refreshShortcutResults() {
        guard showingAppleShortcuts || searchesAppIndex else { return }
        if showingAppleShortcuts {
            let selectedID = selectedRow?.id
            sections = [ResultSection(title: ResultSection.appleShortcutsTitle, rows: appleShortcuts.matches(query).map(ResultRow.appleShortcut))]
            notice = appleShortcuts.loading ? String(localized: "Loading Apple Shortcuts…") : appleShortcuts.message
                ?? (rows.isEmpty ? String(localized: "No matching shortcuts. Create one in the Shortcuts app, then refresh.") : nil)
            if !rows.isEmpty { actionFeedback = notice }
            selection = selectedID.flatMap { id in rows.firstIndex { $0.id == id } } ?? 0
        } else {
            immediate.removeAll { $0.title == ResultSection.appleShortcutsTitle }
            let matches = appleShortcuts.matches(query).prefix(6).map(ResultRow.appleShortcut)
            if !matches.isEmpty { immediate.append(ResultSection(title: ResultSection.appleShortcutsTitle, rows: matches)) }
            compose()
        }
    }

    /// Shows the Servers command: dev runtimes, then other processes, then macOS services after
    /// `all`, keeping the selected server by identity as reads arrive.
    private func refreshServerResults() {
        guard showingServers else { return }
        let selectedID = selectedRow?.id
        let matches = servers.matches(routedQuery)
        let groups: [(title: String, servers: [ListeningServer])] = [
            (String(localized: "Dev Servers", comment: "Servers section: recognized runtimes such as Node.js or Python"),
             matches.filter { if case .runtime = $0.kind { return true }; return false }),
            (String(localized: "Other Processes", comment: "Servers section: other apps of the user's listening on a port"), matches.filter { $0.kind == .other }),
            (String(localized: "macOS Services", comment: "Servers section: macOS's own listeners, shown with servers all"), matches.filter { $0.kind == .system }),
        ]
        sections = groups.filter { !$0.servers.isEmpty }.map { ResultSection(title: $0.title, rows: $0.servers.map(ResultRow.server)) }
        let showsAll = ListeningServers.queryTerm(routedQuery)?.all ?? false
        notice = servers.loading && servers.servers.isEmpty ? String(localized: "Reading listening servers…") : servers.message
            ?? (rows.isEmpty ? (showsAll ? String(localized: "Nothing is listening.", comment: "Servers notice when servers all finds no listening port")
                : String(localized: "No servers are listening. Type servers all to include macOS services.",
                         comment: "Servers notice; servers all is a typed command and stays in English")) : nil)
        if !rows.isEmpty { actionFeedback = servers.message }
        selection = selectedID.flatMap { id in rows.firstIndex { $0.id == id } } ?? 0
    }

    /// Agent working folders the launcher already has from Rex and local Herdr panes, with a label
    /// naming who works there. Nothing is read for this; a list that isn't loaded adds nothing.
    private var agentFolders: [(folder: String, label: String)] {
        rex.panes.compactMap { pane in pane.cwd.map { ($0, "Rex: " + pane.label) } }
            + agents.sessions.filter { $0.machine == nil }.compactMap { session in session.cwd.map { ($0, session.agent) } }
    }

    /// Who holds each worktree: listening servers first, then agent panes.
    private var worktreeHolders: [(folder: String, label: String)] {
        servers.servers.compactMap { server in
            server.directory.map { ($0, String(localized: "\(server.displayName, format: .verbatim) on \(String(server.port), format: .verbatim)", comment: "Worktree In Use holder: a runtime name and its port number")) }
        } + agentFolders
    }

    /// Shows the Worktrees command: In Use, then the rest largest first, then stale entries, keeping
    /// the selected worktree by identity as sizes arrive.
    private func refreshWorktreeResults() {
        guard showingWorktrees, let term = Worktrees.queryTerm(routedQuery) else { return }
        let selectedID = selectedRow?.id
        let holders = worktreeHolders
        let arranged = Worktrees.arrange(worktrees.worktrees, sizes: worktrees.sizes, matching: term.text, staleOnly: term.staleOnly)
        func row(_ item: Worktree) -> ResultRow {
            let holder = item.stale ? nil : Worktrees.holder(of: item, among: holders)
            var detail = worktrees.detail(for: item)
            if let holder { detail = holder + " · " + detail }
            return .worktree(item, label: worktrees.label(for: item, holder: holder), detail: detail)
        }
        let inUse = arranged.filter { !$0.stale && Worktrees.holder(of: $0, among: holders) != nil }
        let groups: [(title: String, items: [Worktree])] = [
            (String(localized: "In Use", comment: "Worktrees section: a server or agent is working inside these"), inUse),
            (String(localized: "Worktrees", comment: "Worktrees section: the rest, largest first"), arranged.filter { !$0.stale && !inUse.contains($0) }),
            (String(localized: "Stale", comment: "Worktrees section: registered with git, folder gone"), arranged.filter(\.stale)),
        ]
        sections = groups.filter { !$0.items.isEmpty }.map { ResultSection(title: $0.title, rows: $0.items.map(row)) }
        let total = worktrees.sizes.filter { path, _ in arranged.contains { $0.path == path } }.values.reduce(0, +)
        notice = worktrees.loading && worktrees.worktrees.isEmpty ? String(localized: "Looking for git worktrees…") : worktrees.message
            ?? (rows.isEmpty ? (term.staleOnly ? String(localized: "No stale worktrees.", comment: "Worktrees notice for worktrees stale with nothing stale")
                : String(localized: "No git worktrees found.", comment: "Worktrees notice when none were found")) : nil)
        if !rows.isEmpty {
            actionFeedback = worktrees.message ?? worktreeOutcome ?? (total > 0 ? String(localized: "\(Worktrees.formatSize(total, complete: !worktrees.measuring), format: .verbatim) in these worktrees", comment: "Worktrees total size, such as 41 GB in these worktrees") : nil)
        }
        selection = selectedID.flatMap { id in rows.firstIndex { $0.id == id } } ?? 0
    }

    /// Removes the worktree the owner confirmed, after checking again that no server or agent the
    /// launcher knows is working in it. The helper rechecks git and running processes itself.
    func confirmWorktreeRemoval() {
        guard let item = worktreeRemoval, !worktreeBusy else { return }
        if let holder = Worktrees.holder(of: item, among: worktreeHolders) {
            worktreeRemoval = nil
            actionFeedback = String(localized: "\(holder, format: .verbatim) is working in this worktree. Stop it first.", comment: "Worktrees: removal refused; the value names a server or agent")
            return
        }
        worktreeBusy = true
        worktrees.remove(item) { [weak self] removal, error in
            guard let self else { return }
            self.worktreeBusy = false
            self.worktreeRemoval = nil
            self.searchFocusRequest = UUID()
            if let removal {
                self.worktreeOutcome = removal.backup == nil
                    ? String(localized: "Removed \(item.name, format: .verbatim). Its branch is kept.", comment: "Worktrees: removal finished")
                    : String(localized: "Removed \(item.name, format: .verbatim). Uncommitted work saved in Worktree Backups.", comment: "Worktrees: removal finished after saving uncommitted work")
                self.actionFeedback = self.worktreeOutcome
                self.refreshWorktrees()
            } else {
                self.actionFeedback = error
            }
        }
    }

    /// Closes the removal confirmation without doing anything.
    func cancelWorktreeRemoval() {
        guard !worktreeBusy else { return }
        worktreeRemoval = nil
        searchFocusRequest = UUID()
    }

    /// Prunes a repository's stale worktree records and lists again.
    private func pruneWorktrees(in repository: String) {
        guard !worktreeBusy else { return }
        worktreeBusy = true
        worktrees.prune(repository: repository) { [weak self] count, error in
            guard let self else { return }
            self.worktreeBusy = false
            if let count {
                self.worktreeOutcome = String(localized: "Stale worktree records pruned: \(count, specifier: "%lld").", comment: "Worktrees: prune finished; the number of git records removed")
                self.actionFeedback = self.worktreeOutcome
                self.refreshWorktrees()
            } else {
                self.actionFeedback = error
            }
        }
    }

    /// Lists worktrees and servers again and measures every worktree afresh, for the Refresh button.
    func refreshWorktrees() {
        servers.refresh(force: true)
        worktrees.refresh(folders: agentFolders.map(\.folder), force: true)
    }

    /// Reveals a worktree in Finder, or copies a stale one's path since its folder is gone.
    private func revealWorktree(_ item: Worktree) {
        guard !item.stale, FileManager.default.fileExists(atPath: item.path) else {
            copy(item.path); actionFeedback = String(localized: "Path copied."); return
        }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path, isDirectory: true)])
        dismiss()
    }

    /// Opens a worktree's folder in Terminal.
    private func openWorktreeInTerminal(_ item: Worktree) {
        guard !item.stale, let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else {
            actionFeedback = String(localized: "Couldn’t open Terminal."); return
        }
        NSWorkspace.shared.open([URL(fileURLWithPath: item.path, isDirectory: true)], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration()) { [weak self] _, error in
            Task { @MainActor in
                if error == nil { self?.dismiss() } else { self?.actionFeedback = String(localized: "Couldn’t open Terminal.") }
            }
        }
    }

    /// Shows Search Menu Items: a row that opens the setting while it is off; otherwise the captured
    /// app's menu items for the typed filter, with a notice while they load, when no app was in front
    /// or when the helper refused, and a row to Privacy & Security when Accessibility is off.
    private func refreshMenuResults(keepingSelection: Bool) {
        guard showingMenuItems else { return }
        let selectedID = keepingSelection ? selectedRow?.id : nil
        defer { selection = selectedID.flatMap { id in rows.firstIndex { $0.id == id } } ?? 0 }
        notice = nil
        guard config.searchMenuItems else {
            sections = [ResultSection(title: CoreCommand.menuItems.title, rows: [.menuItemsOff])]
            return
        }
        guard let target = menuItems.target else {
            sections = []
            notice = MenuItemsModel.noTarget
            return
        }
        if menuItems.refusal == .notTrusted {
            sections = [ResultSection(title: PrivacyPane.accessibility.sectionTitle, rows: [.privacySettings(.accessibility)])]
            actionFeedback = MenuRefusal.notTrusted.message
            return
        }
        let ranked = MenuItemSearch.rank(menuItems.items, term: MenuItemsQuery.term(routedQuery) ?? "")
        sections = ranked.isEmpty ? [] : [ResultSection(title: String(localized: "\(target.name, format: .verbatim) Menus", comment: "Search Menu Items section title; the value is an app name such as TextEdit"),
                                                        rows: ranked.map { .menuItem(MenuItemEntry(item: $0, appPath: target.path)) })]
        if menuItems.loading {
            notice = String(localized: "Reading \(target.name, format: .verbatim)’s menus…", comment: "Search Menu Items notice while reading an app's menus; the value is an app name")
        } else if let refusal = menuItems.refusal {
            notice = refusal.message
        } else if menuItems.unavailable {
            notice = MenuItemsModel.helperUnavailable
        } else if ranked.isEmpty {
            notice = menuItems.items.isEmpty ? String(localized: "No menu items found.", comment: "Search Menu Items notice when the app's menus are empty")
                : String(localized: "No matching menu items", comment: "Search Menu Items notice when nothing matches the typed filter")
        }
        if !ranked.isEmpty, menuItems.truncated {
            actionFeedback = String(localized: "Showing the first \(menuItems.items.count, specifier: "%lld") menu items.", comment: "Search Menu Items footer when a limit cut the list short")
        }
    }

    /// The launcher is about to appear: remembers the app in front for Search Menu Items, only while
    /// its switch is on, and drops anything read for the previous session.
    func captureMenuTarget(_ app: NSRunningApplication?) {
        menuItems.capture(config.searchMenuItems ? MenuTarget.capture(app) : nil)
    }

    /// The launcher was dismissed: forgets the menu titles and the rows that show them.
    func menuItemsDismissed() {
        menuItems.clear()
        if showingMenuItems { sections = [] }
    }

    /// Return on a menu item: asks the helper to press it once the launcher is hidden and the app is in
    /// front again. A refusal brings the launcher back on Search Menu Items with the reason.
    private func pressMenuItem(_ item: MenuItem) {
        guard item.enabled else { actionFeedback = MenuRefusal.disabled.message; return }
        menuItems.press(item) { [weak self] message in
            guard let self, let message else { return }
            self.reopen()
            self.query = CoreCommand.menuItems.query
            self.actionFeedback = message
        }
        dismiss()
    }

    /// Updates for installed extensions in the catalog this Mac last accepted; the app connects it to
    /// `ExtensionUpdateChecker.available`, which never contacts the catalog.
    var extensionUpdates: () -> [ExtensionUpdateChecker.Update] = { [] }

    /// The Volant version a scheduled update check found and left to the launcher; the app connects it
    /// to `AppUpdater.availableVersion`, which never checks by itself.
    var appUpdate: () -> String? = { nil }

    /// The suggestions' first row while a newer Volant is waiting, so it is seen without opening a menu.
    private var appUpdateRows: [ResultSection] {
        guard let version = appUpdate() else { return [] }
        return [ResultSection(title: String(localized: "Updates", comment: "Launcher section title for extension updates"), rows: [.appUpdate(version)])]
    }

    /// The suggestions' row naming extensions with updates, such as "Hacker News 0.6.0 and Lobsters
    /// 1.2.0"; none when every installed extension is current.
    private var extensionUpdateRows: [ResultSection] {
        let updates = extensionUpdates()
        guard !updates.isEmpty else { return [] }
        let names = ListFormatter.localizedString(byJoining: updates.map { String(localized: "\($0.name) \($0.version)", comment: "An extension and its new version in the Extension Updates row") })
        return [ResultSection(title: String(localized: "Updates", comment: "Launcher section title for extension updates"), rows: [.extensionUpdates(names)])]
    }

    /// Built-in commands the empty launcher offers to try, in this order, while they have never been
    /// used: the search scopes first, since each changes what typing does.
    static let tryOrder: [CoreCommand] = [.files, .clipboard, .contacts, .notes, .emoji, .define, .translate, .ai, .newSnippet, .newQuicklink, .caffeinate, .focus, .colorPicker, .menuItems]
    static let tryLimit = 4
    static let usedCommandLimit = 3

    /// The empty launcher invites typing rather than browsing: updates, favorites, the apps and
    /// commands used most, then at most `tryLimit` built-in commands not used yet. Every other
    /// command, Settings and Reload Configuration appear once their name is typed.
    private func showSuggestions() {
        let favorites = config.favoriteApps.compactMap { id in index.apps.first { $0.id == id } }.map(ResultRow.app)
        let apps = index.suggestions(usage: usage).filter { !config.favoriteApps.contains($0.id) }.map(ResultRow.app)
        let commands = usage.top(prefix: "core:", limit: Self.usedCommandLimit).compactMap { CoreCommand(rawValue: String($0.dropFirst(5))) }.map(ResultRow.core)
        let untried = Self.tryOrder.filter { usage.score("core:" + $0.rawValue) == 0 }.prefix(Self.tryLimit).map(ResultRow.core)
        var result = appUpdateRows + extensionUpdateRows
        if !favorites.isEmpty { result.append(ResultSection(title: String(localized: "Favorites", comment: "Launcher section title for favorite apps"), rows: favorites)) }
        if !(apps + commands).isEmpty { result.append(ResultSection(title: String(localized: "Suggestions", comment: "Launcher section title for suggested apps"), rows: apps + commands)) }
        if !untried.isEmpty { result.append(ResultSection(title: Self.tryTitle, rows: Array(untried), showsKinds: false)) }
        sections = result
    }
    /// The section title when a caffeinate command's duration wasn't understood, over the usual choices.
    static let caffeinateChoicesTitle = String(localized: "Choose a Duration", comment: "Launcher section title when the text after caffeinate isn't a duration such as 30m or 1h; the rows below are the usual durations")
    static let fallbackTitle = String(localized: "Search Elsewhere", comment: "Launcher section title for the rows offered when a search matched nothing")
    /// The section title over the places offered after a file search on its own found nothing.
    static func noFilesTitle(_ term: String) -> String {
        String(localized: "No Files Match “\(term, format: .verbatim)”", comment: "Launcher section title over the rows offered when a file search finds nothing; the value is the typed name")
    }
    static let tryTitle = String(localized: "Try", comment: "Launcher section title on the empty launcher for a few built-in commands the owner has not used yet")

    var showingNotes: Bool {
        let q = routedQuery.trimmingCharacters(in: .whitespaces).lowercased()
        return q == "notes" || q == "note" || q.hasPrefix("note ")
    }
    var searchRecoveryMessage: String? {
        if showingNotes { return notes.loadMessage }
        var messages: [String] = []
        if (query.isEmpty || searchesAppIndex) && index.unavailable {
            messages.append(String(localized: "Spotlight couldn’t start app discovery. Existing app results have been kept."))
        }
        if filesUnavailable { messages.append(String(localized: "Spotlight couldn’t start file search.")) }
        return messages.isEmpty ? nil : (messages + [String(localized: "Check Spotlight availability, then retry.")]).joined(separator: " ")
    }
    var searchRetryTitle: String { showingNotes ? String(localized: "Retry Loading Notes", comment: "Button") : String(localized: "Retry Spotlight", comment: "Button") }
    func retrySearch() {
        guard searchRecoveryMessage != nil else { return }
        if showingNotes { notes.reload() }
        else if index.unavailable { index.start() }
        let selected = selectedRow?.id
        refresh()
        if let selected, let offset = rows.firstIndex(where: { $0.id == selected }) { selection = offset }
    }
    /// Starts a file search for `term` and the pending status behind it. `alone` is `/term` or the
    /// Files scope, where a finished search with nothing found says so instead of an empty list.
    /// The pending state is set before asking, so a reply that arrives at once still clears it.
    private func searchFiles(_ term: String, generation gen: Int, limit: Int, alone: Bool) {
        if term.count >= 2 {
            awaitingFilesAlone = alone
            let work = DispatchWorkItem { [weak self] in
                guard let self, gen == self.generation, self.fileRows.isEmpty else { return }
                self.searchingFiles = true
            }
            fileSearchStatusWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.fileSearchStatusDelay, execute: work)
        }
        filesPending = true
        files.search(term) { [weak self] result in
            guard let self else { return }
            if gen == self.generation { self.filesPending = false }
            self.receiveFiles(result, term: term, generation: gen, limit: limit, alone: alone)
        }
    }

    /// Clears the pending file status, as a reply, a new query or leaving a scope does.
    private func endFileSearchStatus() {
        fileSearchStatusWork?.cancel()
        fileSearchStatusWork = nil
        searchingFiles = false
        awaitingFilesAlone = false
    }

    /// The line shown when there are no result rows: the pending file search, nothing while a lone
    /// file search is about to answer, or the notice.
    var emptyStateMessage: String {
        if searchingFiles { return String(localized: "Searching files…", comment: "Launcher status while a file search is in progress") }
        if awaitingFilesAlone { return "" }
        return notice ?? (query.isEmpty ? String(localized: "Type to search", comment: "Launcher notice with an empty search") : String(localized: "No results", comment: "Launcher notice when nothing matches"))
    }

    private func receiveFiles(_ result: FileSearch.SearchResult, term: String, generation: Int, limit: Int, alone: Bool) {
        deliver(generation) { model in
            model.endFileSearchStatus()
            switch result {
            case .success(let hits):
                model.fileRows = hits.prefix(limit).map(ResultRow.file); model.filesUnavailable = false
                if alone && hits.isEmpty {
                    if term.count < HomeFileSearch.minimumTermLength { model.notice = SearchScope.files.prompt } else { model.fileFallbackTerm = term }
                }
            case .failure: model.fileRows = []; model.filesUnavailable = true
            }
        }
    }

    var showingClipboard: Bool {
        let q = routedQuery.trimmingCharacters(in: .whitespaces).lowercased()
        return q == "clip" || q.hasPrefix("clip ")
    }
    /// What the chat's @ picker offers: recent clipboard text and notes, snapshotted when chosen.
    /// A note with unsaved edits contributes the text on screen. Images and unreadable notes are
    /// left out of this first version. Notes match without scanning files (resident text, title or
    /// preview), and only the offered notes' text is read.
    func contextCandidates(_ query: String) -> [ChatAttachment] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let formatter = RelativeDateTimeFormatter()
        // Anything from the last minute reads as just now, including a copy stamped a moment ahead.
        let age: (Date) -> String = { date in
            Date().timeIntervalSince(date) < 60 ? String(localized: "just now", comment: "Age of a clipboard item or note offered as AI Chat context") : formatter.localizedString(for: date, relativeTo: Date())
        }
        let clips = clipboard.recent(limit: 16, matching: term).filter {
            $0.kind == .text && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && (term.isEmpty || $0.text.localizedCaseInsensitiveContains(term))
        }.prefix(8).map { clip in
            let first = clip.text.split(whereSeparator: \.isNewline).first.map(String.init) ?? clip.text
            return ChatAttachment(id: "clip:\(clip.id)", kind: .clipboard, title: String(first.trimmingCharacters(in: .whitespaces).prefix(60)),
                                  detail: String(localized: "Clipboard · \(age(clip.copiedAt))", comment: "AI Chat context detail; the value is an age such as 5 minutes ago"), text: clip.text)
        }
        let found = notes.search(term, limit: 16).filter { $0.readError == nil }.prefix(8).compactMap { note in
            notes.text(of: note.id).map { text in
                ChatAttachment(id: "note:" + note.id, kind: .note, title: note.title,
                               detail: String(localized: "Note · edited \(age(note.modified))", comment: "AI Chat context detail; the value is an age such as 5 minutes ago"), text: text)
            }
        }
        return Array(clips) + Array(found)
    }

    var clipboardMessage: String? { showingClipboard ? clipboard.state.message : nil }
    var clipboardRetrying: Bool { clipboard.state == .retrying }
    func retryClipboard() { guard showingClipboard else { return }; clipboard.retry() }
    private func refreshClipboardResults() {
        let selected = selectedRow?.id
        let q = routedQuery.trimmingCharacters(in: .whitespaces)
        let term = q.dropFirst(4).trimmingCharacters(in: .whitespaces)
        let clips = clipboard.recent(limit: 12, matching: term).map { ResultRow.clip($0) }
        sections = clips.isEmpty ? [] : [ResultSection(title: String(localized: "Clipboard History", comment: "Launcher section title"), rows: clips)]
        notice = clipboard.state.message == nil ? (term.isEmpty ? String(localized: "No clipboard history yet") : String(localized: "No matching clipboard items")) : nil
        if let selected, let index = rows.firstIndex(where: { $0.id == selected }) { selection = index }
        else { selection = 0 }
    }

    /// Searches only files (`/term`), contacts (`@term`) or clipboard history (`clip term`), the typed
    /// shortcuts that the Contacts, Files and Clipboard scopes and their one-go queries route through.
    /// Contacts asks for access only here, once there is something to search. False for any other query.
    private func searchSingleSource(_ q: String, generation gen: Int) -> Bool {
        if q.hasPrefix("/") {
            let term = String(q.dropFirst()).trimmingCharacters(in: .whitespaces)
            sections = []
            searchFiles(term, generation: gen, limit: 8, alone: true)
            return true
        }
        if q.hasPrefix("@") {
            let term = String(q.dropFirst()).trimmingCharacters(in: .whitespaces)
            sections = []
            searchContacts(term, true) { [weak self] hits in
                self?.deliver(gen) { $0.cacheContactImages(hits); $0.contactRows = hits.map { .contact($0) } }
            }
            return true
        }
        if showingClipboard {
            prefixBranch = "clip"
            refreshClipboardResults()
            return true
        }
        return false
    }

    /// Contacts and files found for the previous query stay visible while their replacements are
    /// fetched, narrowed to rows that still match, so the bottom of the list does not empty and
    /// refill on every keystroke.
    private func refresh() {
        let wasMerged = searchesAppIndex
        let previousContacts = contactRows, previousFiles = fileRows
        let previousBranch = prefixBranch
        prefixBranch = nil
        var keepsCalculation = false
        defer {
            if !keepsCalculation { calculationAnchor = nil; releaseHeldCalculation() }
            if previousBranch == "clip" && prefixBranch != "clip" { clipboard.endSearchSession() }
        }
        searchesAppIndex = false
        filesPending = false
        selection = 0
        generation += 1
        let gen = generation
        immediate = []; contactRows = []; fileRows = []
        fileFallbackTerm = nil
        filesUnavailable = false
        endFileSearchStatus()
        notice = nil
        actionFeedback = nil
        wifiJoin = nil
        if !worktreeBusy { worktreeRemoval = nil }
        worktreeOutcome = nil
        entryForm = nil
        files.cancel()
        notesSearch?.cancel()
        notesSearch = nil
        scopeRun?.cancel()
        if !showingDictionary { dictionary.clear() }
        if let ext = scopedExtension { refreshScope(ext, input: query.trimmingCharacters(in: .whitespaces), generation: gen); return }
        if let source = searchScope, source.waitsForInput, query.trimmingCharacters(in: .whitespaces).isEmpty {
            sections = []
            notice = source.prompt
            return
        }
        let q = routedQuery.trimmingCharacters(in: .whitespaces)
        if searchScope != nil || SearchScope.oneShot(query) != nil, searchSingleSource(q, generation: gen) { return }
        if showingServers {
            sections = []
            servers.refresh()
            refreshServerResults()
            return
        }
        if showingPasteQueue {
            sections = []
            refreshPasteQueueResults()
            return
        }
        if showingWorktrees {
            sections = []
            servers.refresh()
            worktrees.refresh(folders: agentFolders.map(\.folder))
            refreshWorktreeResults()
            return
        }
        if showingMenuItems {
            sections = []
            if config.searchMenuItems { menuItems.loadIfNeeded() }
            refreshMenuResults(keepingSelection: false)
            return
        }
        if showingAppleShortcuts {
            sections = []
            if searchesSecondarySources { appleShortcuts.refresh() }
            refreshShortcutResults()
            return
        }
        guard !q.isEmpty else { showSuggestions(); return }

        if let term = DictionaryQuery.term(routedQuery) { dictionary.input = term; sections = []; return }
        if let term = CatalogQuery.term(routedQuery) {
            extensions.configURL = actionConfigURL
            extensions.reload()
            catalog.manager = { [weak self] in self?.extensions ?? ExtensionManager() }
            catalog.openSettings = { [weak self] in self?.dismiss(); self?.onNote(.extensionSettings) }
            catalog.checkForAppUpdates = { [weak self] in self?.dismiss(); self?.onNote(.checkForUpdates) }
            catalog.useExtension = { [weak self] name in self?.query = name + " "; self?.searchFocusRequest = UUID() }
            catalog.turnOn = { [weak self] ext in
                guard let self else { return }
                self.query = ""
                self.pendingExtension = ExtensionPermissionRequest(extensionItem: ext, input: "", hosts: self.extensions.missingHosts(ext),
                                                                   secrets: self.extensions.missingSecrets(ext),
                                                                   servers: self.extensions.missingServers(ext),
                                                                   location: self.extensions.missingLocation(ext))
            }
            catalog.input = term; sections = []; return
        }
        if showingTranslation { sections = []; return }
        if CaffeinateCommand.matches(q) { refreshCaffeinateResults(preservingSelection: false); return }
        if FocusCommand.parse(q) != nil { refreshFocusResults(); return }
        if BreakCommand.parse(q) != nil { refreshBreakResults(); return }
        if q.lowercased() == "emoji" {
            sections = []
            DispatchQueue.main.async { [weak self] in
                guard let self, self.query.trimmingCharacters(in: .whitespaces).lowercased() == "emoji" else { return }
                self.query = ":"
            }
            return
        }
        if LauncherRouting.snippetCreatePhrases.contains(q.lowercased()) || LauncherRouting.quicklinkCreatePhrases.contains(q.lowercased()) {
            let command: CoreCommand = LauncherRouting.snippetCreatePhrases.contains(q.lowercased()) ? .newSnippet : .newQuicklink
            sections = [ResultSection(title: "Volant", rows: [.core(command)])]
            return
        }
        if ["volant settings", "reload", "reload config", "reload configuration"].contains(q.lowercased()) {
            sections = [ResultSection(title: "Volant", rows: [q.lowercased().contains("reload") ? .reloadConfig : .settings])]
            return
        }
        let settingTerms = q.lowercased().split(whereSeparator: { $0.isWhitespace })
        if settingTerms.count > 1 && settingTerms.contains("settings") {
            let panes = SystemSettingsDestination.search(q).map { ResultRow.systemSettings($0) }
            if !panes.isEmpty {
                sections = [ResultSection(title: String(localized: "System Settings", comment: "Launcher section title for System Settings panes"), rows: panes)]
                return
            }
        }
        if q.lowercased() == "notes" { enterNotes(from: previousBranch); sections = [ResultSection(title: String(localized: "Notes", comment: "Launcher section title"), rows: notes.search("").map { .note($0) } + [.newNote("")])]; return }
        if connectivitySource != nil { refreshConnectivity(); return }
        if AudioRouteQuery(q) != nil { refreshAudioRoutes(); return }
        if VolumeCommand.matches(q) {
            refreshVolumeResults()
            return
        }
        if showingACP { sections = []; return }
        if showingRex {
            if !rex.connected { rex.connect() }
            refreshRexResults()
            return
        }
        if showingAgents {
            refreshAgentResults()
            return
        }
        if (q.hasPrefix("/") || q.hasPrefix("@")) && searchSingleSource(q, generation: gen) { return }
        if q.lowercased() == "cal" || q.lowercased() == "today" || q.lowercased().hasPrefix("cal ") {
            sections = []
            agenda.upcoming { [weak self] outcome in
                self?.deliver(gen) { model in
                    switch outcome {
                    case .denied:
                        model.notice = String(localized: "Calendar access is off. Enable it in System Settings, Privacy & Security, Calendars.")
                        model.immediate = []
                    case .events(let events):
                        model.notice = events.isEmpty ? String(localized: "Nothing scheduled through tomorrow.") : nil
                        let today = events.filter { Calendar.current.isDateInToday($0.start) }
                        let tomorrow = events.filter { !Calendar.current.isDateInToday($0.start) }
                        model.immediate = []
                        if !today.isEmpty { model.immediate.append(ResultSection(title: String(localized: "Today", comment: "Launcher section title for today's calendar events"), rows: today.map { .event($0) })) }
                        if !tomorrow.isEmpty { model.immediate.append(ResultSection(title: String(localized: "Tomorrow", comment: "Launcher section title for tomorrow's calendar events"), rows: tomorrow.map { .event($0) })) }
                    }
                }
            }
            return
        }
        if q.hasPrefix(":") {
            let rows = emojiSearch(String(q.dropFirst())).map { ResultRow.emoji($0) }
            sections = rows.isEmpty ? [] : [ResultSection(title: String(localized: "Emoji", comment: "Launcher section title"), rows: rows)]
            return
        }
        if q.lowercased() == "snip" || q.lowercased().hasPrefix("snip ") {
            let rows = SnippetExpander.search(config.snippets, q.dropFirst(4).trimmingCharacters(in: .whitespaces)).map { ResultRow.snippet($0) }
            sections = [ResultSection(title: String(localized: "Snippets", comment: "Launcher section title"), rows: rows + [.core(.newSnippet)])]
            return
        }
        if q.lowercased() == "ext" || q.lowercased().hasPrefix("ext ") {
            let rest = q.dropFirst(3).trimmingCharacters(in: .whitespaces)
            let parts = rest.split(separator: " ", maxSplits: 1).map(String.init)
            let name = parts.first ?? ""
            let input = parts.count > 1 ? parts[1] : ""
            extensions.configURL = actionConfigURL
            if previousBranch == "ext" { extensions.loadIfNeeded() } else { extensions.reload() }
            prefixBranch = "ext"
            let rows = extensions.search(name).map { ResultRow.extensionRun($0, input: input) }
            notice = rows.isEmpty ? String(localized: "No matching extensions. Manage extensions in Settings → Extensions.") : nil
            sections = rows.isEmpty ? [] : [ResultSection(title: String(localized: "Extensions", comment: "Launcher section title"), rows: rows)]
            return
        }
        if q.lowercased() == "note" || q.lowercased().hasPrefix("note ") {
            let term = q.dropFirst(4).trimmingCharacters(in: .whitespaces)
            enterNotes(from: previousBranch)
            showNotes(notes.search(term), term: term)
            notesSearch = notes.searchFiles(term) { [weak self] found in
                guard let self, gen == self.generation else { return }
                self.showNotes(found, term: term, preservingSelection: true)
            }
            return
        }
        if showingClipboard && searchSingleSource(q, generation: gen) { return }

        searchesAppIndex = true
        onCalculationQuery(q)
        immediate = mergedSections(for: q)
        keepsCalculation = holdCalculation(for: q)
        let letters = q.filter(\.isLetter).count
        let searchesContacts = searchesSecondarySources && letters >= 2 && q.count <= 40
        let searchesFiles = searchesSecondarySources && q.count >= 3
        if wasMerged {
            let needle = q.lowercased()
            if searchesContacts {
                contactRows = previousContacts.filter { if case .contact(let c) = $0 { return Self.contact(c, matches: needle) }; return false }
            }
            if searchesFiles {
                fileRows = previousFiles.filter { if case .file(let f) = $0 { return Self.file(f, matches: q) }; return false }
            }
        }
        filesPending = searchesFiles
        compose(preservingSelection: false)
        if searchesSecondarySources && q.count >= 2 { appleShortcuts.refresh() }

        if searchesContacts {
            searchContacts(q, false) { [weak self] hits in
                let needle = q.lowercased()
                let tight = Array(hits.filter { Self.contact($0, matches: needle) }.prefix(3))
                self?.deliver(gen) { $0.cacheContactImages(tight); $0.contactRows = tight.map { .contact($0) } }
            }
        }
        if searchesFiles {
            searchFiles(q, generation: gen, limit: 5, alone: false)
        }
    }

    /// The default search's synchronous sections, in display order: alias, calculator, snippets,
    /// quicklinks, extensions, applications, System Settings panes, Volant commands and shortcuts.
    private func mergedSections(for q: String) -> [ResultSection] {
        var immediate: [ResultSection] = []
        if let weatherQuery = WeatherQuery.parse(q) {
            if let answer = weatherStore.answer(for: weatherQuery) {
                immediate.append(ResultSection(title: String(localized: "Weather", comment: "Launcher section title for the weather card"),
                                               rows: [answer == .needsLocation ? .privacySettings(.location) : .weather(weatherQuery, answer)]))
            }
        } else {
            weatherStore.cancel()
        }
        let answers = CalculationAnswer.answers(for: q).enumerated().map { ResultRow.calculation($0.element, slot: $0.offset) }
        let builtins: [(String, ResultRow)] = [("Volant Settings", .settings), ("Reload Configuration", .reloadConfig)]
        // A query that names a scope, such as `people`, puts its command first so Return or Tab enters it.
        let scopeCommand = SearchScope.command(for: q)?.command
        if let scopeCommand { immediate.append(ResultSection(title: "Volant", rows: [.core(scopeCommand)])) }
        let matchingCommands = CoreCommand.search(q).filter { $0 != scopeCommand }.map(ResultRow.core) + builtins.filter { $0.0.localizedCaseInsensitiveContains(q) }.map { $0.1 }
        let words = q.split(separator: " ", maxSplits: 1).map(String.init)
        let head = words.first?.lowercased() ?? ""
        let tail = words.count > 1 ? words[1] : ""
        if let target = config.aliases[head] ?? config.aliases.sorted(by: { $0.key < $1.key }).first(where: { $0.key.lowercased() == head })?.value, words.count == 1, let app = index.resolveAlias(target) {
            immediate.append(ResultSection(title: String(localized: "Alias", comment: "Launcher section title for the app an alias opens"), rows: [.app(app)]))
        }
        if !answers.isEmpty { immediate.append(ResultSection(title: ResultSection.calculatorTitle, rows: answers)) }
        let showsPickedColor = pickedColor != nil && LauncherRouting.colorPickerPhrases.contains(q.lowercased())
        if let pickedColor, showsPickedColor {
            immediate.append(ResultSection(title: ResultSection.pickedColorTitle,
                                           rows: PickedColor.Format.allCases.map { .pickedColor(pickedColor, $0) } + [.pickAnotherColor]))
        }
        let snips = config.snippets.filter { $0.keyword.lowercased() == q.lowercased() }.map { ResultRow.snippet($0) }
        if !snips.isEmpty { immediate.append(ResultSection(title: String(localized: "Snippets", comment: "Launcher section title"), rows: snips)) }
        let links = QuicklinkResolver.search(config.quicklinks, head).map { ResultRow.quicklink($0, query: tail) }
        if !links.isEmpty { immediate.append(ResultSection(title: String(localized: "Quicklinks", comment: "Launcher section title"), rows: links)) }
        extensions.configURL = actionConfigURL
        // Everyday search shows only extensions that are on; `ext` and the catalog list the rest.
        let extensionRows = extensions.commandMatches(q).filter { $0.extensionItem.enabled && !$0.extensionItem.communityBlocked }
            .map { ResultRow.extensionRun($0.extensionItem, input: $0.input) }
        if !extensionRows.isEmpty { immediate.append(ResultSection(title: String(localized: "Extensions", comment: "Launcher section title"), rows: extensionRows)) }
        let aliased = Set(immediate.flatMap(\.rows).map(\.id))
        let apps = index.search(q, limit: 6, usage: usage).map { ResultRow.app($0) }.filter { !aliased.contains($0.id) }
        if !apps.isEmpty { immediate.append(ResultSection(title: String(localized: "Applications", comment: "Launcher section title"), rows: apps)) }
        let toggles = SystemToggle.search(q)
        let defaults = toggles.isEmpty ? nil : globalDefaults()
        let actions = SystemAction.search(q).map(ResultRow.systemAction)
            + toggles.map { ResultRow.systemToggle($0, on: systemToggleStates[$0] ?? $0.state(inGlobalDefaults: defaults)) }
            + AppSettingToggle.search(q).compactMap { toggle in appSettings.state(toggle).map { ResultRow.appSetting(toggle, on: $0) } }
        if !actions.isEmpty { immediate.append(ResultSection(title: String(localized: "System", comment: "Launcher section title for system actions such as Lock Screen"), rows: actions)) }
        let panes = SystemSettingsDestination.search(q).map { ResultRow.systemSettings($0) }
        if !panes.isEmpty { immediate.append(ResultSection(title: String(localized: "System Settings", comment: "Launcher section title for System Settings panes"), rows: panes)) }
        // After a pick, Pick Another Color below the formats stands in for the Pick Color command.
        let commandRows = showsPickedColor ? matchingCommands.filter { $0 != .core(.colorPicker) } : matchingCommands
        if !commandRows.isEmpty { immediate.append(ResultSection(title: "Volant", rows: commandRows)) }
        let shortcuts = appleShortcuts.matches(q).prefix(6).map(ResultRow.appleShortcut)
        if !shortcuts.isEmpty { immediate.append(ResultSection(title: ResultSection.appleShortcutsTitle, rows: shortcuts)) }
        let named = scopeCommand != nil || !aliased.isEmpty
        return named ? immediate : Self.leadingWithFavorite(immediate, query: q, bonus: usage.bonus)
    }

    /// Puts a well-used app, command, system action or settings pane first when its title match and use
    /// together beat the result that would lead, scored the way apps are among themselves. The favorite
    /// must be used more than that result, so without learned use the order never changes. Callers skip
    /// queries that name something outright: an alias, a scope, a sum, a snippet or an extension.
    static func leadingWithFavorite(_ sections: [ResultSection], query: String, bonus: (String) -> Double) -> [ResultSection] {
        guard let leader = sections.first?.rows.first else { return sections }
        let match = { (row: ResultRow) in row.favoriteTitle.flatMap { FuzzyMatcher.score(query: query, candidate: $0) }.map(Double.init) }
        let use = bonus(leader.id)
        var best = (id: leader.id, score: (match(leader) ?? 0) + use)
        for row in sections.flatMap(\.rows) {
            let rowUse = bonus(row.id)
            guard rowUse > use, let score = match(row), score + rowUse > best.score else { continue }
            best = (row.id, score + rowUse)
        }
        return best.id == leader.id ? sections : promoting(best.id, in: sections)
    }

    /// Records the answer when the query has one; otherwise keeps the last answer visible while the
    /// query is still an edit of the one that produced it, for at most the hold duration. Returns
    /// whether calculator state should survive this refresh.
    private func holdCalculation(for q: String) -> Bool {
        if let section = immediate.first(where: { $0.title == ResultSection.calculatorTitle }), case .calculation(let answer, _)? = section.rows.first {
            calculationAnchor = (q, answer)
            releaseHeldCalculation()
            return true
        }
        guard let anchor = calculationAnchor, q.hasPrefix(anchor.query) || anchor.query.hasPrefix(q) else { return false }
        if heldCalculation == nil {
            heldCalculation = anchor.answer
            let expiry = DispatchWorkItem { [weak self] in
                self?.calculationAnchor = nil
                self?.releaseHeldCalculation()
            }
            holdExpiry = expiry
            DispatchQueue.main.asyncAfter(deadline: .now() + calculationHoldDuration, execute: expiry)
        }
        return true
    }

    private func releaseHeldCalculation() {
        holdExpiry?.cancel()
        holdExpiry = nil
        if heldCalculation != nil { heldCalculation = nil }
    }

    /// Reads the notes folder when the notes source is entered, not on every keystroke inside it.
    /// Edits made in Volant update the store directly, so typing never needs a fresh read.
    private func enterNotes(from previousBranch: String?) {
        if previousBranch != "notes" { notes.reload() }
        prefixBranch = "notes"
    }

    /// A contact shown for a typed name: some word of the name, or the whole name, starts with it.
    static func contact(_ contact: ContactEntry, matches needle: String) -> Bool {
        let name = contact.name.lowercased()
        return name.hasPrefix(needle) || name.split(separator: " ").contains { $0.hasPrefix(needle) }
    }

    /// A file kept from the previous query while its replacement search runs: its name still
    /// contains the query, as Spotlight's case- and diacritic-insensitive name search requires.
    static func file(_ file: FileEntry, matches term: String) -> Bool {
        file.url.lastPathComponent.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    /// By default dictation goes to the clipboard and the paste stays the owner's keystroke. When
    /// the owner has chosen Type at the cursor, dictation from the global hotkey is typed into the
    /// app in front by the input helper instead, the only part of Volant that uses Accessibility;
    /// dictation from inside the launcher always copies, because Volant itself is in front. From
    /// the launcher, status appears in its feedback line; from the global hotkey
    /// (`surface: .indicator`) it appears in the floating indicator so the owner's app keeps focus.
    /// Parakeet writes its text in one pass after release, so with it Volant types once at the end
    /// even when Type while speaking is on, and the finished text can take the Apple Intelligence cleanup.
    func toggleDictation(stopHint: String = String(localized: "press Return to stop", comment: "Dictation hint, inserted into Listening… %@, or Escape to cancel."), surface: DictationSurface = .launcher) {
        if dictation.isListening { finishDictation(); return }
        dictationSurface = surface
        dictationReported = false
        dictationVolumeProblem = nil
        dictationTyping?.cancel()
        dictationTyping = nil
        dictation.onFinalPhrase = nil
        let availability = SpeechDictation.availability(for: config.dictationEngine)
        guard availability.isReady else {
            if surface == .indicator {
                dictationIndicator.finish(availability.reason ?? String(localized: "Dictation is unavailable."), outcome: .failed)
            } else {
                actionFeedback = availability.reason
            }
            return
        }
        let typesWhileSpeaking = config.dictationTypesWhileSpeaking && config.dictationEngine == .apple
        dictation.engine = config.dictationEngine
        dictation.removesFillers = config.dictationRemovesFillers
        dictation.formatsSpokenText = config.dictationFormatsSpokenText
        dictation.cleansUpWithAppleIntelligence = config.dictationCleansUpWithAppleIntelligence
            && !(surface == .indicator && config.dictationOutput == .type && typesWhileSpeaking)
        dictation.vocabulary = config.dictationVocabulary
        dictation.fixesCloseMatches = config.dictationFixesCloseMatches
        if surface == .indicator, config.dictationOutput == .type, let inputHost {
            let typing = DictationTypingSession(client: inputHost,
                                                timing: typesWhileSpeaking ? .whileSpeaking : .whenFinished)
            dictationTyping = typing
            dictation.onFinalPhrase = { [weak typing] phrase in typing?.phraseFinalized(phrase) }
            typing.start()
        }
        if surface == .indicator {
            dictationIndicator.listen(stopHint: stopHint)
        } else {
            actionFeedback = String(localized: "Listening… \(stopHint), or Escape to cancel.", comment: "Dictation feedback; the value is a hint such as press Return to stop")
        }
        dictation.start { [weak self] _ in
            guard let self, case .failed(let reason) = self.dictation.phase else { return }
            self.endDictationTyping()
            self.reportDictation(reason, outcome: .failed)
        }
    }

    /// Escape discards what was heard rather than copying it, so the microphone can always be
    /// stopped without touching the clipboard. Once transcription has begun it runs to the end.
    func cancelDictation() {
        guard dictation.isListening else { return }
        endDictationTyping()
        dictation.cancel()
        reportDictation(String(localized: "Dictation cancelled."), outcome: .cancelled)
    }

    /// Whether the current dictation types at the cursor, which is when Return finishes it.
    var dictationTypesAtCursor: Bool { dictationTyping != nil }

    func finishDictation() {
        guard dictation.isListening else { return }
        if dictationSurface == .indicator { dictationIndicator.transcribing() } else { actionFeedback = String(localized: "Transcribing…", comment: "Dictation feedback") }
        dictation.stop { [weak self] transcript in
            guard let self else { return }
            if let typing = self.dictationTyping, transcript != nil {
                self.dictationTyping = nil
                self.dictation.onFinalPhrase = nil
                typing.finish(transcript: transcript) { [weak self] outcome in self?.reportTyping(outcome, transcript: transcript) }
                return
            }
            self.endDictationTyping()
            guard let transcript else {
                if case .failed(let reason) = self.dictation.phase { self.reportDictation(reason, outcome: .failed) }
                else { self.reportDictation(String(localized: "Nothing was heard.", comment: "Dictation feedback"), outcome: .nothing) }
                return
            }
            self.copy(transcript)
            let message = self.dictationSurface == .indicator
                ? String(localized: "Copied \(transcript.count) characters — press ⌘V to paste.", comment: "Dictation indicator after copying the transcript")
                : String(localized: "Copied \(transcript.count) characters. Press Command-V to paste.", comment: "Launcher feedback after copying the dictation transcript")
            self.reportDictation(message, outcome: .copied)
        }
    }

    /// Reports how typing ended. When the helper refused or was unavailable, the transcript is
    /// copied as it would have been without typing, and the reason is shown.
    private func reportTyping(_ outcome: DictationTypingSession.Outcome, transcript: String?) {
        switch outcome {
        case .nothing:
            reportDictation(outcome.message, outcome: .nothing)
        case .typed, .pasted:
            reportDictation(outcome.message, outcome: .typed)
        case .copy:
            if let transcript { copy(transcript) }
            reportDictation(outcome.message, outcome: .copied)
        }
    }

    /// Stops typing for this dictation without a result, after Escape or a failure.
    private func endDictationTyping() {
        dictationTyping?.cancel()
        dictationTyping = nil
        dictation.onFinalPhrase = nil
    }

    /// Lowers the output once the microphone is live and restores it as soon as listening ends,
    /// whether dictation finished, was cancelled or failed. Transcription after release runs at
    /// the restored level. Volume problems never interrupt dictation; they are only reported.
    /// With sounds on, a start sound plays first and the volume drops only after it, and a stop
    /// sound plays at the restored level when listening finishes or is cancelled; failures are silent.
    /// A recognition failure while the indicator is listening has no completion callback, so it
    /// is reported here rather than leaving the indicator stuck on Listening.
    private func dictationPhaseChanged(_ phase: SpeechDictation.Phase) {
        let previous = previousDictationPhase
        previousDictationPhase = phase
        dictationVolume.onProblem = { [weak self] problem in self?.noteDictationVolumeProblem(problem) }
        let plan = DictationSounds.plan(from: previous, to: phase, sounds: config.dictationPlaysSounds, lowersVolume: config.dictationLowersVolume)
        if plan.restore, let problem = dictationVolume.restore() { noteDictationVolumeProblem(problem) }
        if let sound = plan.sound { dictationSounds.play(sound) }
        if let delay = plan.lowerAfter {
            let lower = { [weak self] in
                guard let self, self.dictation.isListening, let problem = self.dictationVolume.lower() else { return }
                self.noteDictationVolumeProblem(problem)
            }
            if delay > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: lower) } else { lower() }
        }
        if case .failed(let reason) = phase, dictationSurface == .indicator, dictationIndicator.isListening {
            endDictationTyping()
            reportDictation(reason, outcome: .failed)
        }
    }

    /// Shows a volume problem now and keeps it for the dictation's final message.
    private func noteDictationVolumeProblem(_ problem: String) {
        if dictationSurface == .indicator {
            dictationIndicator.note(volumeProblem: problem)
            return
        }
        dictationVolumeProblem = problem
        actionFeedback = [actionFeedback, problem].compactMap { $0 }.joined(separator: " ")
    }

    /// Sets a dictation's final message, followed by any volume problem it ran into. The
    /// indicator adds its own recorded volume problem.
    private func reportDictation(_ message: String, outcome: DictationIndicatorModel.Outcome) {
        guard !dictationReported else { return }
        dictationReported = true
        if dictationSurface == .indicator {
            dictationIndicator.finish(message, outcome: outcome)
        } else {
            actionFeedback = [message, dictationVolumeProblem].compactMap { $0 }.joined(separator: " ")
        }
        dictationVolumeProblem = nil
    }

    /// Puts a lowered output back before Volant quits.
    func restoreDictationVolume() {
        dictationVolume.restore()
    }

    /// Row images are built once per result set. Building an NSImage inside a row body rebuilds it
    /// on every redraw, which is the cost issue #33 describes for application icons. Called only
    /// for the current generation, so a late reply for an old query cannot replace thumbnails.
    private func cacheContactImages(_ entries: [ContactEntry]) {
        var images: [String: NSImage] = [:]
        for entry in entries {
            if let data = entry.thumbnail, let image = NSImage(data: data) { images[entry.id] = image }
        }
        rowState.contactImages = images
    }

    private func deliver(_ gen: Int, _ apply: (LauncherModel) -> Void) {
        guard gen == generation else { return }
        apply(self)
        compose()
    }

    /// Shows the `note` prefix results: matches found at once, then the full-text matches for the same query,
    /// which keep the selected row by identity.
    private func showNotes(_ found: [Note], term: String, preservingSelection: Bool = false) {
        let selectedID = preservingSelection ? selectedRow?.id : nil
        var rows = found.map { ResultRow.note($0) }
        if !term.isEmpty { rows.append(.newNote(term)) }
        sections = rows.isEmpty ? [] : [ResultSection(title: term.isEmpty ? String(localized: "Recent Notes", comment: "Launcher section title") : String(localized: "Notes", comment: "Launcher section title"), rows: rows)]
        if let selectedID, let index = self.rows.firstIndex(where: { $0.id == selectedID }) { selection = index }
        else if preservingSelection { selection = 0 }
    }

    /// Keeps the selected row by identity when async sections arrive above it.
    private func compose(preservingSelection: Bool = true) {
        let selectedID = preservingSelection ? selectedRow?.id : nil
        var out = immediate
        if !contactRows.isEmpty { out.append(ResultSection(title: String(localized: "Contacts", comment: "Launcher section title"), rows: contactRows)) }
        if !fileRows.isEmpty { out.append(ResultSection(title: String(localized: "Files", comment: "Launcher section title"), rows: fileRows)) }
        let text = query.trimmingCharacters(in: .whitespaces)
        if out.isEmpty, searchesAppIndex, heldCalculation == nil, !filesPending, !text.isEmpty {
            let rows = FallbackSearch.choices(for: text, aiChat: canTabToAIChat).map { ResultRow.fallback($0, text) }
            out = [ResultSection(title: Self.fallbackTitle, rows: rows, showsKinds: false)]
        } else if out.isEmpty, let term = fileFallbackTerm {
            let rows = FallbackSearch.choices(for: term, aiChat: true, everywhere: true).map { ResultRow.fallback($0, term) }
            out = [ResultSection(title: Self.noFilesTitle(term), rows: rows, showsKinds: false)]
        }
        sections = Self.promoting(usage.choice(forQuery: query.trimmingCharacters(in: .whitespaces)), in: out)
        if let selectedID, let i = rows.firstIndex(where: { $0.id == selectedID }) { selection = i }
        else { selection = 0 }
    }

    /// What the owner favors for exactly this query comes first: its row leads its section
    /// and that section leads the results. Apps already did this inside their own section; this
    /// extends it to commands, system actions, settings panes and everything else that records use.
    static func promoting(_ id: String?, in sections: [ResultSection]) -> [ResultSection] {
        guard let id, let index = sections.firstIndex(where: { $0.rows.contains { $0.id == id } }) else { return sections }
        let rows = sections[index].rows
        let promoted = rows.filter { $0.id == id } + rows.filter { $0.id != id }
        var result = sections
        result.remove(at: index)
        result.insert(ResultSection(title: sections[index].title, rows: promoted, showsKinds: sections[index].showsKinds), at: 0)
        return result
    }

    private var connectivitySource: String? {
        let head = routedQuery.lowercased().split(whereSeparator: \.isWhitespace).first ?? ""
        if head == "wifi" || head == "wi-fi" { return "wifi" }
        if head == "bluetooth" || head == "bt" { return "bluetooth" }
        return nil
    }
    private func refreshConnectivity(force: Bool = false) {
        guard let source = connectivitySource else { return }
        let gen = generation
        let selectedID = force ? selectedRow?.id : nil
        let term = query.split(whereSeparator: \.isWhitespace).dropFirst().joined(separator: " ")
        sections = []; notice = String(localized: "Loading…")
        connectivity.load(source, refresh: force) { [weak self] snapshot in
            guard let self, self.generation == gen else { return }
            let items = snapshot.items.filter { item in
                switch item {
                case .settings, .refresh: return true
                default: return term.isEmpty || item.title.localizedCaseInsensitiveContains(term)
                }
            }
            self.sections = [ResultSection(title: source == "wifi" ? String(localized: "Wi-Fi Networks", comment: "Launcher section title") : String(localized: "Connected Bluetooth Devices", comment: "Launcher section title"), rows: items.map(ResultRow.connectivity))]
            if let selectedID, let index = self.rows.firstIndex(where: { $0.id == selectedID }) { self.selection = index }
            else { self.selection = 0 }
            self.actionFeedback = snapshot.items.isEmpty ? nil : snapshot.message
            self.notice = snapshot.message
        }
    }
    func joinWiFi(_ network: WiFiChoice, password: String?, useSaved: Bool) {
        guard !connectivityBusy else { return }
        connectivityBusy = true
        let gen = generation
        connectivity.join(network, password: password, useSaved: useSaved) { [weak self] error in
            guard let self else { return }
            self.connectivityBusy = false
            guard gen == self.generation else { return }
            if let error { self.actionFeedback = error }
            else {
                self.wifiJoin = nil
                self.refreshConnectivity(force: true)
                self.actionFeedback = String(localized: "Connected to \(network.name)", comment: "Footer feedback after joining a Wi-Fi network")
                self.searchFocusRequest = UUID()
            }
        }
    }

    private func refreshAudioRoutes() {
        guard let search = AudioRouteQuery(query) else { return }
        do {
            let routes = try audioRouting.routes().filter { search.directions.contains($0.direction) && (search.term.isEmpty || $0.name.localizedCaseInsensitiveContains(search.term)) }
            sections = search.directions.map { direction in
                ResultSection(title: direction.title, rows: routes.filter { $0.direction == direction }.map(ResultRow.audioRoute))
            }
            notice = routes.isEmpty ? String(localized: "No matching audio devices. Connect the device and search again.") : nil
        } catch { sections = []; notice = error.localizedDescription }
    }

    private func refreshVolumeResults() {
        do {
            let state = try volumeControl.state()
            let commands = VolumeCommand.parse(query, muted: state.muted)
            let volumeRows = commands.map { command -> ResultRow in
                let supported = (command == .mute || command == .unmute) ? state.canSetMute : state.canSetVolume
                let detail = supported ? (command == .up ? "+5%" : command == .down ? "−5%" : "") : String(localized: "Hardware control only", comment: "Volume row detail when macOS can't set the device's volume")
                return .volume(command, detail: detail)
            }
            sections = [ResultSection(title: String(localized: "Volume · \(state.summary)", comment: "Launcher section title; the value is the current volume, such as 40%"), rows: volumeRows)]
            notice = commands.isEmpty ? String(localized: "Try volume up, volume down, mute, unmute, or volume 40%.", comment: "Launcher notice; volume up, volume down, mute, unmute and volume 40% are typed commands and stay in English") : nil
        } catch {
            sections = []
            notice = error.localizedDescription
        }
    }

    /// The query the Focus rows were last built for, so only a same-query update keeps the selection.
    private var focusRowsQuery: String?

    /// The Focus rows for the query: starting a session when none runs, or controlling the one that does.
    /// A new query selects the first row; a session change under the same query keeps the selected row.
    private func refreshFocusResults() {
        guard let command = FocusCommand.parse(query) else { return }
        let selectedID = focusRowsQuery == query ? selectedRow?.id : nil
        focusRowsQuery = query
        let rows = FocusRow.rows(for: command, session: focus.session)
        sections = [ResultSection(title: String(localized: "Focus", comment: "Launcher section title; the Focus command"), rows: rows.map { ResultRow.focus($0, detail: $0.detail(remembered: config.focus.lastSetup, session: focus.session)) })]
        notice = nil
        if let selectedID, let index = self.rows.firstIndex(where: { $0.id == selectedID }) { selection = index }
        else { selection = 0 }
    }

    /// The query the Break rows were last built for, so only a same-query update keeps the selection.
    private var breakRowsQuery: String?

    /// The Break rows for the query and the schedule's state. A new query selects the first row; a
    /// state change under the same query keeps the selected row when it is still there.
    private func refreshBreakResults() {
        guard let command = BreakCommand.parse(query) else { return }
        let selectedID = breakRowsQuery == query ? selectedRow?.id : nil
        breakRowsQuery = query
        let rows = BreakRow.rows(for: command, controller: breaks)
        sections = [ResultSection(title: String(localized: "Breaks", comment: "Launcher section title; the Breaks command"),
                                  rows: rows.map { ResultRow.breaks($0, detail: $0.detail(controller: breaks)) })]
        notice = nil
        if let selectedID, let index = self.rows.firstIndex(where: { $0.id == selectedID }) { selection = index }
        else { selection = 0 }
    }

    /// Acts on a Break row. Taking a break closes the launcher; the other rows stay so the owner
    /// sees the new state.
    private func performBreak(_ row: BreakRow) {
        switch row {
        case .takeNow:
            breaks.takeBreakNow()
            query = ""
            dismiss()
            return
        case .endBreak: breaks.endBreak()
        case .skipNext: breaks.skip()
        case .pause: breaks.pauseForAnHour()
        case .resume: breaks.resume()
        case .turnOn, .turnOff: setBreaksEnabled(row == .turnOn)
        }
        refreshBreakResults()
    }

    /// Turns breaks on or off in config.json against the settings the launcher holds, retrying once
    /// against a newer file, then applies the change and asks the app to reload its settings.
    private func setBreaksEnabled(_ enabled: Bool) {
        for attempt in 0..<2 {
            var current = config.breaks
            if attempt == 1, let latest = try? JSONDecoder().decode(Preferences.self, from: Data(contentsOf: actionConfigURL)) {
                config = latest
                current = latest.breaks
            }
            var updated = current
            updated.enabled = enabled
            if (try? Preferences.updateBreaks(updated, expected: current, at: actionConfigURL)) != nil {
                config.breaks = updated
                breaks.apply(updated)
                onNote(.reloadConfig)
                return
            }
        }
        actionFeedback = String(localized: "Couldn’t change Breaks. Check config.json.", comment: "Launcher message when turning breaks on or off can't be saved")
    }

    /// Acts on a Focus row. Starting or editing closes the launcher so the owner can get to work.
    private func performFocus(_ row: FocusRow) {
        switch row {
        case .setUp: openFocusForm(editing: false)
        case .edit: openFocusForm(editing: true)
        case .quickStart(let minutes, let goal):
            var setup = config.focus.lastSetup
            if let minutes { setup.minutes = minutes }
            if let goal { setup.goal = goal }
            setup = FocusSetup(goal: setup.goal, minutes: setup.minutes, apps: setup.apps, websites: setup.websites, categories: setup.categories)
            focus.start(setup)
            rememberFocusSetup(setup)
            query = ""
            dismiss()
        case .pause: focus.pause(); refreshFocusResults()
        case .resume: focus.resume(); refreshFocusResults()
        case .complete: focus.complete(); query = ""; dismiss()
        case .end: focus.end(); refreshFocusResults()
        }
    }

    /// Apps whose names match, for the Focus form's add field.
    func searchApps(_ text: String) -> [AppEntry] { index.search(text, limit: 6) }

    /// Opens the Focus form, filled from the running session when editing and from the last setup otherwise.
    func openFocusForm(editing: Bool) {
        let setup = editing ? (focus.session?.setup ?? config.focus.lastSetup) : config.focus.lastSetup
        actionTarget = nil
        showingAppMenu = false
        actionFeedback = nil
        let draft = LauncherEntryDraft(kind: editing && focus.isRunning ? .focusEdit : .focus, snapshot: LauncherEntries.Snapshot(config),
                                       focus: FocusDraft(setup: setup, expected: config.focus))
        draft.name = setup.goal
        entryForm = draft
        focusEntryName()
    }

    /// Saves the setup as the one new sessions start from. A failure is reported, not fatal: the
    /// session itself is already running.
    private func rememberFocusSetup(_ setup: FocusSetup) {
        var updated = config.focus
        updated.lastSetup = setup
        do {
            try Preferences.updateFocus(updated, expected: config.focus, at: actionConfigURL)
            config.focus = updated
        } catch {
            if let latest = try? JSONDecoder().decode(Preferences.self, from: Data(contentsOf: actionConfigURL)) {
                var retried = latest.focus
                retried.lastSetup = setup
                if (try? Preferences.updateFocus(retried, expected: latest.focus, at: actionConfigURL)) != nil {
                    config = latest
                    config.focus = retried
                    return
                }
            }
            actionFeedback = String(localized: "Couldn’t remember this Focus setup. Check config.json.", comment: "Launcher message when the Focus setup can't be saved")
        }
    }

    /// Starts or updates the session from the Focus form, then closes the launcher.
    private func saveFocus(_ draft: LauncherEntryDraft) -> Bool {
        guard let form = draft.focus else { return false }
        let setup = form.setup(goal: draft.name)
        guard setup.blocksAnything else {
            draft.error = String(localized: "Add at least one app, website or category to block.", comment: "Focus form error")
            return false
        }
        if draft.kind == .focusEdit, focus.isRunning { focus.edit(setup) } else { focus.start(setup) }
        rememberFocusSetup(setup)
        entryForm = nil
        query = ""
        searchFocusRequest = UUID()
        restoreSearchEditor()
        dismiss()
        return true
    }

    /// Lists Caffeinate's rows for the query. A new query selects the first row; a session starting or
    /// stopping under the same query keeps the selected row by identity.
    private func refreshCaffeinateResults(preservingSelection: Bool = true) {
        let selectedID = preservingSelection ? selectedRow?.id : nil
        var commands = CaffeinateCommand.parse(query, keepsDisplayAwake: config.caffeinateKeepsDisplayAwake)
        if caffeinate.isActive { commands = [.off] }
        if commands.isEmpty {
            let choices = Array(CaffeinateCommand.parse("caffeinate", keepsDisplayAwake: config.caffeinateKeepsDisplayAwake).prefix(4))
            sections = [ResultSection(title: Self.caffeinateChoicesTitle, rows: choices.map(ResultRow.caffeinate), showsKinds: false)]
        } else {
            sections = [ResultSection(title: String(localized: "Caffeinate", comment: "Launcher section title; the Caffeinate command"), rows: commands.map(ResultRow.caffeinate))]
        }
        notice = nil
        if let selectedID, let index = rows.firstIndex(where: { $0.id == selectedID }) { selection = index }
        else { selection = 0 }
    }

    func moveEmojiSelection(_ delta: Int) {
        guard !rows.isEmpty else { return }
        selection = min(max(0, selection + delta), rows.count - 1)
    }

    func moveSelection(_ delta: Int) {
        let count = rows.count
        guard count > 0 else { return }
        selection = (selection + delta + count) % count
    }

    var copyText: (String) -> Void = { text in
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    var copyImage: (Data) -> Void = { png in
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setData(png, forType: .png)
    }

    private func copy(_ text: String) { copyText(text) }

    /// Clicks resolve the visible row's stable identity against the current results.
    /// A stale row must never fall back to index zero or launch a different app.
    func activate(rowID: String) {
        guard let index = rows.firstIndex(where: { $0.id == rowID }) else { return }
        selection = index
        activateSelection()
    }

    func activateSelection() {
        guard let row = selectedRow else { return }
        switch row {
        case .appleShortcut, .server, .worktree, .connectivity, .audioRoute, .volume, .extensionResult, .extensionItem, .newNote, .calculation, .pickedColor, .pickAnotherColor, .privacySettings, .menuItem, .menuItemsOff, .weather, .fallback, .queuedClip, .pasteQueue: break
        default: usage.record(key: row.id, query: query)
        }
        switch row {
        case .fallback(let choice, let text): followFallback(choice, text: text); return
        case .appleShortcut(let shortcut): shortcutRunQuery = query; appleShortcuts.run(shortcut); return
        case .server(let server): openURL(server.url)
        case .worktree(let item, _, _): revealWorktree(item); return
        case .menuItem(let entry): pressMenuItem(entry.item); return
        case .menuItemsOff: dismiss(); onNote(.menuItemsSettings); return
        case .weather: openWeatherApp(); return
        case .systemAction(let action): onNote(.systemAction(action)); return
        case .systemToggle(let toggle, _): toggleSystemSetting(toggle); return
        case .appSetting(let toggle, _): toggleAppSetting(toggle); return
        case .pickedColor(let color, let format): copy(color.value(format))
        case .pickAnotherColor: pickColor(); return
        case .privacySettings(let pane): openURL(pane.url)
        case .core(let command):
            if let source = SearchScope(command: command) { enterSearchScope(source); return }
            if command == .catalog { query = command.query + " "; catalog.load(); return }
            if command == .ai { presentAIChat() }
            else if command == .talk { toggleDictation() }
            else if command == .confetti { onNote(.confetti); dismiss(); return }
            else if command == .colorPicker { pickColor() }
            else if command == .camera { openCamera() }
            else if command == .fileShelf { dismiss(); onNote(.fileShelf); return }
            else if command == .welcome { dismiss(); onNote(.welcome); return }
            else if command == .widgets { openWidgetGallery(); return }
            else if command == .newSnippet { openEntryForm(.snippet) }
            else if command == .newQuicklink { openEntryForm(.quicklink) }
            else { query = command.query }
            return
        case .focus(let row, _):
            performFocus(row)
            return
        case .breaks(let row, _):
            performBreak(row)
            return
        case .caffeinate(let command):
            let succeeded = caffeinate.perform(command)
            refreshCaffeinateResults()
            actionFeedback = succeeded ? nil : caffeinate.error
            return
        case .connectivity(let item):
            switch item {
            case .settings(let source): ConnectivityService.openSettings(source)
            case .refresh: refreshConnectivity(force: true)
            case .bluetooth: ConnectivityService.openSettings("bluetooth")
            case .wifi(let network):
                guard !connectivityBusy else { return }
                if network.current { refreshConnectivity(force: true) }
                else if network.security == "Managed / Other" { ConnectivityService.openSettings("wifi") }
                else if network.security == "Open" { joinWiFi(network, password: nil, useSaved: false) }
                else { wifiJoin = network; actionFeedback = nil }
            }
            return
        case .audioRoute(let route):
            do {
                try audioRouting.select(route)
                refreshAudioRoutes()
                if let index = rows.firstIndex(where: { $0.id == row.id }) { selection = index }
                else { selection = 0 }
                actionFeedback = String(localized: "\(route.direction.title): \(route.name)", comment: "Footer feedback after choosing an audio device, such as Audio Output: Speakers")
            } catch { actionFeedback = error.localizedDescription }
            return
        case .volume(let command, _):
            do {
                let state = try volumeControl.perform(command)
                refreshVolumeResults()
                if let index = rows.firstIndex(where: { $0.id == row.id }) { selection = index }
                else { selection = 0 }
                actionFeedback = state.summary
            } catch { actionFeedback = error.localizedDescription }
            return
        case .systemSettings(let pane):
            guard NSWorkspace.shared.open(pane.url) else {
                actionFeedback = String(localized: "Couldn’t open \(pane.title) in System Settings.")
                return
            }
            dismiss(); return
        case .settings: dismiss(); onNote(.settings); return
        case .reloadConfig: dismiss(); onNote(.reloadConfig); return
        case .agentSession(let session): agents.focus(session); return
        case .rexPane(let pane):
            rex.focus(pane) { [weak self] error in
                guard let self else { return }
                if let error { self.actionFeedback = error } else { self.dismiss() }
            }
            return
        case .agents: query = "agents"; return
        case .extensionUpdates: dismiss(); onNote(.extensionSettings); return
        case .appUpdate: dismiss(); onNote(.checkForUpdates); return
        case .rexOverview: dismiss(); onNote(.rexOverview); return
        case .calculation(let answer, _): copy(answer.copyText)
        case .clip(let clip):
            copyClip(clip)
        case .queuedClip(let clip, _):
            copyClip(clip)
            removeFromPasteQueue(clip)
        case .pasteQueue(let action): guard performPasteQueue(action) else { return }
        case .app(let app): index.launch(app)
        case .file(let file):
            FileSearch.open(file)
            if files.fsearch != nil { fsearchClient.opened(file.url.path) }
        case .herdrMachine(let machine, let enabled, let busy):
            guard let machine, !busy else { return }
            agents.setMachineEnabled(machine, !enabled)
            return
        case .contact(let contact): if let field = contact.primaryField { copy(field.value) }
        case .event(let event): CalendarAgenda.open(event)
        case .note(let note): onNote(.open(note.id))
        case .newNote(let text): onNote(.create(text + "\n"))
        case .extensionRun(let ext, let input):
            guard !extensionRunning else { notice = String(localized: "An extension is already running."); return }
            if extensions.isBlocked(ext) { dismiss(); onNote(.extensionSettings); return }
            if !extensions.isReady(ext) {
                pendingExtension = ExtensionPermissionRequest(extensionItem: ext, input: input, hosts: extensions.missingHosts(ext),
                                                              secrets: extensions.missingSecrets(ext),
                                                              servers: extensions.missingServers(ext),
                                                              location: extensions.missingLocation(ext))
            } else if ext.manifest.listsItems { enterScope(ext, input: input) } else { runExtension(ext, input: input) }
            return
        case .extensionResult(let text): copy(text)
        case .extensionItem(let item, let source):
            if let primary = item.primaryAction { runItemAction(source, item: item, action: primary); return }
            if item.returnCopies { copyItem(source, item: item); return }
            if item.forecast != nil && item.url == nil { openWeatherApp(); return }
            guard let link = item.url, let url = URL(string: link) else { copy(item.title); return }
            _ = Self.openExtensionLink(url, fallback: item.secondaryURL.flatMap(URL.init(string:)))
            if item.onOpen == true { runItemAction(source, item: item, action: nil) }
        case .snippet(let snippet): copy(SnippetExpander.expand(snippet.body))
        case .emoji(let e): copy(e.symbol)
        case .quicklink(let link, let query):
            if QuicklinkResolver.needsQuery(link) && query.isEmpty { self.query = link.name + " "; return }
            guard let url = QuicklinkResolver.url(for: link, query: query) else {
                notice = String(localized: "This quicklink URL is invalid or unsupported. Check it in config.json.")
                generation += 1
                files.cancel()
                sections = []
                return
            }
            guard QuicklinkResolver.open(url) else {
                notice = String(localized: "Could not open this quicklink. Check that its app is installed.")
                generation += 1
                files.cancel()
                sections = []
                return
            }
        }
        dismiss()
    }

    /// Hides the launcher, shows macOS's color loupe, and reopens on the Pick Color results with
    /// the new color's formats, HEX selected. Escape in the loupe reopens without a new color.
    func pickColor() {
        guard !samplingColor else { return }
        samplingColor = true
        let typed = query.trimmingCharacters(in: .whitespaces).lowercased()
        let phrase = LauncherRouting.colorPickerPhrases.contains(typed) ? typed : Self.colorPickerQuery
        dismiss()
        colorSampler.sample { [weak self] color in
            guard let self else { return }
            self.samplingColor = false
            if let color { self.pickedColor = color }
            self.reopen()
            if self.query == phrase { self.refresh() } else { self.query = phrase }
            if let color, let index = self.rows.firstIndex(where: { $0.id == ResultRow.pickedColor(color, .hex).id }) { self.selection = index }
        }
    }
    static let colorPickerQuery = "color picker"

    /// Opens the camera preview when macOS allows it, asking for permission the first time;
    /// otherwise explains why not, with the Camera privacy pane one Return away.
    func openCamera() {
        guard cameraAccess.hasCamera else {
            actionFeedback = String(localized: "No camera is connected to this Mac.", comment: "Footer feedback when Open Camera finds no camera")
            return
        }
        switch cameraAccess.authorization {
        case .authorized: dismiss(); onNote(.camera)
        case .notDetermined:
            let gen = generation
            PermissionGate.begin()
            cameraAccess.requestAccess { [weak self] granted in
                PermissionGate.end()
                guard let self else { return }
                if granted { self.dismiss(); self.onNote(.camera) }
                else if gen == self.generation { self.showPrivacyProblem(.camera, message: Self.cameraDeniedMessage) }
            }
        case .denied: showPrivacyProblem(.camera, message: Self.cameraDeniedMessage)
        case .restricted:
            showPrivacyProblem(.camera, message: String(localized: "Camera access is restricted on this Mac, for example by a configuration profile or Screen Time.", comment: "Launcher message when camera access is restricted"))
        }
    }
    static let cameraDeniedMessage = String(localized: "Volant isn’t allowed to use the camera. Turn it on in System Settings › Privacy & Security › Camera.", comment: "Launcher message when camera access was denied")

    /// Flips appearance or menu bar hiding through System Events and keeps the launcher open with
    /// the row showing the new state. A refused Automation request offers its privacy pane.
    func toggleSystemSetting(_ toggle: SystemToggle) {
        guard !systemToggleBusy else { return }
        systemToggleBusy = true
        let gen = generation
        systemToggles.toggle(toggle) { [weak self] result in
            guard let self else { return }
            self.systemToggleBusy = false
            switch result {
            case .success(let on):
                self.systemToggleStates[toggle] = on
                guard gen == self.generation else { return }
                self.replaceRows { row in
                    if case .systemToggle(let shown, _) = row, shown == toggle { return .systemToggle(toggle, on: on) }
                    return row
                }
                self.actionFeedback = toggle.confirmation(on: on)
            case .failure(let failure):
                guard gen == self.generation else { return }
                if failure.needsPrivacySettings { self.showPrivacyProblem(.automation, message: failure.message) }
                else { self.actionFeedback = failure.message }
            }
        }
    }

    /// Flips another app's saved setting and keeps the launcher open with the row showing the
    /// new state, or explains why nothing changed.
    func toggleAppSetting(_ toggle: AppSettingToggle) {
        switch appSettings.toggle(toggle) {
        case .success(let on):
            replaceRows { row in
                if case .appSetting(let shown, _) = row, shown == toggle { return .appSetting(toggle, on: on) }
                return row
            }
            actionFeedback = toggle.confirmation(on: on)
        case .failure(let failure):
            actionFeedback = failure.message(for: toggle)
        }
    }

    /// Rewrites visible rows in place, keeping their identities and the selection.
    private func replaceRows(_ transform: (ResultRow) -> ResultRow) {
        immediate = immediate.map { ResultSection(title: $0.title, rows: $0.rows.map(transform), showsKinds: $0.showsKinds) }
        sections = sections.map { ResultSection(title: $0.title, rows: $0.rows.map(transform), showsKinds: $0.showsKinds) }
    }

    /// Replaces the results with the one row that opens the privacy pane, and says why.
    private func showPrivacyProblem(_ pane: PrivacyPane, message: String) {
        generation += 1
        files.cancel()
        immediate = []; contactRows = []; fileRows = []
        sections = [ResultSection(title: pane.sectionTitle, rows: [.privacySettings(pane)])]
        selection = 0
        notice = message
        actionFeedback = message
    }

    var canTabToAIChat: Bool {
        scope == nil && !showingACP && !showingDictionary && !showingCatalog && !showingTranslation && !showingEmoji &&
        !showingAppleShortcuts && !showingServers && !showingWorktrees && !showingAgents && !showingRex && wifiJoin == nil && worktreeRemoval == nil && entryForm == nil && actionTarget == nil
    }

    /// Opens the form for a new snippet or quicklink over the results, validated against the
    /// configuration the launcher has loaded. Typing a new search closes it.
    func openEntryForm(_ kind: LauncherEntryKind) {
        actionTarget = nil
        showingAppMenu = false
        actionFeedback = nil
        entryForm = LauncherEntryDraft(kind: kind, snapshot: LauncherEntries.Snapshot(config))
        focusEntryName()
    }

    /// Opens the form filled with a snippet or quicklink row's saved entry, to edit it, or straight
    /// at the delete confirmation. The entry must still be in the configuration the launcher loaded.
    func openEntryEditor(for row: ResultRow, deleting: Bool) {
        let original: LauncherEntryOriginal
        switch row {
        case .snippet(let snippet) where config.snippets.contains(snippet): original = .snippet(snippet)
        case .quicklink(let link, _) where config.quicklinks.contains(link): original = .quicklink(link)
        default: return
        }
        actionTarget = nil
        showingAppMenu = false
        actionFeedback = nil
        let draft = LauncherEntryDraft(kind: original.isSnippet ? .snippet : .quicklink, snapshot: LauncherEntries.Snapshot(config), original: original)
        draft.confirmingDelete = deleting
        entryForm = draft
        if !deleting { focusEntryName() }
    }

    /// Removes the edit form's entry after the owner confirmed. The form closes, the search
    /// refreshes without it, and the app reloads configuration. A stale snapshot reloads the lists
    /// and keeps the form open with the reason.
    func deleteEntry(_ draft: LauncherEntryDraft) {
        guard entryForm === draft, draft.confirmingDelete, let original = draft.original else { return }
        do {
            switch original {
            case .snippet(let snippet): config = try LauncherEntries.removeSnippet(snippet, expected: draft.snapshot, at: actionConfigURL)
            case .quicklink(let link): config = try LauncherEntries.removeQuicklink(link, expected: draft.snapshot, at: actionConfigURL)
            }
            entryForm = nil
            refresh()
            actionFeedback = original.isSnippet ? String(localized: "Snippet deleted.", comment: "Launcher message after deleting a snippet")
                : String(localized: "Quicklink deleted.", comment: "Launcher message after deleting a quicklink")
            searchFocusRequest = UUID()
            restoreSearchEditor()
            onNote(.reloadConfig)
        } catch let failure as LauncherEntries.Failure {
            if failure.isConflict, let latest = try? JSONDecoder().decode(Preferences.self, from: Data(contentsOf: actionConfigURL)) {
                config = latest
                draft.snapshot = LauncherEntries.Snapshot(latest)
            }
            draft.error = failure.message
        } catch {
            draft.error = String(localized: "Couldn’t save to the configuration file. Check config.json, then try again.")
        }
    }

    /// Puts keyboard focus in an opened form's name field; the panel supplies it.
    var focusEntryName: () -> Void = {}

    /// Puts keyboard focus back in the search field after a form closes; the panel supplies it.
    var restoreSearchEditor: () -> Void = {}

    /// Escape and Cancel return to the launcher search with the query unchanged.
    func cancelEntryForm() {
        entryForm = nil
        searchFocusRequest = UUID()
        restoreSearchEditor()
    }

    /// Appends the draft as one configuration entry. On success the form closes, the search shows
    /// the new item so it can be used at once, and the app reloads configuration as Settings edits
    /// do. A stale snapshot reloads the lists and keeps the draft, so a second save revalidates.
    /// Returns whether the entry was saved.
    @discardableResult
    func saveEntry(_ draft: LauncherEntryDraft) -> Bool {
        guard entryForm === draft, !draft.confirmingDelete else { return false }
        if draft.kind.isFocus { return saveFocus(draft) }
        do {
            let saved: Preferences
            let search: String
            switch draft.kind {
            case .snippet:
                let snippet = Snippet(name: draft.name, keyword: draft.keyword, body: draft.text)
                if case .snippet(let original)? = draft.original {
                    saved = try LauncherEntries.replaceSnippet(original, with: snippet, expected: draft.snapshot, at: actionConfigURL)
                } else {
                    saved = try LauncherEntries.appendSnippet(snippet, expected: draft.snapshot, at: actionConfigURL)
                }
                let entry = saved.snippets.first { $0.name == snippet.name.trimmingCharacters(in: .whitespacesAndNewlines) }
                search = entry.map { $0.keyword.isEmpty ? "snip " + $0.name : $0.keyword } ?? ""
            case .quicklink:
                let link = Quicklink(name: draft.name, url: draft.text)
                if case .quicklink(let original)? = draft.original {
                    saved = try LauncherEntries.replaceQuicklink(original, with: link, expected: draft.snapshot, at: actionConfigURL)
                } else {
                    saved = try LauncherEntries.appendQuicklink(link, expected: draft.snapshot, at: actionConfigURL)
                }
                search = String(link.name.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ").first ?? "")
            case .focus, .focusEdit:
                return false
            }
            config = saved
            entryForm = nil
            if query == search { refresh() } else { query = search }
            actionFeedback = draft.kind.savedMessage
            searchFocusRequest = UUID()
            restoreSearchEditor()
            onNote(.reloadConfig)
            return true
        } catch let failure as LauncherEntries.Failure {
            if failure.isConflict, let latest = try? JSONDecoder().decode(Preferences.self, from: Data(contentsOf: actionConfigURL)) {
                config = latest
                draft.snapshot = LauncherEntries.Snapshot(latest)
            }
            draft.error = failure.message
        } catch {
            draft.error = String(localized: "Couldn’t save to the configuration file. Check config.json, then try again.")
        }
        return false
    }

    /// Takes a query that matched nothing to where its row points, carrying the typed text.
    private func followFallback(_ choice: FallbackSearch, text: String) {
        switch choice {
        case .everywhere:
            exitScope()
            query = text
        case .notes:
            exitScope()
            query = "note " + text
        case .clipboard: enterSearchScope(.clipboard, input: text)
        case .aiChat:
            exitScope()
            query = text
            chatFromSearch()
        case .define:
            exitScope()
            query = "define " + text
        }
    }

    func chatFromSearch() {
        guard canTabToAIChat else { return }
        if acp.draft.isEmpty { acp.draft = query }
        presentAIChat()
    }

    func presentAIChat() {
        query = "ai"
        showingACP = true
        sections = []
        searchFocusRequest = UUID()
    }
    /// Starts another conversation and shows it; the one that was shown keeps running. Settings that
    /// can't connect open AI Settings, as opening AI Chat does.
    func newConversation() {
        guard let configuration = try? AIConfiguration.load(), configuration.isConfigured, acp.keyReady(for: configuration) else {
            openAISettings(); return
        }
        if conversations.newConversation(configuration: configuration) { presentAIChat() }
    }
    func selectConversation(_ model: ACPModel) {
        conversations.select(model)
        presentAIChat()
    }
    func openAIChat() { onNote(.ai) }
    /// Installed agents for AI Chat's first-use setup, read only while that setup is on screen.
    let aiDetection = ACPAgentDetection()
    /// Saves an installed agent as the AI Chat provider, keeping the rest of the AI settings, and opens
    /// the chat on it so the owner can type straight away.
    func chooseAIProvider(_ provider: String) {
        let saved = (try? AIConfiguration.load(at: actionConfigURL)) ?? AIConfiguration()
        var config = saved
        config.connection = .acp
        config.provider = provider
        do { try config.save(at: actionConfigURL, expected: saved) } catch {
            acp.state.status = String(localized: "Couldn’t save the AI provider. Choose it in Settings › AI.", comment: "AI Chat setup status when saving the chosen agent fails")
            return
        }
        openAIChat()
    }
    /// Shows the extension catalog in the launcher and fetches it, as choosing the Extension Catalog
    /// command does; the Welcome window's Browse button comes here, so the fetch follows that click.
    func openExtensionCatalog() {
        query = CoreCommand.catalog.query + " "
        catalog.load()
    }
    func openSettings() { dismiss(); onNote(.settings) }
    func openWidgetSettings() { dismiss(); onNote(.widgetSettings) }

    /// The widget row's producer: it builds cards from the Focus and Break controllers, the notes store,
    /// the calendar and its own forecasts, only while the launcher is shown.
    lazy var widgets: WidgetController = {
        let controller = WidgetController(
            focus: focus, breaks: breaks, notes: notes,
            servers: servers, worktrees: worktrees, worktreeFolders: { [weak self] in self?.agentFolders.map(\.folder) ?? [] },
            conversations: { [weak self] in
                (self?.conversations.live ?? []).map {
                    WidgetConversation(id: ObjectIdentifier($0), provider: $0.providerTitle, status: $0.state.status, needsPermission: !$0.state.permissions.isEmpty)
                }
            },
            herdr: { [weak self] in
                guard let agents = self?.agents else { return WidgetHerdrState(connected: false, busy: false, message: "", sessions: []) }
                return WidgetHerdrState(connected: agents.connected, busy: agents.busy, message: agents.message, sessions: agents.sessions)
            },
            rex: { [weak self] in
                guard let rex = self?.rex else { return WidgetRexState(connected: false, loading: false, problem: nil, panes: []) }
                return WidgetRexState(connected: rex.connected, loading: rex.loading, problem: rex.problem, panes: rex.panes)
            },
            extensionSources: { [weak self] in self?.widgetExtensionSources ?? [] },
            runExtension: { [weak self] source, done in
                guard let self, ProcessInfo.processInfo.environment["VOLANT_UNIT_TESTING"] != "1",
                      let ext = self.extensions.extensions.first(where: { $0.id == source.extensionID }) else { return false }
                return self.extensions.runWidget(ext, query: source.widget.runQuery, completion: done)
            },
            agentChanges: Publishers.Merge4(
                conversations.objectWillChange.map { _ in () },
                agents.objectWillChange.map { _ in () },
                rex.objectWillChange.map { _ in () },
                conversations.$all.map { models in Publishers.MergeMany(models.map { $0.objectWillChange.map { _ in () } }) }.switchToLatest()
            ).eraseToAnyPublisher(),
            loadEvents: { [agenda] done in
                DispatchQueue.global(qos: .userInitiated).async {
                    agenda.upcoming { outcome in
                        let events = if case .events(let events) = outcome { events } else { [EventEntry]() }
                        Task { @MainActor in done(events) }
                    }
                }
            },
            requestCalendar: { [agenda] done in agenda.requestAccess(completion: done) })
        controller.onChange = { [weak self] cards in self?.receiveWidgetCards(cards) }
        controller.onGalleryChange = { [weak self] cards in
            guard let self else { return }
            if self.galleryCards != cards { self.galleryCards = cards }
            self.gallerySelection = min(self.gallerySelection, max(0, cards.count - 1))
        }
        controller.update(config.widgets)
        return controller
    }()

    /// Whether the widget row is on screen: home results with an empty query and no scope or form.
    var showsWidgetRow: Bool {
        query.isEmpty && scope == nil && !widgetCards.isEmpty && !showingWidgetGallery && entryForm == nil && wifiJoin == nil && worktreeRemoval == nil
    }

    /// Compact launcher (`appearance.compact`): with nothing typed, no scope and nothing open over the
    /// results, the launcher is only the search field and what sits under it (the widget row, Get
    /// Started with Widgets, the AI Chat strip). The first character, a scope, a form or a menu brings
    /// back the full launcher.
    var isCollapsed: Bool {
        config.appearance.compact && query.isEmpty && scope == nil && !showingACP && !showingWidgetGallery && entryForm == nil && wifiJoin == nil &&
            worktreeRemoval == nil && actionTarget == nil && !showingAppMenu && !widgetActionsOpen && pendingExtension == nil
    }

    /// The panel's height: the launcher's full height, or while collapsed the height the collapsed
    /// content measured, which the panel follows with its top edge kept in place.
    @Published var panelHeight: CGFloat = LauncherPanel.size.height

    /// ↑ while collapsed: from a whole card on its first page, back to the search field. Returns false
    /// when it does nothing, so other handling runs.
    func leaveCollapsedWidgetRow() -> Bool {
        guard isCollapsed, let selected = selectedWidgetID, selectedWidgetItemID == nil,
              selected == Self.widgetIntroID || widgetPage(selected) == 0 else { return false }
        selectedWidgetID = nil
        return true
    }

    /// Whether the home results start with Get Started with Widgets: before any widget is added, until
    /// the owner dismisses it on this Mac.
    var showsWidgetIntro: Bool {
        query.isEmpty && scope == nil && config.widgets.offersIntro && !showingWidgetGallery && entryForm == nil && wifiJoin == nil && worktreeRemoval == nil
    }

    /// Hides Get Started with Widgets on this Mac for good; Manage Widgets still opens the gallery.
    func dismissWidgetIntro() {
        if saveWidgets({ widgets in var next = widgets; next.introDismissed = true; return next }), selectedWidgetID == Self.widgetIntroID {
            selectedWidgetID = nil
        }
    }

    /// Connects to Herdr and starts reading Rex panes for their widgets while the launcher is shown, as the footer statuses do;
    /// hiding the launcher disconnects it. The gallery's preview connects too, since opening it is the owner's choice.
    /// The unit-test host never connects: that would start the agent helper on the owner's desktop.
    private func connectHerdrForWidgets(previewing: Bool = false) {
        guard ProcessInfo.processInfo.environment["VOLANT_UNIT_TESTING"] != "1" else { return }
        if previewing || config.widgets.contains(WidgetKind.herdr.rawValue), !agents.connected, !agents.busy { agents.connect() }
        if previewing || config.widgets.contains(WidgetKind.rex.rawValue), !rex.connected { rex.connect() }
    }

    /// Shows the Add Widgets gallery in place of the results.
    func openWidgetGallery() {
        query = ""
        selectedWidgetID = nil
        gallerySelection = 0
        showingWidgetGallery = true
        connectHerdrForWidgets(previewing: true)
        refreshWidgetExtensionSources()
        widgets.setGallery(true)
    }

    /// Returns from the gallery to the home results.
    func closeWidgetGallery() {
        guard showingWidgetGallery else { return }
        showingWidgetGallery = false
        widgets.setGallery(false)
        searchFocusRequest = UUID()
    }

    /// Adds a widget from the gallery at its preferred width or the largest that fits. Adding Next
    /// Meeting asks for calendar access then, since the owner just chose it.
    func addWidget(_ id: String) {
        if ExtensionWidget.parse(placementID: id) != nil {
            saveWidgets { $0.adding(placementID: id) }
            return
        }
        guard let kind = WidgetKind(rawValue: id), saveWidgets({ $0.adding(kind) }) else { return }
        if kind == .calendar { widgets.requestCalendarAccess() }
    }

    /// The extension widgets the owner may place, read when the launcher opens, the gallery opens or
    /// settings change, so building cards never reads manifests or approvals.
    private(set) var widgetExtensionSources: [WidgetExtensionSource] = []

    /// Reads which extensions offer widgets and whether each can run now.
    func refreshWidgetExtensionSources() {
        widgetExtensionSources = extensions.widgetSources().map { source in
            WidgetExtensionSource(placementID: source.widget.placementID(extensionID: source.ext.id), extensionID: source.ext.id,
                                  extensionName: source.ext.name, widget: source.widget, ready: extensions.widgetReady(source.ext))
        }
    }

    /// Takes a widget out of the row.
    func removeWidget(_ id: String) {
        saveWidgets { $0.removing(id) }
    }

    /// Arrow keys in the gallery's three-column grid.
    func moveGallerySelection(_ delta: Int) {
        guard !galleryCards.isEmpty else { return }
        gallerySelection = min(max(0, gallerySelection + delta), galleryCards.count - 1)
    }

    /// Return in the gallery adds the highlighted preview.
    func addSelectedGalleryWidget() {
        guard galleryCards.indices.contains(gallerySelection) else { return }
        addWidget(galleryCards[gallerySelection].id)
    }

    /// Applies `change` to the widget settings and patches `widgets` against the settings it started
    /// from. When another window changed them first, it applies the change again to the file's latest
    /// settings and retries once; a change that no longer applies, or a second refusal, is reported.
    @discardableResult
    private func saveWidgets(_ change: (WidgetPreferences) -> WidgetPreferences?) -> Bool {
        if let next = change(config.widgets), (try? Preferences.updateWidgets(next, expected: config.widgets, at: actionConfigURL)) != nil {
            config.widgets = next
            return true
        }
        if let latest = try? JSONDecoder().decode(Preferences.self, from: Data(contentsOf: actionConfigURL)).widgets,
           let next = change(latest), (try? Preferences.updateWidgets(next, expected: latest, at: actionConfigURL)) != nil {
            config.widgets = next
            return true
        }
        actionFeedback = String(localized: "Couldn’t save widgets. Check config.json.", comment: "Launcher message when the widget row can't be saved")
        return false
    }

    private func receiveWidgetCards(_ cards: [WidgetCard]) {
        if widgetCards != cards { widgetCards = cards }
        if let selected = selectedWidgetID, !cards.contains(where: { $0.id == selected }) { selectedWidgetID = nil }
    }

    /// ↑ from the first result, or ↓ or ↑ while collapsed: moves to the widget row's first card. Returns
    /// false when the row isn't shown.
    func selectWidgetRow() -> Bool {
        guard selectedWidgetID == nil, isCollapsed || selection == 0 || rows.isEmpty else { return false }
        if showsWidgetIntro {
            selectedWidgetID = Self.widgetIntroID
            return true
        }
        guard showsWidgetRow else { return false }
        selectedWidgetID = widgetCards.first?.id
        return selectedWidgetID != nil
    }

    /// ← and → between widget cards, stopping at the ends.
    func moveWidgetSelection(_ delta: Int) {
        guard let selected = selectedWidgetID, selected != Self.widgetIntroID,
              let index = widgetCards.firstIndex(where: { $0.id == selected }) else { return }
        let next = min(max(0, index + delta), widgetCards.count - 1)
        selectedWidgetID = widgetCards[next].id
        selectedWidgetItemID = nil
    }

    /// Opens a card (Return or a click) or one of its items (⌘-number or a click).
    func activateWidget(_ activation: WidgetActivation) {
        if activation.cardID == Self.widgetIntroID { return openWidgetGallery() }
        guard let command = widgets.command(for: activation) else { return }
        perform(command)
    }

    /// ⌘K on a selected widget: opens or closes its Actions menu. Get Started with Widgets has none.
    func toggleWidgetActions() {
        guard let selected = selectedWidgetID, selected != Self.widgetIntroID, widgetCards.contains(where: { $0.id == selected }) else { return }
        widgetActionsOpen.toggle()
    }

    /// The selected widget's Actions, from the card and the row as they stand: open, what its items
    /// let the owner copy, moves and sizes that fit, then Configure and Remove.
    func widgetMenu(for cardID: String) -> [WidgetMenuAction] {
        let placements = config.widgets.placements
        guard let index = placements.firstIndex(where: { $0.id == cardID }) else { return [] }
        let width = placements[index].width
        let allowed = WidgetLayout.allowedWidths(at: index, in: placements.map(\.width))
        var menu: [WidgetMenuAction] = [.open]
        menu += widgets.copies(for: cardID, page: widgetPage(cardID)).map { WidgetMenuAction.copy(itemID: $0.itemID, item: $0.item, text: $0.text, link: $0.link) }
        if index > 0 { menu.append(.moveLeft) }
        if index < placements.count - 1 { menu.append(.moveRight) }
        if let smaller = allowed.filter({ $0 < width }).max() { menu.append(.resize(smaller, larger: false)) }
        if let larger = allowed.filter({ $0 > width }).min() { menu.append(.resize(larger, larger: true)) }
        return menu + [.configure, .remove]
    }

    /// Runs one widget action, refusing it if the menu no longer offers it for that card.
    func performWidgetAction(_ action: WidgetMenuAction, cardID: String) {
        guard widgetMenu(for: cardID).contains(action) else { widgetActionsOpen = false; return }
        widgetActionsOpen = false
        switch action {
        case .open:
            activateWidget(WidgetActivation(cardID: cardID, itemID: nil))
        case .copy(_, _, let text, let link):
            copyText(text)
            actionFeedback = link ? String(localized: "Link copied.", comment: "Launcher feedback after copying a meeting's join link")
                                  : String(localized: "URL copied.")
        case .moveLeft:
            saveWidgets { $0.moving(cardID, by: -1) }
        case .moveRight:
            saveWidgets { $0.moving(cardID, by: 1) }
        case .resize(let width, _):
            saveWidgets { $0.resizing(cardID, to: width) }
        case .configure:
            openWidgetSettings()
        case .remove:
            selectedWidgetID = nil
            removeWidget(cardID)
        }
    }

    /// The page a widget card shows, kept within its pages as its items change.
    func widgetPage(_ cardID: String) -> Int {
        guard let card = widgetCards.first(where: { $0.id == cardID }) else { return 0 }
        return card.clampedPage(widgetPages[cardID] ?? 0)
    }

    /// Shows another page of a card: a click on its page dots, or ⌘⇧↓ and ⌘⇧↑ on the selected card.
    func showWidgetPage(_ cardID: String, _ page: Int) {
        guard let card = widgetCards.first(where: { $0.id == cardID }) else { return }
        widgetPages[cardID] = card.clampedPage(page)
        if cardID == selectedWidgetID { selectedWidgetItemID = nil }
    }

    /// ↓ and ↑ while a widget is selected. ↓ highlights the card's first row, then moves down its rows,
    /// turning to the next page at the bottom of one and leaving for the results past the last row; ↑
    /// moves up, turning back a page at the top of one, and from the first row returns to the whole card.
    /// With no row highlighted on a later page, such as after turning pages with ⌘⇧↓ or after the row
    /// moved to another page when the card refreshed, ↑ goes back a page to its last row.
    /// A card without rows (a timer, forecast or figures) and Get Started with Widgets leave for the
    /// results on ↓. Returns false when no widget is selected, and for ↑ on Get Started with Widgets.
    func moveWidgetItem(_ delta: Int) -> Bool {
        if delta > 0, selectedWidgetID == Self.widgetIntroID {
            selectedWidgetID = nil
            return true
        }
        guard let selected = selectedWidgetID, selected != Self.widgetIntroID,
              let card = widgetCards.first(where: { $0.id == selected }) else { return false }
        let page = widgetPage(selected)
        let rows = card.listItems(page: page)
        guard !rows.isEmpty else {
            if delta > 0 { selectedWidgetID = nil }
            return true
        }
        guard let current = selectedWidgetItemID, let index = rows.firstIndex(where: { $0.id == current }) else {
            if delta > 0 {
                selectedWidgetItemID = rows[0].id
            } else if page > 0 {
                widgetPages[selected] = page - 1
                selectedWidgetItemID = card.listItems(page: page - 1).last?.id
            }
            return true
        }
        let next = index + delta
        if rows.indices.contains(next) {
            selectedWidgetItemID = rows[next].id
        } else if delta > 0 {
            if page + 1 < card.pageCount {
                widgetPages[selected] = page + 1
                selectedWidgetItemID = card.listItems(page: page + 1).first?.id
            } else {
                selectedWidgetID = nil
            }
        } else if page > 0 {
            widgetPages[selected] = page - 1
            selectedWidgetItemID = card.listItems(page: page - 1).last?.id
        } else {
            selectedWidgetItemID = nil
        }
        return true
    }

    /// Return while a widget is selected: the highlighted row, or the card itself when none is.
    func activateSelectedWidget() {
        guard let selected = selectedWidgetID else { return }
        activateWidget(WidgetActivation(cardID: selected, itemID: selectedWidgetItemID))
    }

    /// ⌘⇧↓ and ⌘⇧↑ on the selected card: its next or previous page. Returns false when nothing is selected.
    func turnWidgetPage(_ delta: Int) -> Bool {
        guard let selected = selectedWidgetID, selected != Self.widgetIntroID, widgetCards.contains(where: { $0.id == selected }) else { return false }
        showWidgetPage(selected, widgetPage(selected) + delta)
        return true
    }

    /// ⌘1–⌘9 on the selected card: opens the item showing that number. Returns false when nothing has it.
    func activateWidgetItem(number: Int) -> Bool {
        guard let selected = selectedWidgetID, let card = widgetCards.first(where: { $0.id == selected }),
              let item = card.numberShortcuts(page: widgetPage(selected)).first(where: { $0.value == number })?.key else { return false }
        activateWidget(WidgetActivation(cardID: selected, itemID: item))
        return true
    }

    private func perform(_ command: WidgetCommand) {
        selectedWidgetID = nil
        switch command {
        case .query(let text):
            query = text
            searchFocusRequest = UUID()
        case .openEvent(let event):
            dismiss()
            CalendarAgenda.open(event)
        case .openCalendar:
            dismiss()
            Task { @MainActor in try? await DefaultHandler.openCalendar(workspace: NSWorkspace.shared) }
        case .requestCalendarAccess:
            widgets.requestCalendarAccess()
        case .openCalendarPrivacy:
            dismiss()
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") { openURL(url) }
        case .useLocation:
            widgets.useLocation()
        case .openNote(let id):
            dismiss()
            onNote(.open(id))
        case .openSettings:
            dismiss()
            onNote(.widgetSettings)
        case .openURL(let url):
            dismiss()
            openURL(url)
        case .openConversation(let id):
            if let conversation = conversations.live.first(where: { ObjectIdentifier($0) == id }) { selectConversation(conversation) }
        case .openAIChat:
            presentAIChat()
        case .focusPane(let session):
            agents.focus(session)
        case .openExtension(let id, let query):
            if let ext = extensions.extensions.first(where: { $0.id == id }) { enterScope(ext, input: query) }
        case .openExtensionSettings:
            dismiss()
            onNote(.extensionSettings)
        case .focusRexPane(let pane):
            rex.focus(pane) { [weak self] error in
                guard let self else { return }
                if let error { self.actionFeedback = error } else { self.dismiss() }
            }
        }
    }
    func openAISettings() { dismiss(); onNote(.aiSettings) }

    func toggleActions() {
        guard let selectedRow, selectedRow.supportsActions else { return }
        showingAppMenu = false
        actionTarget = actionTarget == nil ? selectedRow : nil
    }

    /// Opens or closes the Volant menu; it replaces any open item actions so only one popover shows.
    func toggleAppMenu() {
        actionTarget = nil
        showingAppMenu.toggle()
    }

    /// Runs a Volant menu item. Links open in the browser and app commands, including the changelog in
    /// Settings → What's New, go to the app delegate;
    /// both hide the launcher first, as every other command that leaves it does.
    func performMenuItem(_ item: LauncherMenuItem) {
        showingAppMenu = false
        switch item {
        case .feedback: dismiss(); openURL(LauncherMenuItem.feedbackURL())
        case .manual: dismiss(); openURL(LauncherMenuItem.manualURL)
        case .changelog: dismiss(); onNote(.whatsNew)
        case .updates: dismiss(); onNote(.checkForUpdates)
        case .about: dismiss(); onNote(.about)
        case .settings: openSettings()
        case .quit: onNote(.quit)
        }
    }

    /// Opens an extension row's link. An app link, such as `todoist://task?id=…`, that no installed app
    /// handles falls back to the row's other link, typically the same item on the web. Returns whether
    /// anything opened.
    static func openExtensionLink(_ url: URL, fallback: URL?, open: (URL) -> Bool = { QuicklinkResolver.open($0) }) -> Bool {
        open(url) || (fallback.map(open) ?? false)
    }

    /// Runs an Actions menu entry. Extension rows run their own actions through the extension; other
    /// rows use the built-in application and file actions.
    func performMenuEntry(_ entry: LauncherMenuEntry, target snapshot: ResultRow) {
        if case .extensionItem(let item, let source) = snapshot {
            guard let target = selectedRow, target.id == snapshot.id else { actionTarget = nil; return }
            actionTarget = nil
            switch entry {
            case .item(.reveal): activateSecondary()
            case .item(.copyPath): if let link = item.url { copy(link) }
            case .item: activate(rowID: target.id)
            case .custom(let action): runItemAction(source, item: item, action: action.id)
            case .copy: copyItem(source, item: item)
            }
            return
        }
        guard case .item(let action) = entry else { actionTarget = nil; return }
        performAction(action, target: snapshot)
    }

    /// Copies an extension row's `copy` because the owner chose it, from Return or the Actions menu. The
    /// launcher stays open and shows "Copied SVG" or why nothing was copied; a download that finishes after
    /// the launcher moved on still copies but shows nothing.
    func copyItem(_ ext: InstalledExtension, item: ExtensionItem) {
        let gen = generation
        extensions.copy(ext, item: item) { [weak self] result in
            guard let self, gen == self.generation else { return }
            switch result {
            case .success(let confirmation): self.actionFeedback = confirmation
            case .failure(let error): self.actionFeedback = "\(ext.name): \(error.localizedDescription)"
            }
        }
        searchFocusRequest = UUID()
    }

    /// Runs a list extension's row action, or tells it a row was opened when `action` is nil, and shows
    /// the rows it returns. An action that returns no rows runs the list again, keeping the selected row
    /// where it still exists, so a hidden story disappears and a completed task goes. A confirmation such
    /// as "Completed “Ship 0.3.3”" and errors appear as feedback.
    func runItemAction(_ ext: InstalledExtension, item: ExtensionItem, action: String?) {
        guard !extensionRunning else { notice = String(localized: "An extension is already running."); return }
        extensionRunning = true
        let gen = generation, opened = action == nil
        extensions.runAction(ext, item: item, action: action, query: extensionItemsQuery, filter: extensionItemsFilter) { [weak self] result in
            guard let self else { return }
            if self.finishExtensionRun() { return }
            switch result {
            case .success(let outcome):
                guard !opened, gen == self.generation else { return }
                if let notice = outcome.notice { self.actionFeedback = notice }
                guard let items = outcome.items else { self.runExtension(ext, input: self.extensionItemsQuery, keepingSelection: true); return }
                let selectedID = self.selectedRow?.id
                self.showExtensionItems(items, from: ext)
                self.notice = items.isEmpty ? String(localized: "\(ext.name) returned nothing.", comment: "Launcher notice when an extension returns no rows") : nil
                self.selection = selectedID.flatMap { id in self.rows.firstIndex { $0.id == id } } ?? 0
            case .failure(let error):
                if !opened { self.actionFeedback = "\(ext.name): \(error.localizedDescription)" }
            }
        }
    }

    func performAction(_ action: LauncherItemAction, target snapshot: ResultRow) {
        // A menu snapshot never authorizes a different or removed result.
        guard let target = selectedRow, target.id == snapshot.id, rows.contains(where: { $0.id == target.id }) else { actionTarget = nil; return }
        switch action {
        case .editEntry: openEntryEditor(for: target, deleting: false); return
        case .deleteEntry: openEntryEditor(for: target, deleting: true); return
        case .queueClip, .removeQueued: actionTarget = nil; activateSecondary(); searchFocusRequest = UUID(); return
        case .moveUp, .moveDown:
            actionTarget = nil
            if case .queuedClip(let clip, _) = target { moveInPasteQueue(clip, by: action == .moveUp ? -1 : 1) }
            searchFocusRequest = UUID()
            return
        case .open where target.actionURL == nil: actionTarget = nil; activate(rowID: target.id); searchFocusRequest = UUID(); return
        default: break
        }
        guard let url = target.actionURL else { actionTarget = nil; return }
        if case .app(let app) = target, !index.apps.contains(where: { $0.id == app.id }) { actionTarget = nil; return }
        actionTarget = nil
        switch action {
        case .open: activate(rowID: target.id)
        case .reveal:
            if case .worktree(let item, _, _) = target { revealWorktree(item); return }
            guard case .server(let server) = target else { activateSecondary(); return }
            guard let executable = server.executable else { actionFeedback = String(localized: "The executable’s location is unavailable."); return }
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: executable)])
            dismiss()
        case .copyURL: copyText(url.absoluteString); actionFeedback = String(localized: "URL copied.")
        case .copyPort:
            guard case .server(let server) = target else { return }
            copyText(String(server.port)); actionFeedback = String(localized: "Port copied.")
        case .copyPID:
            guard case .server(let server) = target else { return }
            copyText(String(server.pid)); actionFeedback = String(localized: "Process ID copied.")
        case .openInTerminal:
            guard case .worktree(let item, _, _) = target else { return }
            openWorktreeInTerminal(item)
        case .copyBranch:
            guard case .worktree(let item, _, _) = target, let branch = item.branch else { return }
            copyText(branch); actionFeedback = String(localized: "Branch copied.")
        case .removeWorktree:
            guard case .worktree(let item, _, _) = target, !item.stale, !item.locked else { return }
            if let holder = Worktrees.holder(of: item, among: worktreeHolders) {
                actionFeedback = String(localized: "\(holder, format: .verbatim) is working in this worktree. Stop it first.", comment: "Worktrees: removal refused; the value names a server or agent")
                return
            }
            worktreeRemoval = item
        case .pruneWorktrees:
            guard case .worktree(let item, _, _) = target, item.stale else { return }
            pruneWorktrees(in: item.repository)
        case .contents:
            guard case .app = target else { return }
            if NSWorkspace.shared.open(url.appendingPathComponent("Contents", isDirectory: true)) { dismiss() }
            else { actionFeedback = String(localized: "Could not open package contents.") }
        case .copyPath: copyText(url.path); actionFeedback = String(localized: "Path copied.")
        case .copyName: copyText(target.actionTitle); actionFeedback = String(localized: "Name copied.")
        case .copyBundleID:
            guard case .app = target, let identifier = Bundle(url: url)?.bundleIdentifier else { actionFeedback = String(localized: "Bundle identifier unavailable."); return }
            copyText(identifier); actionFeedback = String(localized: "Bundle identifier copied.")
        case .configure:
            if case .app(let app) = target { editApp(app) }
        case .favorite:
            guard case .app(let app) = target else { return }
            do {
                config = try Preferences.updateFavorite(app.id, expected: config.favoriteApps.contains(app.id), at: actionConfigURL)
                refresh()
                actionFeedback = config.favoriteApps.contains(app.id) ? String(localized: "Added to Favorites.") : String(localized: "Removed from Favorites.")
            } catch { actionFeedback = String(localized: "Could not save Favorites. Reload configuration and try again.") }
        case .resetRanking:
            if usage.resetRanking(for: target.id) { refresh(); actionFeedback = String(localized: "Learned ranking reset.") }
            else { actionFeedback = String(localized: "Could not reset ranking. Try again.") }
        case .editEntry, .deleteEntry, .queueClip, .moveUp, .moveDown, .removeQueued: return
        }
        searchFocusRequest = UUID()
    }

    func editApp(_ app: AppEntry) {
        guard index.apps.contains(where: { $0.id == app.id }) else { return }
        dismiss()
        onNote(.editApp(app))
    }

    /// Shift-Command-Return on a conversion: run it the other way, with the answer as the input.
    func activateSwap() {
        guard case .calculation(let answer, _)? = selectedRow, let swap = answer.swapQuery else { return }
        query = swap
        searchFocusRequest = UUID()
    }

    /// Command-Return: reveal, copy the other field, or for a calculation put its answer in the
    /// search field and stay open, so the next calculation can build on it.
    func activateSecondary() {
        guard let row = selectedRow else { return }
        switch row {
        case .calculation(let answer, _):
            query = answer.copyText
            searchFocusRequest = UUID()
            return
        case .file(let file): FileSearch.reveal(file)
        case .app(let app): NSWorkspace.shared.activateFileViewerSelecting([app.url])
        case .server(let server): copy(server.url.absoluteString)
        case .worktree(let item, _, _): copy(item.path); actionFeedback = String(localized: "Path copied.")
        case .clip(let clip): addToPasteQueue(clip); return
        case .queuedClip(let clip, _): removeFromPasteQueue(clip); return
        case .contact(let contact): if let field = contact.secondaryField { copy(field.value) }
        case .extensionItem(let item, _):
            guard let link = item.secondaryURL, let url = URL(string: link) else { activateSelection(); return }
            _ = Self.openExtensionLink(url, fallback: item.url.flatMap(URL.init(string:)))
        default: activateSelection(); return
        }
        dismiss()
    }
}

