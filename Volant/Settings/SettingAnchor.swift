import SwiftUI

/// One setting the sidebar search can find, with the name its row shows. A row marks itself with
/// `settingAnchor(_:)`, so opening a search match scrolls the section to that row and highlights it.
enum SettingAnchor: String, Hashable {
    case launchAtLogin, showInDock, showOnLaunch, language, keepAwake, keepDisplayOn
    case mode, colorTheme, size, opacity, compact, raycastThemes
    case showVolant, openNotes, searchEmoji, dictateText, lockScreen, sleepDisplays, toggleFocus, copyNextQueued, showFileShelf
    case reloadConfiguration, iCloudSync, importRaycast, cryptoPrices, coinGeckoKey
    case herdrActivity, rexActivity, rexPreviews, aiChatActivity
    case agentsOnThisMac, workingFolder, modelID, letAIApps, connectedApps
    case remindBreaks, strictness, headsUp, phoneAlerts
    case keepClipboard, clearClipboard
    case speechEngine, dictationOutput, removeFillers, formatNumbers, cleanUp, dictationSounds, lowerVolume, vocabulary, closeMatches
    case allowCommunity, dailyUpdates, networkAccess, location
    case focusBlocks, snooze
    case useFSearch, searchMenuItems
    case addWidget, weather

    var title: String {
        switch self {
        case .launchAtLogin: String(localized: "Launch at Login")
        case .showInDock: String(localized: "Show Volant in the Dock")
        case .showOnLaunch: String(localized: "Show launcher when Volant starts")
        case .language: String(localized: "Language", comment: "Settings row choosing Volant's display language")
        case .keepAwake: String(localized: "Keep Mac awake while Volant runs")
        case .keepDisplayOn: String(localized: "Keep display on and unlocked")
        case .mode: String(localized: "Mode")
        case .colorTheme: String(localized: "Color Theme")
        case .size: String(localized: "Size")
        case .opacity: String(localized: "Opacity")
        case .compact: String(localized: "Compact")
        case .raycastThemes: String(localized: "Raycast themes")
        case .showVolant: String(localized: "Show Volant", comment: "Keyboard Shortcuts settings row")
        case .openNotes: String(localized: "Open Notes", comment: "Keyboard Shortcuts settings row")
        case .searchEmoji: String(localized: "Search Emoji", comment: "Keyboard Shortcuts settings row")
        case .dictateText: String(localized: "Dictate Text", comment: "Keyboard Shortcuts settings row")
        case .lockScreen: String(localized: "Lock Screen", comment: "Keyboard Shortcuts settings row")
        case .sleepDisplays: String(localized: "Sleep Displays", comment: "Keyboard Shortcuts settings row")
        case .toggleFocus:
            String(localized: "Toggle Focus Session", comment: "Keyboard Shortcuts settings row: start a Focus session with the last setup, or end the running one")
        case .copyNextQueued:
            String(localized: "Copy Next from Paste Queue", comment: "Keyboard Shortcuts settings row: puts the next Paste Queue item on the clipboard")
        case .showFileShelf: String(localized: "Show File Shelf", comment: "Keyboard Shortcuts settings row: shows or hides the File Shelf window")
        case .reloadConfiguration: String(localized: "Reload Configuration")
        case .iCloudSync: String(localized: "Sync settings and notes with iCloud")
        case .importRaycast: String(localized: "Import from Raycast…")
        case .cryptoPrices: String(localized: "Crypto prices")
        case .coinGeckoKey: String(localized: "CoinGecko key")
        case .herdrActivity: String(localized: "Herdr agent activity")
        case .rexActivity: String(localized: "Rex pane activity")
        case .rexPreviews: String(localized: "Pane previews in Rex Overview")
        case .aiChatActivity: String(localized: "AI Chat activity")
        case .agentsOnThisMac: String(localized: "Agents on This Mac")
        case .workingFolder: String(localized: "Working folder")
        case .modelID: String(localized: "Model ID")
        case .letAIApps: String(localized: "Let AI apps use Volant", comment: "Settings › AI › Connected Apps switch")
        case .connectedApps: String(localized: "Connected Apps", comment: "Settings › AI section header for the MCP server")
        case .remindBreaks: String(localized: "Remind me to take breaks", comment: "Breaks setting: turn break reminders on")
        case .strictness: String(localized: "Strictness", comment: "Breaks setting: how firmly a break asks the owner to step away")
        case .headsUp: String(localized: "Heads-up a minute before", comment: "Breaks setting: show a notice a minute before each break")
        case .phoneAlerts: String(localized: "Alert my iPhone and Apple Watch", comment: "Breaks setting: notify Volant for iPhone when a break starts and ends")
        case .keepClipboard: String(localized: "Keep", comment: "Settings › Clipboard: how many copied items clipboard history keeps")
        case .clearClipboard:
            String(localized: "Clear Clipboard History…", comment: "Settings › Clipboard button that deletes every saved clipboard item after confirming")
        case .speechEngine: String(localized: "Speech engine")
        case .dictationOutput: String(localized: "Dictation output")
        case .removeFillers: String(localized: "Remove filler words")
        case .formatNumbers: String(localized: "Format numbers, punctuation and lists")
        case .cleanUp: String(localized: "Clean up with Apple Intelligence")
        case .dictationSounds: String(localized: "Play sounds when dictation starts and stops")
        case .lowerVolume: String(localized: "Lower volume while dictating")
        case .vocabulary: String(localized: "Vocabulary")
        case .closeMatches: String(localized: "Also fix close matches")
        case .allowCommunity: String(localized: "Allow community extensions")
        case .dailyUpdates: String(localized: "Check for updates daily")
        case .networkAccess: String(localized: "Network Access")
        case .location: String(localized: "Location")
        case .focusBlocks: String(localized: "Blocks", comment: "Settings › Focus: what a Focus session started from the last setup blocks")
        case .snooze: String(localized: "Snooze", comment: "Settings › Focus: the name of the snooze length setting, as sidebar search lists it")
        case .useFSearch: String(localized: "Use fsearch for file search")
        case .searchMenuItems: String(localized: "Search Menu Items")
        case .addWidget: String(localized: "Add Widget", comment: "Settings › Widgets: menu of widgets to add to the launcher")
        case .weather: String(localized: "Weather", comment: "Launcher widget title: the forecast for the owner's place")
        }
    }
}

/// A request to scroll the open section to a setting and highlight it. Each request is new, so
/// opening the same match twice highlights it twice.
struct SettingsHighlight: Equatable {
    let anchor: SettingAnchor
    let id = UUID()
}

private struct SettingsHighlightKey: EnvironmentKey {
    static let defaultValue: SettingsHighlight? = nil
}

extension EnvironmentValues {
    /// The setting Settings is scrolling to, which that setting's row highlights briefly.
    var settingsHighlight: SettingsHighlight? {
        get { self[SettingsHighlightKey.self] }
        set { self[SettingsHighlightKey.self] = newValue }
    }
}

extension View {
    /// Marks this row as the setting `anchor`, so a search match can scroll to it and highlight it.
    func settingAnchor(_ anchor: SettingAnchor) -> some View {
        modifier(SettingAnchorHighlight(anchor: anchor))
    }
}

/// Marks a row and, when a search opens it, scrolls the form so the row sits in the middle and tints
/// it for a moment, fading unless Reduce Motion is on. Settings' forms and sidebar are AppKit scroll
/// views underneath, so the row scrolls itself into place through its own view's enclosing scroll view.
private struct SettingAnchorHighlight: ViewModifier {
    let anchor: SettingAnchor
    @Environment(\.settingsHighlight) private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false
    @State private var shown: UUID?
    @State private var scrollRequest: UUID?

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.accentColor.opacity(lit ? 0.2 : 0))
                    .padding(.horizontal, -6)
                    .padding(.vertical, -3)
                    .background(ScrollIntoView(request: scrollRequest, centered: true))
            }
            .onAppear { light(highlight) }
            .onChange(of: highlight) { _, request in light(request) }
    }

    /// Lights the row once for a request naming it, then lets it fade. A lazy form may rebuild the
    /// row as it scrolls, so a request already shown is not shown again.
    private func light(_ request: SettingsHighlight?) {
        guard let request, request.anchor == anchor, request.id != shown else { return }
        shown = request.id
        scrollRequest = request.id
        lit = true
        let fade: Animation? = reduceMotion ? nil : .easeOut(duration: 0.6)
        ScrollIntoView.afterLayout(delay: 1.6) { withAnimation(fade) { lit = false } }
    }
}

/// An empty AppKit view that, each time `request` changes to a new value, scrolls its enclosing
/// scroll view to show it: centered for a setting, or just into view for a sidebar row.
struct ScrollIntoView: NSViewRepresentable {
    let request: UUID?
    var centered = false

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.setAccessibilityElement(false)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        guard let request, request != context.coordinator.handled else { return }
        context.coordinator.handled = request
        let centered = centered
        Self.afterLayout { Self.scroll(view, centered: centered) }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var handled: UUID?
    }

    /// Runs `work` on the main thread `delay` seconds from now, by default once SwiftUI has laid out a
    /// section that was just opened. A run loop timer, unlike a task on the main actor, also fires inside a nested run
    /// loop, which is how the Settings preview waits between captures.
    static func afterLayout(delay: TimeInterval = 0.1, _ work: @escaping @MainActor () -> Void) {
        Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { _ in MainActor.assumeIsolated { work() } }
    }

    /// Scrolls the nearest scroll view so `view` is visible, in the middle when `centered`.
    @MainActor static func scroll(_ view: NSView, centered: Bool) {
        guard let scroll = view.enclosingScrollView, let document = scroll.documentView else { return }
        let frame = view.convert(view.bounds, to: document)
        guard centered else { document.scrollToVisible(frame.insetBy(dx: 0, dy: -8)); return }
        let clip = scroll.contentView
        let visible = clip.bounds.height
        let maxY = max(0, document.frame.height - visible)
        let y = min(max(0, frame.midY - visible / 2), maxY)
        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: y))
        scroll.reflectScrolledClipView(clip)
    }
}
