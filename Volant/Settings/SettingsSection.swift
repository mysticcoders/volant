import SwiftUI

/// The Settings sidebar, in order: the core sections, the features in groups by what they are for,
/// then Volant's own pages. Keywords and setting names let the sidebar search find a section by a
/// setting it contains, not only by its name.
enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "General"
    case appearance = "Appearance"
    case keyboardShortcuts = "Keyboard Shortcuts"
    case appShortcuts = "App Shortcuts"
    case data = "Data & Configuration"
    case ai = "AI"
    case agentActivity = "Agent Activity"
    case search = "Search"
    case widgets = "Widgets"
    case extensions = "Extensions"
    case clipboard = "Clipboard"
    case dictation = "Dictation"
    case focus = "Focus"
    case breaks = "Breaks"
    case yourVolant = "Your Volant"
    case whatsNew = "What’s New"
    case about = "About"

    /// The sidebar's groups, in order. The core group and Volant's own pages have no heading; each
    /// feature group is headed by what its sections are for.
    enum Group: CaseIterable {
        case core, agents, launcher, writing, wellBeing, volant

        var title: String? {
            switch self {
            case .core, .volant: nil
            case .agents: String(localized: "AI & Agents", comment: "Settings sidebar group heading over AI and Agent Activity")
            case .launcher: String(localized: "Launcher", comment: "Settings sidebar group heading over Search, Widgets and Extensions")
            case .writing: String(localized: "Writing", comment: "Settings sidebar group heading over Clipboard and Dictation")
            case .wellBeing: String(localized: "Well-being", comment: "Settings sidebar group heading over Focus and Breaks")
            }
        }
    }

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
        case .search: String(localized: "settings.section.search", defaultValue: "Search",
                             comment: "Settings sidebar section for where file and menu results come from; a noun, the name of a place in Settings, not the verb")
        case .widgets: String(localized: "Widgets", comment: "Settings sidebar section for the launcher's widget row")
        case .yourVolant: String(localized: "Your Volant", comment: "Settings sidebar section showing the owner's own usage on this Mac")
        case .whatsNew: String(localized: "What’s New", comment: "Settings sidebar section")
        case .about: String(localized: "About", comment: "Settings sidebar section")
        }
    }

    var group: Group {
        switch self {
        case .general, .appearance, .keyboardShortcuts, .appShortcuts, .data: .core
        case .ai, .agentActivity: .agents
        case .search, .widgets, .extensions: .launcher
        case .clipboard, .dictation: .writing
        case .focus, .breaks: .wellBeing
        case .yourVolant, .whatsNew, .about: .volant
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

    /// The settings in a section, as their rows name them, so a search in any language finds a
    /// setting by the words on screen and the sidebar can open the section at that setting.
    var settings: [SettingAnchor] {
        switch self {
        case .general: [.launchAtLogin, .showInDock, .showOnLaunch, .language, .keepAwake, .keepDisplayOn]
        case .appearance: [.mode, .colorTheme, .size, .opacity, .compact, .raycastThemes]
        case .keyboardShortcuts: [.showVolant, .openNotes, .searchEmoji, .dictateText, .lockScreen, .sleepDisplays, .toggleFocus, .copyNextQueued, .showFileShelf]
        case .appShortcuts: []
        case .data: [.reloadConfiguration, .iCloudSync, .importRaycast, .cryptoPrices, .coinGeckoKey]
        case .agentActivity: [.herdrActivity, .rexActivity, .rexPreviews, .aiChatActivity]
        case .ai: [.agentsOnThisMac, .workingFolder, .modelID, .letAIApps, .connectedApps]
        case .breaks: [.remindBreaks, .strictness, .headsUp, .phoneAlerts]
        case .clipboard: [.keepClipboard, .clearClipboard]
        case .dictation: [.speechEngine, .dictationOutput, .removeFillers, .formatNumbers, .cleanUp, .dictationSounds, .lowerVolume, .vocabulary, .closeMatches]
        case .extensions: [.allowCommunity, .dailyUpdates, .networkAccess, .location]
        case .focus: [.focusBlocks, .snooze, .toggleFocus]
        case .search: [.useFSearch, .searchMenuItems]
        case .widgets: [.addWidget, .weather]
        case .yourVolant, .whatsNew, .about: []
        }
    }

    /// Whether a sidebar search matches this section's title, one of its keywords or a setting's name.
    func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return true }
        return ([title] + keywords + settings.map(\.title)).contains { $0.localizedCaseInsensitiveContains(query) }
    }

    /// The settings whose names contain the search, for the sidebar to show under the section.
    func matchingSettings(_ query: String) -> [SettingAnchor] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return [] }
        return settings.filter { $0.title.localizedCaseInsensitiveContains(query) }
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
