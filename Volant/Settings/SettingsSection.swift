import SwiftUI

/// The Settings sidebar, in order: the core sections, the features under their own heading, then
/// Volant's own pages. Keywords and setting names let the sidebar search find a section by a setting
/// it contains, not only by its name.
enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "General"
    case appearance = "Appearance"
    case keyboardShortcuts = "Keyboard Shortcuts"
    case appShortcuts = "App Shortcuts"
    case data = "Data & Configuration"
    case agentActivity = "Agent Activity"
    case ai = "AI"
    case breaks = "Breaks"
    case clipboard = "Clipboard"
    case dictation = "Dictation"
    case extensions = "Extensions"
    case focus = "Focus"
    case search = "Search"
    case widgets = "Widgets"
    case yourVolant = "Your Volant"
    case whatsNew = "What’s New"
    case about = "About"

    /// The sidebar's three groups. Only features carry a heading.
    enum Group { case core, features, volant }

    var id: String { rawValue }
    var title: String {
        switch self {
        case .general: String(localized: "General", comment: "Settings sidebar section")
        case .appearance: String(localized: "Appearance", comment: "Settings sidebar section")
        case .keyboardShortcuts: String(localized: "Keyboard Shortcuts", comment: "Settings sidebar section")
        case .appShortcuts: String(localized: "App Shortcuts", comment: "Settings sidebar section")
        case .data: String(localized: "Data & Configuration", comment: "Settings sidebar section")
        case .agentActivity: String(localized: "Agent Activity", comment: "Settings sidebar section: which coding-agent activity the launcher shows (Herdr, Rex, AI Chat)")
        case .ai: String(localized: "AI", comment: "Settings sidebar section")
        case .breaks: String(localized: "Breaks", comment: "Settings sidebar section for break reminders")
        case .clipboard: String(localized: "Clipboard", comment: "Settings sidebar section for clipboard history")
        case .dictation: String(localized: "Dictation", comment: "Settings sidebar section")
        case .extensions: String(localized: "Extensions", comment: "Settings sidebar section")
        case .focus: String(localized: "Focus", comment: "Settings sidebar section for Volant's Focus sessions, not macOS Focus")
        case .search: String(localized: "Search", comment: "Settings sidebar section for where file and menu results come from")
        case .widgets: String(localized: "Widgets", comment: "Settings sidebar section for the launcher's widget row")
        case .yourVolant: String(localized: "Your Volant", comment: "Settings sidebar section showing the owner's own usage on this Mac")
        case .whatsNew: String(localized: "What’s New", comment: "Settings sidebar section")
        case .about: String(localized: "About", comment: "Settings sidebar section")
        }
    }

    var group: Group {
        switch self {
        case .general, .appearance, .keyboardShortcuts, .appShortcuts, .data: .core
        case .yourVolant, .whatsNew, .about: .volant
        default: .features
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .appearance: "paintbrush.fill"
        case .keyboardShortcuts: "keyboard.fill"
        case .appShortcuts: "command"
        case .data: "externaldrive.fill"
        case .agentActivity: "terminal.fill"
        case .ai: "sparkles"
        case .breaks: "figure.walk"
        case .clipboard: "doc.on.clipboard.fill"
        case .dictation: "mic.fill"
        case .extensions: "puzzlepiece.extension.fill"
        case .focus: "target"
        case .search: "magnifyingglass"
        case .widgets: "rectangle.3.group.fill"
        case .yourVolant: "chart.bar.fill"
        case .whatsNew: "gift.fill"
        case .about: "info"
        }
    }

    var tint: Color {
        switch self {
        case .general, .keyboardShortcuts, .about: Color(nsColor: .systemGray)
        case .appearance: .indigo
        case .appShortcuts: .teal
        case .data: .blue
        case .agentActivity: Color(white: 0.25)
        case .ai: .pink
        case .breaks: .green
        case .clipboard: Color(red: 0.36, green: 0.46, blue: 0.62)
        case .dictation: .red
        case .extensions: .green
        case .focus: Color(red: 0.0, green: 0.55, blue: 0.5)
        case .search: .cyan
        case .widgets: .yellow
        case .yourVolant: .mint
        case .whatsNew: .purple
        }
    }

    /// English words a search may use for a section's settings; old section names stay here so a
    /// search remembered from an earlier version still lands.
    var keywords: [String] {
        switch self {
        case .general: ["login", "startup", "dock", "launch", "caffeinate", "display", "awake", "sleep", "language"]
        case .appearance: ["theme", "color", "dark", "light", "size", "opacity", "raycast theme", "compact"]
        case .keyboardShortcuts: ["hotkey", "shortcut", "notes", "emoji", "lock screen", "sleep displays", "dictate", "focus"]
        case .appShortcuts: ["alias", "hotkey", "application"]
        case .data: ["config", "json", "icloud", "sync", "backup", "import", "export", "raycast", "coingecko", "crypto"]
        case .agentActivity: ["status bar", "herdr", "rex", "agents", "footer", "ai chat", "activity", "panes"]
        case .ai: ["chat", "acp", "byok", "claude", "codex", "api key", "model", "apple intelligence", "ollama", "mcp", "connected apps"]
        case .breaks: ["break", "rest", "stretch", "eye strain", "reminder", "iphone", "apple watch"]
        case .clipboard: ["clipboard", "history", "copied", "paste", "retention", "clear", "clip"]
        case .dictation: ["microphone", "speech", "voice", "type", "filler", "accessibility", "sound", "volume", "vocabulary", "words", "dictionary", "parakeet"]
        case .extensions: ["catalog", "community", "network", "hosts", "install", "wasm", "location"]
        case .focus: ["focus", "snooze", "block", "distraction", "websites"]
        case .search: ["file search", "fsearch", "spotlight", "files", "disk", "menu items", "menus", "accessibility"]
        case .widgets: ["widget", "launcher", "calendar", "meeting", "weather", "glance"]
        case .yourVolant: ["stats", "statistics", "usage", "activity", "streak", "most used", "history"]
        case .whatsNew: ["changelog", "release notes", "new", "changes", "version", "update"]
        case .about: ["version", "acknowledgements", "license", "geonames", "website", "welcome"]
        }
    }

    /// The names of the settings in a section, as their rows show them, so a search in any language
    /// finds a setting by the words on screen and the sidebar can say which one matched.
    var settings: [String] {
        switch self {
        case .general:
            [String(localized: "Launch at Login"), String(localized: "Show Volant in the Dock"), String(localized: "Show launcher when Volant starts"),
             String(localized: "Language", comment: "Settings row choosing Volant's display language"), String(localized: "Keep Mac awake while Volant runs"),
             String(localized: "Keep display on and unlocked")]
        case .appearance:
            [String(localized: "Mode"), String(localized: "Color Theme"), String(localized: "Size"), String(localized: "Opacity"), String(localized: "Compact"),
             String(localized: "Raycast themes")]
        case .keyboardShortcuts:
            [String(localized: "Show Volant", comment: "Keyboard Shortcuts settings row"), String(localized: "Open Notes", comment: "Keyboard Shortcuts settings row"),
             String(localized: "Search Emoji", comment: "Keyboard Shortcuts settings row"), String(localized: "Dictate Text", comment: "Keyboard Shortcuts settings row"),
             String(localized: "Lock Screen", comment: "Keyboard Shortcuts settings row"), String(localized: "Sleep Displays", comment: "Keyboard Shortcuts settings row"),
             String(localized: "Toggle Focus Session", comment: "Keyboard Shortcuts settings row: start a Focus session with the last setup, or end the running one")]
        case .appShortcuts: []
        case .data:
            [String(localized: "Reload Configuration"), String(localized: "Sync settings and notes with iCloud"), String(localized: "Import from Raycast…"),
             String(localized: "Crypto prices"), String(localized: "CoinGecko key")]
        case .agentActivity:
            [String(localized: "Herdr agent activity"), String(localized: "Rex pane activity"), String(localized: "Pane previews in Rex Overview"),
             String(localized: "AI Chat activity")]
        case .ai:
            [String(localized: "Agents on This Mac"), String(localized: "Working folder"), String(localized: "Model ID"),
             String(localized: "Let AI apps use Volant", comment: "Settings › AI › Connected Apps switch"),
             String(localized: "Connected Apps", comment: "Settings › AI section header for the MCP server")]
        case .breaks:
            [String(localized: "Remind me to take breaks", comment: "Breaks setting: turn break reminders on"),
             String(localized: "Strictness", comment: "Breaks setting: how firmly a break asks the owner to step away"),
             String(localized: "Heads-up a minute before", comment: "Breaks setting: show a notice a minute before each break"),
             String(localized: "Alert my iPhone and Apple Watch", comment: "Breaks setting: notify Volant for iPhone when a break starts and ends")]
        case .clipboard:
            [String(localized: "Keep", comment: "Settings › Clipboard: how many copied items clipboard history keeps"),
             String(localized: "Clear Clipboard History…", comment: "Settings › Clipboard button that deletes every saved clipboard item after confirming")]
        case .dictation:
            [String(localized: "Speech engine"), String(localized: "Dictation output"), String(localized: "Remove filler words"),
             String(localized: "Format numbers, punctuation and lists"), String(localized: "Clean up with Apple Intelligence"),
             String(localized: "Play sounds when dictation starts and stops"), String(localized: "Lower volume while dictating"), String(localized: "Vocabulary"),
             String(localized: "Also fix close matches")]
        case .extensions:
            [String(localized: "Allow community extensions"), String(localized: "Check for updates daily"), String(localized: "Network Access"), String(localized: "Location")]
        case .focus:
            [String(localized: "Toggle Focus Session", comment: "Keyboard Shortcuts settings row: start a Focus session with the last setup, or end the running one")]
        case .search:
            [String(localized: "Use fsearch for file search"), String(localized: "Search Menu Items")]
        case .widgets:
            [String(localized: "Add Widget", comment: "Settings › Widgets: menu of widgets to add to the launcher"),
             String(localized: "Weather", comment: "Launcher widget title: the forecast for the owner's place")]
        case .yourVolant, .whatsNew, .about: []
        }
    }

    /// Whether a sidebar search matches this section's title, one of its keywords or a setting's name.
    func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return true }
        return ([title] + keywords + settings).contains { $0.localizedCaseInsensitiveContains(query) }
    }

    /// The settings whose names contain the search, for the sidebar to show under the section.
    func matchingSettings(_ query: String) -> [String] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return [] }
        return settings.filter { $0.localizedCaseInsensitiveContains(query) }
    }
}

/// A sidebar icon: a white symbol on a rounded tile in the section's color, as in System Settings.
struct SettingsIcon: View {
    let section: SettingsSection
    var body: some View {
        Image(systemName: section.symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(section.tint.gradient))
            .accessibilityHidden(true)
    }
}
