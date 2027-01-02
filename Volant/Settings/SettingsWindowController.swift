import AppKit
import Combine
import SwiftUI
import ServiceManagement
import VolantCore

final class SettingsState: ObservableObject {
    @Published var config = Preferences()
    @Published var apps: [AppEntry] = []
    @Published var section = SettingsSection.general
    @Published var editing: AppEntry?
    @Published var registrationErrors: [String] = []
    @Published var iCloudStatus = ICloudSettingsSync.Status.off.text
    @Published var notesICloudStatus: String?
    /// The setting a sidebar search match asked the open section to scroll to and highlight.
    @Published var highlight: SettingsHighlight?

    /// Opens `section`, scrolled to `setting` and highlighting it when one is given.
    func open(_ section: SettingsSection, at setting: SettingAnchor? = nil) {
        self.section = section
        highlight = setting.map { SettingsHighlight(anchor: $0) }
    }
}

/// Native settings; the injected configuration URL also supports isolated UI fixtures.
final class SettingsWindowController: NSWindowController {
    private lazy var raycastImport = RaycastImportWindowController(onChange: onChange)
    let state = SettingsState()
    private let onChange: () -> Void
    private let configURL: URL
    let usageURL: URL
    /// Changing section replaces the detail view, but AppKit keeps the key view loop it built for the
    /// first one, so Tab from the sidebar stopped reaching the new section's controls. The loop is
    /// rebuilt after each change.
    private var sectionChanges: AnyCancellable?

    /// `dictationAccess` and `menuItemsAccess` default to a real helper connection, which connects
    /// only when typing is chosen or Search Menu Items is on; fixtures pass ones with a fake client.
    /// `clearClipboard` empties the running app's clipboard history; without it, Settings › Clipboard
    /// offers no Clear button, so fixtures never touch a store. `editFocus` opens the launcher's Focus
    /// form with the last setup; without it, Settings › Focus offers no button for it.
    init(configURL: URL = Preferences.configURL, usageURL: URL = UsageStore.defaultURL, conversations: ACPConversations = ACPConversations(),
         dictationAccess: DictationTypingAccess = DictationTypingAccess(client: InputHostConnection()),
         menuItemsAccess: MenuItemsAccess = MenuItemsAccess(client: InputHostConnection()),
         openAI: @escaping (AIConfiguration) -> Void = { _ in }, showWelcome: (() -> Void)? = nil, clearClipboard: (() -> Void)? = nil,
         editFocus: (() -> Void)? = nil, onChange: @escaping () -> Void) {
        self.onChange = onChange
        self.configURL = configURL
        self.usageURL = usageURL
        let window = SettingsPanel(contentRect: NSRect(x: 0, y: 0, width: 820, height: 600),
                              styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.minSize = NSSize(width: 680, height: 500)
        window.title = String(localized: "Volant Settings", comment: "Settings window title")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.toolbar = NSToolbar(identifier: "VolantSettings")
        window.toolbarStyle = .unified
        window.collectionBehavior = [.fullScreenNone]
        window.setAccessibilitySubrole(.dialog)
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("VolantSettings")
        super.init(window: window)
        let hosting = NSHostingView(rootView: ThemedRoot(paletteText: false) {
            SettingsView(state: state, conversations: conversations, dictationAccess: dictationAccess, menuItemsAccess: menuItemsAccess, configURL: configURL, usageURL: usageURL, onChange: onChange, openAI: openAI, showWelcome: showWelcome,
                         clearClipboard: clearClipboard, editFocus: editFocus,
                         chooseAIProject: { [weak self] completion in self?.chooseAIProject(completion) },
                         chooseAccountFolder: { [weak self] completion in self?.chooseAccountFolder(completion) },
                         importRaycast: { [weak self] in self?.showRaycastImport() })
                .frame(minWidth: 680, idealWidth: 820, maxWidth: .infinity, minHeight: 500, idealHeight: 600, maxHeight: .infinity)
                .ignoresSafeArea(.container, edges: .top)
        })
        hosting.sizingOptions = []
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 820, height: 600))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: content.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
        window.contentView = content
        window.contentMinSize = NSSize(width: 680, height: 500)
        window.setFrame(NSWindow.frameRect(forContentRect: NSRect(x: 0, y: 0, width: 820, height: 600), styleMask: window.styleMask), display: false)
        window.center()
        sectionChanges = state.$section.dropFirst().sink { [weak window] _ in
            DispatchQueue.main.async { window?.recalculateKeyViewLoop() }
        }
    }
    private func chooseAIProject(_ completion: @escaping (URL?) -> Void) {
        guard let window, window.attachedSheet == nil else { return }
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true; picker.canChooseFiles = false; picker.allowsMultipleSelection = false
        picker.prompt = String(localized: "Use Project", comment: "Folder chooser button for the AI Chat working folder")
        picker.beginSheetModal(for: window) { result in completion(result == .OK ? picker.url : nil) }
    }
    /// The providers' own folders, ~/.claude and ~/.codex, are hidden, so hidden files are shown.
    /// Volant keeps only the chosen path; the agent helper passes it to the provider.
    private func chooseAccountFolder(_ completion: @escaping (URL?) -> Void) {
        guard let window, window.attachedSheet == nil else { return }
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true; picker.canChooseFiles = false; picker.allowsMultipleSelection = false
        picker.showsHiddenFiles = true
        picker.prompt = String(localized: "Use Folder", comment: "Folder chooser button for an AI account folder")
        picker.message = String(localized: "Choose the folder this account signs in with.")
        picker.beginSheetModal(for: window) { result in completion(result == .OK ? picker.url : nil) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func refresh(_ config: Preferences, apps: [AppEntry]? = nil, errors: [String]? = nil) {
        state.config = config
        if let apps { state.apps = apps }
        if let errors { state.registrationErrors = errors }
    }
    func edit(_ app: AppEntry) { state.section = .appShortcuts; state.editing = app; showWindow(nil); NSApp.activate(ignoringOtherApps: true) }
    func showRaycastImport() { raycastImport.showWindow(nil); NSApp.activate(ignoringOtherApps: true) }
}

private struct SettingsView: View {
    @ObservedObject var state: SettingsState
    @ObservedObject var conversations: ACPConversations
    let dictationAccess: DictationTypingAccess
    let menuItemsAccess: MenuItemsAccess
    let configURL: URL
    let usageURL: URL
    let onChange: () -> Void
    let openAI: (AIConfiguration) -> Void
    let showWelcome: (() -> Void)?
    let clearClipboard: (() -> Void)?
    let editFocus: (() -> Void)?
    let chooseAIProject: (@escaping (URL?) -> Void) -> Void
    let chooseAccountFolder: (@escaping (URL?) -> Void) -> Void
    let importRaycast: () -> Void
    @State private var search = ""
    @State private var sectionSearch = ""
    @Environment(\.volantTheme) private var theme
    @State private var error: String?
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var confirmingICloud = false
    /// The title band is the toolbar's height, so the traffic lights sit in the sidebar and the section
    /// title lines up with them. The split ignores the toolbar's safe area and insets the detail itself;
    /// a grouped form's scroll view still reaches under the band, so the title draws over it with an
    /// opaque background.
    private let titleBand: CGFloat = 52

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 220)
                .background(sidebarPane)
                .padding([.top, .leading, .bottom], 8)
            scrollingDetail
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.top, titleBand)
                .overlay(alignment: .top) {
                    Text(state.section.title)
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.leading, 24)
                        .frame(maxWidth: .infinity, minHeight: titleBand, maxHeight: titleBand, alignment: .leading)
                        .background(theme.windowBackground)
                        .accessibilityAddTraits(.isHeader)
                }
        }
        .background(theme.windowBackground)
        .ignoresSafeArea(.container, edges: .top)
        .sheet(item: $state.editing) { app in
            AppBindingEditor(app: app, configURL: configURL, onChange: onChange)
        }
        .alert("Couldn’t apply change", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    /// The sidebar floats as a rounded pane inset from the window's edges: translucent with the system
    /// themes, the palette's raised layer with a color theme.
    @ViewBuilder private var sidebarPane: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        if theme.hasPalette {
            shape.fill(theme.settingsCard)
        } else {
            SidebarMaterial().clipShape(shape)
        }
    }

    /// Sections filtered by the search field, in their groups. Return opens the first match, at its
    /// first matching setting.
    private var sidebar: some View {
        let visible = SettingsSection.allCases.filter { $0.matches(sectionSearch) }
        return VStack(spacing: 8) {
            SettingsSearchField(prompt: String(localized: "Search settings"), identifier: "settings-search", text: $sectionSearch) {
                if let first = visible.first { state.open(first, at: first.matchingSettings(sectionSearch).first) }
            }
            .padding(.horizontal, 12)
            .padding(.top, titleBand - 8)
            ScrollViewReader { proxy in
                List(selection: Binding(get: { state.section }, set: { if let section = $0 { state.open(section, at: section.matchingSettings(sectionSearch).first) } })) {
                    ForEach(SettingsSection.Group.allCases, id: \.self) { group in
                        groupSection(group, sections: visible.filter { $0.group == group })
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                .onChange(of: state.section) { _, section in proxy.scrollTo(section.id) }
                // Clearing a search that opened a section below the fold left its row out of sight,
                // with the list back at the top, so the selected row is brought into view again.
                .background(SelectedRowInView(trigger: sectionSearch))
            }
            .overlay {
                if visible.isEmpty { Text("No matching settings").foregroundStyle(.secondary) }
            }
        }
    }

    /// One sidebar group: its sections under the group's heading, or nothing when none matched.
    @ViewBuilder private func groupSection(_ group: SettingsSection.Group, sections: [SettingsSection]) -> some View {
        if !sections.isEmpty {
            if let title = group.title {
                Section(title) { ForEach(sections) { row($0) } }
            } else {
                Section { ForEach(sections) { row($0) } }
            }
        }
    }

    /// A section's row; while searching, it lists the settings that matched under its title, each
    /// opening the section at that setting.
    private func row(_ section: SettingsSection) -> some View {
        let matched = section.matchingSettings(sectionSearch)
        return Label {
            VStack(alignment: .leading, spacing: 1) {
                Text(section.title)
                ForEach(matched.prefix(3), id: \.self) { setting in
                    Button(setting.title) { state.open(section, at: setting) }
                        .buttonStyle(.plain).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        .help(String(localized: "Show \(setting.title, format: .verbatim)", comment: "Tooltip on a Settings search match; the value is the setting's name"))
                }
            }
        } icon: { SettingsIcon(section: section) }
            .tag(section)
    }

    /// The open section; the setting a search match asked for scrolls itself into view and lights up.
    private var scrollingDetail: some View {
        detail.environment(\.settingsHighlight, state.highlight)
    }

    @ViewBuilder private var detail: some View {
        switch state.section {
        case .general: general
        case .appearance: AppearanceSettingsView(appearance: state.config.appearance, configURL: configURL, onChange: onChange)
        case .keyboardShortcuts: keyboardShortcuts
        case .appShortcuts: shortcuts
        case .data: data
        case .agentActivity: agentActivity
        case .ai: AISettingsView(conversations: conversations, configURL: configURL, onChange: onChange, openConversation: openAI, chooseProject: chooseAIProject,
                                 chooseAccountFolder: chooseAccountFolder)
        case .breaks: Form { BreakSettingsSection(config: state.config, configURL: configURL, apply: apply) }.formStyle(.settings)
        case .clipboard: ClipboardSettingsView(config: state.config, configURL: configURL, apply: apply, clear: clearClipboard)
        case .dictation: DictationSettingsView(config: state.config, access: dictationAccess, apply: apply, configURL: configURL)
        case .extensions: ExtensionSettingsView(configURL: configURL, onChange: onChange)
        case .focus: focus
        case .search: SearchSettingsView(config: state.config, access: menuItemsAccess, apply: apply, configURL: configURL)
        case .widgets: WidgetSettingsView(config: state.config, configURL: configURL, apply: apply)
        case .yourVolant: YourVolantSettingsView(usageURL: usageURL, breakHistoryURL: usageURL.deletingLastPathComponent().appendingPathComponent("break-history.json"))
        case .whatsNew: WhatsNewSettingsView()
        case .about: AboutSettingsView(showWelcome: showWelcome)
        }
    }

    private var general: some View {
        Form {
            Section {
                Toggle("Launch at Login", isOn: Binding(get: { loginStatus == .enabled }, set: { enabled in
                    do {
                        if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        loginStatus = SMAppService.mainApp.status
                    } catch { self.error = error.localizedDescription; loginStatus = SMAppService.mainApp.status }
                }))
                .settingAnchor(.launchAtLogin)
                if loginStatus == .requiresApproval {
                    LabeledContent {
                        Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
                    } label: {
                        Text("Allow Volant in System Settings → General → Login Items.").foregroundStyle(.secondary)
                    }
                }
                Toggle("Show Volant in the Dock", isOn: boolean("showInDock", state.config.showInDock))
                    .settingAnchor(.showInDock)
                Toggle("Show launcher when Volant starts", isOn: boolean("showOnLaunch", state.config.showOnLaunch))
                    .settingAnchor(.showOnLaunch)
            }
            LanguageSettingSection()
            Section {
                Toggle(isOn: boolean("caffeinateWhileRunning", state.config.caffeinateWhileRunning)) {
                    Text("Keep Mac awake while Volant runs")
                    Text("Caffeinate runs from launch to quit. Stopping it by hand pauses this until the next launch.",
                         comment: "Settings › General › Caffeinate switch description")
                }
                .accessibilityIdentifier("caffeinate-while-running")
                .settingAnchor(.keepAwake)
                Toggle(isOn: boolean("caffeinateKeepsDisplayAwake", state.config.caffeinateKeepsDisplayAwake)) {
                    Text("Keep display on and unlocked")
                    Text("Off keeps only the Mac awake.", comment: "Settings › General › Caffeinate: description of Keep display on and unlocked")
                }
                .settingAnchor(.keepDisplayOn)
            } header: {
                Text("Caffeinate")
            }
        }
        .formStyle(.settings)
        .onAppear { loginStatus = SMAppService.mainApp.status }
    }

    private var keyboardShortcuts: some View {
        Form {
            Section {
                if !state.registrationErrors.isEmpty { Text(state.registrationErrors.joined(separator: "\n")).foregroundStyle(.red) }
                GlobalShortcutRow(title: String(localized: "Show Volant", comment: "Keyboard Shortcuts settings row"), key: "summonHotKey", value: state.config.summonHotKey, configURL: configURL, onChange: onChange)
                    .settingAnchor(.showVolant)
                GlobalShortcutRow(title: String(localized: "Open Notes", comment: "Keyboard Shortcuts settings row"), key: "notesHotKey", value: state.config.notesHotKey, configURL: configURL, onChange: onChange)
                    .settingAnchor(.openNotes)
                GlobalShortcutRow(title: String(localized: "Search Emoji", comment: "Keyboard Shortcuts settings row"), key: "emojiHotKey", value: state.config.emojiHotKey, configURL: configURL, onChange: onChange)
                    .settingAnchor(.searchEmoji)
                GlobalShortcutRow(title: String(localized: "Dictate Text", comment: "Keyboard Shortcuts settings row"), key: "talkHotKey", value: state.config.talkHotKey, configURL: configURL, onChange: onChange)
                    .settingAnchor(.dictateText)
                GlobalShortcutRow(title: String(localized: "Lock Screen", comment: "Keyboard Shortcuts settings row"), key: "lockScreenHotKey", value: state.config.lockScreenHotKey, configURL: configURL, onChange: onChange)
                    .settingAnchor(.lockScreen)
                GlobalShortcutRow(title: String(localized: "Sleep Displays", comment: "Keyboard Shortcuts settings row"), key: "sleepDisplaysHotKey", value: state.config.sleepDisplaysHotKey, configURL: configURL, onChange: onChange)
                    .settingAnchor(.sleepDisplays)
                GlobalShortcutRow(title: String(localized: "Toggle Focus Session", comment: "Keyboard Shortcuts settings row: start a Focus session with the last setup, or end the running one"), key: "focusHotKey", value: state.config.focusHotKey, configURL: configURL, onChange: onChange)
                    .settingAnchor(.toggleFocus)
                GlobalShortcutRow(title: SettingAnchor.copyNextQueued.title, key: "pasteQueueHotKey", value: state.config.pasteQueueHotKey, configURL: configURL, onChange: onChange)
                    .settingAnchor(.copyNextQueued)
                GlobalShortcutRow(title: SettingAnchor.showFileShelf.title, key: "fileShelfHotKey", value: state.config.fileShelfHotKey, configURL: configURL, onChange: onChange)
                    .settingAnchor(.showFileShelf)
                if !state.config.streamConnectionHotKey.isEmpty || NSWorkspace.shared.urlForApplication(withBundleIdentifier: AppSettingToggle.streamConnection.domain) != nil {
                    GlobalShortcutRow(title: AppSettingToggle.streamConnection.title, key: AppSettingToggle.streamConnection.hotKeyConfigurationKey, value: state.config.streamConnectionHotKey, configURL: configURL, onChange: onChange)
                }
            } footer: {
                SettingsFooter(String(localized: "Click a shortcut and press a new combination; it saves immediately. Hold Dictate Text while you speak, or tap it to start and again to stop."))
            }
        }
        .formStyle(.settings)
    }

    /// Focus's own section: what a session blocks, the snooze length and the shortcut that starts or
    /// ends a session, which Keyboard Shortcuts also lists.
    private var focus: some View {
        Form {
            FocusSetupSummarySection(setup: state.config.focus.lastSetup, edit: editFocus)
            FocusSettingsSection(config: state.config, configURL: configURL, apply: apply)
            Section {
                GlobalShortcutRow(title: String(localized: "Toggle Focus Session", comment: "Keyboard Shortcuts settings row: start a Focus session with the last setup, or end the running one"), key: "focusHotKey", value: state.config.focusHotKey, configURL: configURL, onChange: onChange)
                    .settingAnchor(.toggleFocus)
            } footer: {
                SettingsFooter(String(localized: "Starts a session with your last setup, or ends the one running.", comment: "Settings › Focus: footer under the Toggle Focus Session shortcut"))
            }
        }
        .formStyle(.settings)
    }

    /// Which coding-agent activity the launcher shows, from Herdr, Rex and AI Chat.
    private var agentActivity: some View {
        Form {
            Section {
                Toggle("Herdr agent activity", isOn: Binding(get: { state.config.statusBar.sources.contains("herdr") }, set: { value in
                    apply { try Preferences.updateStatusBar(enabled: value, at: configURL) }
                }))
                .settingAnchor(.herdrActivity)
                LabeledContent("Agents") {
                    Picker("Agents", selection: Binding(get: { state.config.statusBar.herdrFilter }, set: { value in
                        apply { try Preferences.updateStatusBar(filter: value, at: configURL) }
                    })) {
                        ForEach(Preferences.harnessOptions, id: \.id) { Text($0.title).tag($0.id) }
                    }.labelsHidden().fixedSize()
                }.disabled(!state.config.statusBar.sources.contains("herdr"))
            } header: {
                Text("Herdr")
            } footer: {
                SettingsFooter(String(localized: "Shows “Herdr: 3 waiting” in the launcher footer when agents on this Mac or your Herdr machines need you.",
                                      comment: "Settings › Agent Activity › Herdr footer"), learnMore: VolantDocs.agents)
            }
            Section {
                Toggle("Rex pane activity", isOn: Binding(get: { state.config.statusBar.sources.contains("rex") }, set: { value in
                    apply { try Preferences.updateStatusBar(source: "rex", enabled: value, at: configURL) }
                }))
                .settingAnchor(.rexActivity)
                Toggle(isOn: boolean("rexPanePreviews", state.config.rexPanePreviews)) {
                    Text("Pane previews in Rex Overview")
                    Text("Shows each pane’s last \(RexScript.previewLines, specifier: "%lld") lines, read only while the overview is open and never saved or logged.",
                         comment: "Settings › Agent Activity › Rex: description of Pane previews in Rex Overview; the value is a number of lines")
                }
                .accessibilityIdentifier("settings-rex-pane-previews")
                .settingAnchor(.rexPreviews)
            } header: {
                Text("Rex")
            } footer: {
                SettingsFooter(String(localized: "Shows “Rex: 2 waiting” in the launcher footer when a program in a Rex pane is waiting for you.",
                                      comment: "Settings › Agent Activity › Rex footer"), learnMore: VolantDocs.agents)
            }
            Section {
                Toggle("AI Chat activity", isOn: Binding(get: { state.config.statusBar.sources.contains("ai-chat") }, set: { value in
                    apply { try Preferences.updateStatusBar(source: "ai-chat", enabled: value, at: configURL) }
                }))
                .settingAnchor(.aiChatActivity)
            } header: {
                Text("AI Chat")
            } footer: {
                SettingsFooter(String(localized: "Shows your active conversation below the launcher’s search field, and whether it needs you."))
            }
        }
        .formStyle(.settings)
    }

    /// App aliases and hotkeys as one card of rows under a search field, laid out like the other sections.
    private var shortcuts: some View {
        let apps = state.apps.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
        return VStack(alignment: .leading, spacing: 10) {
            SettingsSearchField(prompt: String(localized: "Search applications"), identifier: "app-shortcuts-search", text: $search)
            Text("Type an alias to open the app from the launcher, or record a global hotkey. Aliases save on Return or when you leave the field.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
            if !state.registrationErrors.isEmpty {
                Text(state.registrationErrors.joined(separator: "\n")).font(.callout).foregroundStyle(.red).textSelection(.enabled)
                    .padding(.horizontal, 4)
            }
            HStack(spacing: 10) {
                Text("Application").frame(maxWidth: .infinity, alignment: .leading)
                Text("Alias").frame(width: 90, alignment: .leading)
                Text("Hotkey").frame(width: 160, alignment: .leading)
            }
            .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            .padding(.horizontal, 16).padding(.top, 6)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(apps) { app in
                        AppBindingRow(app: app, config: state.config, configURL: configURL, onChange: onChange)
                            .padding(.horizontal, 16).padding(.vertical, 6)
                    }
                }
                .padding(.vertical, 6)
                .background(theme.settingsCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.bottom, 24)
            }
            .overlay {
                if state.apps.isEmpty { Text("No applications indexed yet. This list updates automatically.").foregroundStyle(.secondary) }
                else if apps.isEmpty { Text("No matching applications").foregroundStyle(.secondary) }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 4)
    }

    private var data: some View {
        Form {
            Section {
                LabeledContent("config.json") {
                    Button("Open") { NSWorkspace.shared.open(configURL) }
                    Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([configURL]) }
                }
                LabeledContent("Apply edits made outside Settings") {
                    Button("Reload Configuration") { onChange() }
                }
                .settingAnchor(.reloadConfiguration)
            } header: {
                Text("Configuration")
            } footer: {
                SettingsFooter(String(localized: "Aliases, shortcuts and preferences live in one portable JSON file."))
            }
            Section {
                Toggle("Sync settings and notes with iCloud", isOn: Binding(get: { state.config.syncSettingsWithICloud }, set: { value in
                    if value { confirmingICloud = true } else { apply { try Preferences.updateBoolean("syncSettingsWithICloud", value: false, at: configURL) } }
                }))
                .settingAnchor(.iCloudSync)
                if state.config.syncSettingsWithICloud {
                    LabeledContent("Status") { Text(state.iCloudStatus).foregroundStyle(.secondary).multilineTextAlignment(.trailing) }
                }
                if let notes = state.notesICloudStatus {
                    LabeledContent("Notes") { Text(notes).foregroundStyle(.secondary).multilineTextAlignment(.trailing) }
                }
            } header: {
                Text("iCloud")
            } footer: {
                SettingsFooter(String(localized: "Keyboard shortcuts, snippets, quicklinks, aliases, appearance, dictation vocabulary and clipboard history length follow you to your other Macs; everything else stays on this Mac.",
                                      comment: "Settings › Data & Configuration › iCloud footer"), learnMore: VolantDocs.privacy)
            }
            Section {
                LabeledContent("Raycast") {
                    Button("Import from Raycast…", action: importRaycast)
                }
                .settingAnchor(.importRaycast)
                LabeledContent("Volant backup") {
                    Button("Import…") { if Backup.importBackup() { onChange() } }
                    Button("Export…") { Backup.export() }
                }
            } header: {
                Text("Import & Backup")
            } footer: {
                SettingsFooter(String(localized: "Imports show a preview before applying changes. Export a backup before moving to another Mac."))
            }
            CryptoKeySection(onChange: onChange)
        }
        .formStyle(.settings)
        .alert(String(localized: "Turn on iCloud sync?", comment: "Confirmation title before turning on iCloud settings sync"), isPresented: $confirmingICloud) {
            Button(String(localized: "Turn On", comment: "Confirms turning on iCloud settings sync")) {
                apply { try Preferences.updateBoolean("syncSettingsWithICloud", value: true, at: configURL) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Settings already in iCloud replace this Mac’s, and a copy of this Mac’s config.json is kept beside it. Notes move to iCloud Drive › Volant › Notes, and this Mac’s notes folder is kept as a dated backup. Turning sync off later copies your notes back.",
                 comment: "Confirmation message before turning on iCloud settings sync")
        }
    }
    private func boolean(_ key: String, _ value: Bool) -> Binding<Bool> {
        Binding(get: { value }, set: { newValue in apply { try Preferences.updateBoolean(key, value: newValue, at: configURL) } })
    }
    private func apply(_ action: () throws -> Void) {
        do { try action(); onChange() } catch { self.error = error.localizedDescription }
    }
}

/// An empty AppKit view beside the sidebar list that, whenever `trigger` changes, scrolls the list's
/// table so its selected row is visible. The table draws only the rows in view, so a selected row
/// below the fold has no view of its own to scroll from.
private struct SelectedRowInView: NSViewRepresentable {
    let trigger: String

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.setAccessibilityElement(false)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        guard trigger != context.coordinator.last else { return }
        context.coordinator.last = trigger
        ScrollIntoView.afterLayout {
            guard let table = Self.nearestTable(to: view), table.selectedRow >= 0 else { return }
            table.scrollRowToVisible(table.selectedRow)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var last: String?
    }

    /// The table closest to `view`: the first one inside its nearest ancestor that holds any.
    private static func nearestTable(to view: NSView) -> NSTableView? {
        var ancestor = view.superview
        while let current = ancestor {
            if let table = table(in: current) { return table }
            ancestor = current.superview
        }
        return nil
    }

    private static func table(in view: NSView) -> NSTableView? {
        (view as? NSTableView) ?? view.subviews.lazy.compactMap(table(in:)).first
    }
}

/// A dialog-style panel tells tiling window managers to float Settings.
final class SettingsPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) {
        // Escape inside a recorder or sheet belongs to that control first.
        guard attachedSheet == nil else { return }
        orderOut(sender)
    }
}
