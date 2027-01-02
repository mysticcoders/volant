import AppKit
import ServiceManagement
import Combine
import VolantCore

/// Owns the long-lived services: menu bar item, hotkeys, app index, clipboard monitor, and the panel.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The one connection to the input helper, shared by dictation, Search Menu Items and Settings.
    /// It connects only when the owner has chosen Type at the cursor or turned on Search Menu Items.
    private let inputHost = InputHostConnection()
    private lazy var dictationAccess = DictationTypingAccess(client: inputHost, canReconnect: { [weak self] in
        guard let model = self?.panel.model else { return true }
        return !model.dictation.isListening && !model.dictationTypesAtCursor
    })
    /// Turning Search Menu Items off stops the helper only when dictation isn't typing with it.
    private lazy var menuItemsAccess = MenuItemsAccess(client: inputHost, canDisconnect: { [weak self] in
        guard let self else { return true }
        return self.config.dictationOutput == .copy && !self.panel.model.dictationTypesAtCursor
    })
    private lazy var settingsPanel: SettingsWindowController = SettingsWindowController(conversations: panel.model.conversations, dictationAccess: dictationAccess,
                                                                                        menuItemsAccess: menuItemsAccess, openAI: { [weak self] configuration in
        guard let self else { return }
        self.settingsPanel.window?.orderOut(nil)
        self.panel.model.acp.configure(configuration)
        if !self.panel.isVisible { self.panel.toggle() }
        self.panel.model.presentAIChat()
        self.panel.makeKeyAndOrderFront(nil)
        if !self.panel.model.acp.active, !self.panel.model.acp.canResume { self.panel.model.acp.start() }
    }, showWelcome: { [weak self] in
        self?.settingsPanel.window?.orderOut(nil)
        self?.showWelcome()
    }, clearClipboard: { [weak self] in self?.clipboardStore.clear(); self?.panel.model.clearPasteQueue() }, editFocus: { [weak self] in
        self?.settingsPanel.window?.orderOut(nil)
        self?.panel.showFocusForm(editing: false)
    }, onChange: { [weak self] in self?.reloadConfig(); self?.notesStore.reload() })
    private func showAISettings() {
        panel.orderOut(nil)
        showSettings()
        settingsPanel.state.section = .ai
    }

    private func openAIChat() {
        guard !panel.model.acp.active else { return }
        let acp = panel.model.acp
        let configuration = try? AIConfiguration.load()
        // With no provider chosen, the chat shows installed agents to pick from; Settings opens only when
        // a chosen API connection still needs its key.
        if !acp.openChat(configuration: configuration, connect: acp.start), configuration?.isConfigured == true { showAISettings() }
    }

    private lazy var settingsSync: ICloudSettingsSync = {
        let sync = ICloudSettingsSync(onApplied: { [weak self] in self?.reloadConfig() })
        sync.onStatus = { [weak self] status in self?.settingsPanel.state.iCloudStatus = status.text }
        return sync
    }()

    private let currencyRates = CurrencyRatesStore()
    /// The floating indicator for hotkey dictation, created on first use.
    private lazy var dictationIndicator = DictationIndicatorPanel(model: panel.model.dictationIndicator)
    private let pasteQueueStatus = DictationIndicatorModel()
    /// The same floating indicator, saying what the Copy Next shortcut put on the clipboard.
    private lazy var pasteQueueIndicator = DictationIndicatorPanel(model: pasteQueueStatus)
    private let dictationEscape = DictationEscapeKey(register: { HotKeyCenter.shared.register($0, handler: $1) },
                                                     unregister: { HotKeyCenter.shared.unregister($0) })
    private var dictationIndicatorObserver: AnyCancellable?
    private let updater = AppUpdater()
    private var statusItem: NSStatusItem?
    private var memoryCheck: MemoryCheck?
    /// Read before `config` loads, because loading writes a default file when none exists; a fresh
    /// install is how the Welcome window tells a new Mac from an existing one.
    private let configExistedAtLaunch = FileManager.default.fileExists(atPath: Preferences.configURL.path)
    private var config = Preferences.load()
    private var summonRegistered = true
    private var welcome: WelcomeWindowController?
    private let index = AppIndex()
    private var indexObserver: AnyCancellable?
    private lazy var clipboardStore = ClipboardStore(retention: config.clipboardRetention)
    private lazy var clipboardMonitor = ClipboardMonitor(store: clipboardStore)
    private let notesStore = NotesStore()
    private lazy var notesSync: NotesICloudSync = {
        let sync = NotesICloudSync(store: notesStore)
        sync.onStatus = { [weak self] status in self?.settingsPanel.state.notesICloudStatus = status.text }
        return sync
    }()
    /// Created on first use. Pane previews follow `config.rexPanePreviews`; turning them on or off
    /// in the window writes the configuration and reloads it, so Settings shows the same choice.
    private lazy var rexOverview = RexOverviewWindowController(model: RexOverviewModel(previewsAllowed: config.rexPanePreviews, save: { [weak self] allowed in
        try Preferences.updateBoolean("rexPanePreviews", value: allowed)
        self?.reloadConfig()
    }))
    private var rexOverviewCreated = false
    /// Created on first use, which is also when its saved files are looked up.
    private lazy var fileShelf = FileShelfPanel(store: FileShelfStore())
    private lazy var notesPanel: NotesPanel = {
        let notes = NotesPanel(store: notesStore)
        notes.floatingPeer = panel
        panel.floatingPeer = notes
        return notes
    }()
    private let focus = FocusController()
    private let focusActions = FocusBarActions()
    private lazy var focusBar = FocusBarPanel(controller: focus, actions: focusActions)
    private lazy var focusReminder = FocusReminderPanel(controller: focus, snoozeMinutes: { [weak self] in self?.config.focus.snoozeMinutes ?? 3 })
    private lazy var focusStatusItem = FocusStatusItem(controller: focus, actions: focusActions)
    private lazy var focusNotch = FocusNotchPanel(controller: focus, actions: focusActions, snoozeMinutes: { [weak self] in self?.config.focus.snoozeMinutes ?? 3 })
    private lazy var breaks = BreakController(preferences: config.breaks)
    private lazy var breakPresenter = BreakPresenter(controller: breaks)
    /// The MCP server AI apps reach through volant-mcp; listens only while Connected Apps is on.
    /// Asks the owner before an AI app's sensitive request; Always Allow is saved per app and tool.
    private lazy var mcpApprovals: MCPApprovals = {
        let approvals = MCPApprovals()
        approvals.preferences = { [weak self] in self?.config.mcpServer ?? MCPPreferences() }
        approvals.remember = { [weak self] client, tool in self?.alwaysAllowMCP(client: client, tool: tool) }
        return approvals
    }()
    private lazy var mcp: MCPListener = {
        let listener = MCPListener()
        let approvals = mcpApprovals
        let toolbox = MCPToolbox(notes: notesStore, configURL: Preferences.configURL, breakHistoryURL: BreakHistoryStore.defaultURL,
                                 breakStatus: { [weak self] in (self?.config.breaks.enabled ?? false, self?.breaks.statusText() ?? "") },
                                 focusStatus: { [weak self] in
                                     guard let self, let session = self.focus.session else { return nil }
                                     return (session.setup.goal, session.isPaused, self.focus.timeText())
                                 },
                                 configChanged: { [weak self] in self?.reloadConfig() },
                                 focusControl: { [weak self] control in
                                     MCPToolbox.relay(self, control, unavailable: "Focus isn't available.") { $0.controlFocus($1) }
                                 },
                                 breakControl: { [weak self] control in
                                     MCPToolbox.relay(self, control, unavailable: "Breaks aren't available.") { $0.controlBreaks($1) }
                                 },
                                 approve: { client, tool, summary in await approvals.ask(client: client, tool: tool, summary: summary) },
                                 clipboard: { [weak self] query, limit in
                                     guard let self, self.clipboardStore.state != .retrying else { return nil }
                                     return self.clipboardStore.recent(limit: limit, matching: query).filter { $0.kind == .text }.map { ($0.text, $0.copiedAt) }
                                 },
                                 files: { term in
                                     await withCheckedContinuation { continuation in
                                         _ = HomeFileSearchClient.shared.search(term) { result in
                                             if case .success(let entries) = result { continuation.resume(returning: entries) } else { continuation.resume(returning: nil) }
                                         }
                                     }
                                 },
                                 currency: { [weak self] query in await self?.convertForMCP(query) },
                                 weather: { place in
                                     await withCheckedContinuation { continuation in
                                         WeatherStore.throughHelper(.place(place), nil) { data, message in
                                             let report = data.flatMap(WeatherReport.decode)
                                             continuation.resume(returning: (report, report == nil ? (HostMessage.display(message) ?? HostMessage(.weatherUnavailable).text) : nil))
                                         }
                                     }
                                 })
        listener.makeTools = { toolbox.tools($0, client: $1) }
        listener.makeResources = { _ in toolbox.resources() }
        listener.onNewClient = { [weak self] client in self?.recordMCPClient(client) }
        return listener
    }()
    private lazy var panel: LauncherPanel = LauncherPanel(index: index, clipboard: clipboardStore, notes: notesStore, config: config, focus: focus, breaks: breaks) { [weak self] action in
        switch action {
        case .settings: self?.showSettings()
        case .widgetSettings:
            self?.showSettings()
            self?.settingsPanel.state.section = .widgets
        case .extensionSettings:
            self?.showSettings()
            self?.settingsPanel.state.section = .extensions
        case .ai: self?.openAIChat()
        case .aiSettings: self?.showAISettings()
        case .reloadConfig: self?.reloadConfig()
        case .editApp(let app):
            self?.showSettings()
            self?.settingsPanel.edit(app)
        case .agents: self?.showAgents()
        case .rexOverview:
            self?.rexOverviewCreated = true
            self?.rexOverview.show()
        case .open(let id): self?.notesPanel.open(noteID: id)
        case .create(let text): self?.notesPanel.openNew(text: text)
        case .confetti: ConfettiWindow.celebrate()
        case .camera: self?.showCamera()
        case .systemAction(let action): self?.performSystemAction(action)
        case .checkForUpdates: self?.checkForUpdates()
        case .whatsNew:
            self?.showSettings()
            self?.settingsPanel.state.section = .whatsNew
        case .menuItemsSettings:
            self?.showSettings()
            self?.settingsPanel.state.section = .search
        case .about:
            NSApp.activate(ignoringOtherApps: true)
            NSApp.orderFrontStandardAboutPanel(nil)
        case .quit: NSApp.terminate(nil)
        case .welcome: self?.showWelcome()
        case .fileShelf: self?.fileShelf.toggle(dragging: false)
        }
    }

    private let extensionUpdateChecker = ExtensionUpdateChecker()

    /// Shows extension updates from the last accepted catalog in the launcher, and runs the daily
    /// catalog check when the owner turned it on.
    private func startExtensionUpdates() {
        let checker = extensionUpdateChecker
        checker.manager = { [weak self] in
            let manager = self?.panel.model.extensions ?? ExtensionManager()
            manager.loadIfNeeded()
            return manager
        }
        checker.enabled = { [weak self] in self?.config.extensionUpdateChecks == true }
        checker.onCheck = { [weak self] in self?.panel.model.extensions.invalidateCatalog() }
        panel.model.extensionUpdates = { checker.available() }
        checker.start()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Preferences.resolvedSupportDirectory.moveLegacyDefaults(in: .standard)
        if CommandLine.arguments.contains("--acp-check") {
            // The smoke check keeps its resume record in its own suite, apart from the owner's.
            let model = ACPModel(resumeStore: UserDefaults(suiteName: "volant.acp-check")!)
            model.project = "/tmp/volant-acp-fixture"
            if let index = CommandLine.arguments.firstIndex(of: "--acp-provider"), CommandLine.arguments.indices.contains(index + 1) {
                model.provider = CommandLine.arguments[index + 1]
            }
            model.start()
            var submitted = false
            var checkTimer: Timer?
            checkTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
                if model.state.phase == "failed" {
                    print("ACP check failed: " + model.state.status)
                    checkTimer?.invalidate(); model.disconnect(); NSApp.terminate(nil)
                } else if model.state.phase == "ready" && !model.submitting {
                    if CommandLine.arguments.contains("--acp-prompt-check") && !submitted {
                        submitted = true
                        model.draft = "Reply with exactly VOLANT_ACP_OK. Do not use tools or read or change files."
                        model.send()
                    } else {
                        let output = model.state.messages.filter { $0.role == "Agent" }.map(\.text).joined()
                        print("ACP initialized: " + model.state.agentName + "; session: " + (model.state.sessionID == nil ? "missing" : "created"))
                        if submitted { print("ACP prompt: " + (output.contains("VOLANT_ACP_OK") ? "passed" : "failed: " + model.state.status)) }
                        checkTimer?.invalidate(); model.disconnect(); NSApp.terminate(nil)
                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 80) {
                print("ACP check timed out: " + model.state.status)
                checkTimer?.invalidate(); model.disconnect(); NSApp.terminate(nil)
            }
            return
        }
        if CommandLine.arguments.contains("--agents-check") {
            let model = panel.model.agents
            model.connect()
            if CommandLine.arguments.contains("--focus-current-pane"), let pane = ProcessInfo.processInfo.environment["HERDR_PANE_ID"] {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    if let session = model.sessions.first(where: { $0.paneID == pane }) { model.focus(session) }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                print("Herdr bridge: \(model.connected && !model.busy ? "connected" : "failed"); sessions: \(model.sessions.count); \(model.message)")
                if CommandLine.arguments.contains("--focus-current-pane") { print("Focus current pane: \(model.lastFocusSucceeded == true ? "passed" : "failed")") }
                model.disconnect()
                NSApp.terminate(nil)
            }
            return
        }
        if CommandLine.arguments.contains("--agents") {
            DispatchQueue.main.async { [weak self] in self?.showAgents() }
        }

        NSApp.setActivationPolicy(config.showInDock ? .regular : .accessory)
        applyTheme()
        if let ai = try? AIConfiguration.load() { panel.model.acp.configure(ai) }
        if config.syncSettingsWithICloud { settingsSync.update(enabled: true) }
        notesSync.update(enabled: config.syncSettingsWithICloud)
        panel.model.inputHost = inputHost
        panel.model.menuItems.client = inputHost
        currencyRates.loadCache()
        currencyRates.onUpdate = { [weak self] in self?.panel.model.refreshForCurrencyRates() }
        panel.model.onCalculationQuery = { [weak self] query in self?.currencyRates.noteQuery(query) }
        updater.onChange = { [weak self] in self?.panel.model.refreshForAppIndex() }
        panel.model.appUpdate = { [weak self] in self?.updater.availableVersion }
        updater.start()
        installApplicationMenu()
        installStatusItem()
        startFocus()
        startBreaks()
        mcp.apply(config.mcpServer)
        indexObserver = index.$apps.sink { [weak self] apps in self?.settingsPanel.state.apps = apps }
        index.start()
        clipboardMonitor.start()
        registerHotKeys()
        dictationIndicatorObserver = panel.model.dictationIndicator.$phase.removeDuplicates().sink { [weak self] phase in
            self?.updateDictationEscape(listening: phase == .listening)
        }
        if let i = CommandLine.arguments.firstIndex(of: "--run-extension"), CommandLine.arguments.indices.contains(i + 1) {
            let manager = ExtensionManager()
            manager.onLog = { print("log: \($0)") }
            manager.reload()
            let input = CommandLine.arguments.indices.contains(i + 2) ? CommandLine.arguments[i + 2] : ""
            guard let ext = manager.search(CommandLine.arguments[i + 1]).first else { print("no such extension"); exit(2) }
            manager.runText(ext, input: input) { result in
                switch result {
                case .success(let out):
                    if let notice = out.notice { print("notice: \(notice)") }
                    print("result: \(out.text ?? "")"); exit(0)
                case .failure(let err): print("error: \(err.localizedDescription)"); exit(1)
                }
            }
            return
        }
        startExtensionUpdates()
        if CommandLine.arguments.contains("--import-raycast") {
            DispatchQueue.main.async { [weak self] in self?.settingsPanel.showRaycastImport() }
        }
        if CommandLine.arguments.contains("--settings") {
            DispatchQueue.main.async { [weak self] in self?.showSettings() }
        }
        if CommandLine.arguments.contains("--register-login") {
            try? SMAppService.mainApp.register()
            print("login item: \(SMAppService.mainApp.status == .enabled ? "enabled" : "not enabled")")
        }
        let launchedForTask = ["--import-raycast", "--settings", "--agents", "--show", "--notes"].contains { CommandLine.arguments.contains($0) }
        var showingWelcome = false
        switch WelcomeLaunch.decide(configExisted: configExistedAtLaunch, completed: config.welcomeCompleted) {
        case .markDone: try? WelcomeModel.markCompleted()
        case .show where !launchedForTask && !CommandLine.arguments.contains("--memory-check"):
            // Recorded as not done yet, so a Welcome that never closed shows again next launch.
            try? Preferences.updateBoolean("welcomeCompleted", value: false)
            showingWelcome = true
            DispatchQueue.main.async { [weak self] in self?.showWelcome() }
        case .show, .skip: break
        }
        applyCaffeinateSetting()
        if config.showOnLaunch && !showingWelcome && !launchedForTask {
            // AppKit is ready on the next main turn; Spotlight results refresh independently.
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.panel.isVisible else { return }
                self.panel.toggle()
            }
        }
        if CommandLine.arguments.contains("--notes") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.notesPanel.toggle() }
        }
        if CommandLine.arguments.contains("--show") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                guard let self else { return }
                self.panel.toggle()
                if let i = CommandLine.arguments.firstIndex(of: "--query"), CommandLine.arguments.indices.contains(i + 1) {
                    self.panel.setQuery(CommandLine.arguments[i + 1])
                }
            }
        }
        if CommandLine.arguments.contains("--memory-check") {
            let check = MemoryCheck(steps: .init(
                showLauncher: { [weak self] in if self?.panel.isVisible == false { self?.panel.toggle() } },
                setQuery: { [weak self] in self?.panel.setQuery($0) },
                hideLauncher: { [weak self] in if self?.panel.isVisible == true { self?.panel.toggle() } },
                showSettings: { [weak self] in self?.showSettings() },
                closeSettings: { [weak self] in self?.settingsPanel.window?.close() }))
            memoryCheck = check
            check.run()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !panel.isVisible { panel.toggle(source: .workspace) }
        else { panel.makeKeyAndOrderFront(nil) }
        sender.activate(ignoringOtherApps: true)
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        breaks.stop()
        mcp.stop()
        breakPresenter.close()
        panel.model.caffeinate.stop()
        panel.model.restoreDictationVolume()
        clipboardMonitor.stop()
        notesStore.flush()
        HotKeyCenter.shared.unregisterAll()
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let wing = NSImage(named: "VolantWing") {
            wing.size = NSSize(width: 16, height: 16)
            wing.isTemplate = true
            item.button?.image = wing
        } else {
            item.button?.image = NSImage(systemSymbolName: "arrow.up.forward.circle", accessibilityDescription: "Volant")
        }
        item.button?.setAccessibilityLabel("Volant")
        let menu = StatusMenu.make(target: self, show: #selector(togglePanel), settings: #selector(showSettings), update: #selector(checkForUpdates))
        item.menu = menu
        statusItem = item
    }

    /// Creates the focus bar, reminder and menu bar item, which follow the controller from then on,
    /// and celebrates completed sessions.
    private func startFocus() {
        focus.onComplete = { ConfettiWindow.celebrate() }
        focusActions.edit = { [weak self] in self?.panel.showFocusForm(editing: true) }
        focusActions.resetPosition = { [weak self] in self?.focusBar.resetPosition() }
        focusBar.refresh()
        focusStatusItem.refresh()
        focusNotch.refresh()
        focusReminder.shownElsewhere = { [weak self] in self?.focusNotch.isShowingSession == true }
    }

    /// Runs an AI app's Focus request the way the launcher's quick start does, with the remembered block
    /// list and an optional goal and length, without changing the remembered setup. Returns why it
    /// couldn't, or nil.
    private func controlFocus(_ control: MCPToolbox.FocusControl) -> String? {
        switch control {
        case .start(let goal, let minutes):
            let remembered = config.focus.lastSetup
            focus.start(FocusSetup(goal: goal ?? remembered.goal, minutes: minutes ?? remembered.minutes, apps: remembered.apps,
                                   websites: remembered.websites, categories: remembered.categories))
        case .pause:
            guard let session = focus.session, !session.isPaused else { return "No Focus session is running." }
            focus.pause()
        case .resume:
            guard focus.session?.isPaused == true else { return "No Focus session is paused." }
            focus.resume()
        case .end:
            guard focus.isRunning else { return "No Focus session is running." }
            focus.end()
        }
        return nil
    }

    /// Runs an AI app's Breaks request through the break controller. Returns why it couldn't, or nil.
    private func controlBreaks(_ control: MCPToolbox.BreakControl) -> String? {
        switch control {
        case .takeNow:
            guard !breaks.isOnBreak else { return "A break is already running." }
            breaks.takeBreakNow()
        case .end:
            guard breaks.isOnBreak else { return "No break is running." }
            breaks.endBreak()
        case .skip:
            guard config.breaks.enabled || breaks.isOnBreak else { return "Break reminders are off, so there's no break to skip." }
            breaks.skip()
        case .pauseHour:
            guard config.breaks.enabled else { return "Break reminders are off." }
            breaks.pauseForAnHour()
        case .resume:
            guard breaks.isPaused else { return "Break reminders aren't paused." }
            breaks.resume()
        }
        return nil
    }

    /// Converts currency for an AI app the way the launcher does: noting the query may fetch rates
    /// through the rates helper, and the conversion waits up to eight seconds for them.
    private func convertForMCP(_ query: String) async -> CalculationAnswer? {
        currencyRates.noteQuery(query)
        for _ in 0..<32 {
            if let answer = MoneyCalculator.evaluate(query) { return answer }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return nil
    }

    /// Saves Always Allow for one AI app and sensitive tool, checked against the file as it is now.
    private func alwaysAllowMCP(client: String, tool: String) {
        guard let data = try? Data(contentsOf: Preferences.configURL),
              let current = try? JSONDecoder().decode(Preferences.self, from: data).mcpServer,
              !current.alwaysAllows(client: client, tool: tool) else { return }
        var updated = current
        updated.alwaysAllowed.append(MCPPreferences.grant(client: client, tool: tool))
        guard (try? Preferences.updateMCPServer(updated, expected: current)) != nil else { return }
        reloadConfig()
    }

    /// Remembers an AI app's name the first time its bridge connects, so Settings can list it with
    /// Disconnect. The patch is checked against the file as it is now, so it never overwrites an edit.
    private func recordMCPClient(_ client: String) {
        guard let data = try? Data(contentsOf: Preferences.configURL),
              let current = try? JSONDecoder().decode(Preferences.self, from: data).mcpServer,
              !current.knownClients.contains(client) else { return }
        var updated = current
        updated.knownClients.append(client)
        guard (try? Preferences.updateMCPServer(updated, expected: current)) != nil else { return }
        reloadConfig()
    }

    /// Starts the Break schedule and its windows. A break pauses a running Focus session and resumes
    /// it afterward; a session the owner had already paused is left paused.
    private func startBreaks() {
        breaks.pauseFocus = { [weak self] in
            guard let self, let session = self.focus.session, !session.isPaused else { return false }
            self.focus.pause()
            self.focus.dismissReminder()
            return true
        }
        breaks.resumeFocus = { [weak self] in
            guard let self, self.focus.session?.isPaused == true else { return }
            self.focus.resume()
        }
        breaks.alertPhone = { BreakPhoneAlerts.shared.send($0) }
        _ = breakPresenter
        breaks.start()
    }

    /// The Toggle Focus Session shortcut: ends the running session, or starts one with the last
    /// setup, opening the form instead when that setup blocks nothing.
    private func toggleFocus() {
        if focus.isRunning { focus.end(); return }
        let setup = config.focus.lastSetup
        guard setup.blocksAnything else { panel.showFocusForm(editing: false); return }
        focus.start(setup)
    }

    /// An app setting toggle's shortcut flips the setting without showing Volant; the app shows
    /// its own state, as Stream's indicator does, and a failed change beeps.
    private func toggleAppSetting(_ toggle: AppSettingToggle) {
        if case .failure = AppSettingToggleService().toggle(toggle) { NSSound.beep() }
    }

    /// The Copy Next shortcut: the next Paste Queue item goes on the clipboard and the app in front stays in front.
    private func copyNextFromPasteQueue() {
        let result = panel.model.copyNextFromPasteQueue()
        _ = pasteQueueIndicator
        pasteQueueStatus.finish(result.message, outcome: result.copied ? .copied : .failed)
    }

    private func registerHotKeys() {
        updateDictationEscape(listening: false)
        HotKeyCenter.shared.unregisterAll()
        var failures: [String] = []
        summonRegistered = true
        if let combo = KeyCombo(parsing: config.summonHotKey) {
            if HotKeyCenter.shared.register(combo, handler: { [weak self] in self?.togglePanelFromHotkey() }) == nil {
                summonRegistered = false
                failures.append(String(localized: "Show Volant shortcut unavailable: \(KeyCombo.display(config.summonHotKey))", comment: "Settings error when a global shortcut can't be registered; the value is the key combination"))
            }
        }
        if let combo = KeyCombo(parsing: config.notesHotKey) {
            if HotKeyCenter.shared.register(combo, handler: { [weak self] in self?.toggleNotes() }) == nil {
                failures.append(String(localized: "Open Notes shortcut unavailable: \(KeyCombo.display(config.notesHotKey))", comment: "Settings error when a global shortcut can't be registered; the value is the key combination"))
            }
        }
        if let combo = KeyCombo(parsing: config.emojiHotKey) {
            if HotKeyCenter.shared.register(combo, handler: { [weak self] in
                self?.panel.showEmoji()
            }) == nil { failures.append(String(localized: "Search Emoji shortcut unavailable: \(KeyCombo.display(config.emojiHotKey))", comment: "Settings error when a global shortcut can't be registered; the value is the key combination")) }
        }
        if let combo = KeyCombo(parsing: config.talkHotKey) {
            // The only hotkey that also acts on release: hold it to dictate, let go to transcribe.
            // A quick tap starts and the next tap stops, so both habits work.
            if HotKeyCenter.shared.register(combo, handler: { [weak self] in
                self?.beginDictationFromHotkey()
            }, onRelease: { [weak self] in
                self?.endDictationFromHotkey()
            }) == nil { failures.append(String(localized: "Dictate Text shortcut unavailable: \(KeyCombo.display(config.talkHotKey))", comment: "Settings error when a global shortcut can't be registered; the value is the key combination")) }
        }
        if let combo = KeyCombo(parsing: config.focusHotKey) {
            if HotKeyCenter.shared.register(combo, handler: { [weak self] in self?.toggleFocus() }) == nil {
                failures.append(String(localized: "Toggle Focus Session shortcut unavailable: \(KeyCombo.display(config.focusHotKey))", comment: "Settings error when a global shortcut can't be registered; the value is the key combination"))
            }
        }
        if let combo = KeyCombo(parsing: config.pasteQueueHotKey) {
            if HotKeyCenter.shared.register(combo, handler: { [weak self] in self?.copyNextFromPasteQueue() }) == nil {
                failures.append(String(localized: "\(SettingAnchor.copyNextQueued.title) shortcut unavailable: \(KeyCombo.display(config.pasteQueueHotKey))", comment: "Settings error when a global shortcut can't be registered; the values are the command name and the key combination"))
            }
        }
        if let combo = KeyCombo(parsing: config.fileShelfHotKey) {
            if HotKeyCenter.shared.register(combo, handler: { [weak self] in self?.fileShelf.toggle() }) == nil {
                failures.append(String(localized: "\(SettingAnchor.showFileShelf.title) shortcut unavailable: \(KeyCombo.display(config.fileShelfHotKey))", comment: "Settings error when a global shortcut can't be registered; the values are the command name and the key combination"))
            }
        }
        if let combo = KeyCombo(parsing: config.streamConnectionHotKey) {
            let toggle = AppSettingToggle.streamConnection
            if HotKeyCenter.shared.register(combo, handler: { [weak self] in self?.toggleAppSetting(toggle) }) == nil {
                failures.append(String(localized: "\(toggle.title) shortcut unavailable: \(KeyCombo.display(config.streamConnectionHotKey))", comment: "Settings error when a global shortcut can't be registered; the values are the command name and the key combination"))
            }
        }
        for (value, action) in [(config.lockScreenHotKey, SystemAction.lockScreen), (config.sleepDisplaysHotKey, .sleepDisplays)] {
            guard let combo = KeyCombo(parsing: value) else { continue }
            if HotKeyCenter.shared.register(combo, handler: { [weak self] in self?.performSystemAction(action) }) == nil {
                failures.append(String(localized: "\(action.title) shortcut unavailable: \(KeyCombo.display(value))", comment: "Settings error when a global shortcut can't be registered; the values are the command name and the key combination"))
            }
        }
        failures += AppHotKeys.register(config.appHotKeys) { [weak self] message in
            guard let state = self?.settingsPanel.state else { return }
            if !state.registrationErrors.contains(message) { state.registrationErrors.append(message) }
        }
        settingsPanel.state.registrationErrors = failures
        updateDictationEscape(listening: panel.model.dictationIndicator.isListening)
    }

    private func installApplicationMenu() {
        let bar = NSMenu()
        let item = NSMenuItem()
        bar.addItem(item)
        let menu = NSMenu(title: "Volant")
        menu.addItem(withTitle: String(localized: "Agents…", comment: "Application menu item"), action: #selector(showAgents), keyEquivalent: "").target = self
        menu.addItem(withTitle: String(localized: "Check for Updates…", comment: "Application menu item"), action: #selector(checkForUpdates), keyEquivalent: "").target = self
        let settings = menu.addItem(withTitle: String(localized: "Settings…", comment: "Application menu item"), action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Quit Volant", comment: "Application menu item"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
        item.submenu = menu
        // Preserve standard text-editing shortcuts in the native notes editor.
        let editItem = NSMenuItem()
        bar.addItem(editItem)
        let edit = NSMenu(title: String(localized: "Edit", comment: "Edit menu title in the menu bar"))
        for (title, selector, key) in [(String(localized: "Undo", comment: "Edit menu item"), "undo:", "z"), (String(localized: "Cut", comment: "Edit menu item"), "cut:", "x"), (String(localized: "Copy", comment: "Edit menu item"), "copy:", "c"), (String(localized: "Paste", comment: "Edit menu item"), "paste:", "v"), (String(localized: "Select All", comment: "Edit menu item"), "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(selector), keyEquivalent: key)
        }
        editItem.submenu = edit
        NSApp.mainMenu = bar
    }

    @objc private func showAgents() {
        NSApp.activate(ignoringOtherApps: true)
        panel.showAgents()
    }

    @objc private func checkForUpdates() { updater.checkForUpdates() }

    @objc private func showSettings() {
        panel.orderOut(nil)
        settingsPanel.refresh(config, apps: index.apps)
        settingsPanel.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func toggleNotes() { notesPanel.toggle() }

    /// Runs a Welcome button's action over the Welcome window, which stays open so setup can continue
    /// after the launcher or Settings is done. Closing it first handed keyboard focus away just as the
    /// launcher appeared, and the launcher hides itself when it loses focus. The action waits for the
    /// button's click to finish, so the launcher becomes key after the Welcome window has handled it.
    private func overWelcome(_ next: @escaping (AppDelegate) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            next(self)
        }
    }

    /// Shows the launcher if it is hidden, then runs `then` on it.
    private func showLauncher(then: (AppDelegate) -> Void) {
        if !panel.isVisible { panel.toggle() }
        then(self)
    }

    /// Opens the Welcome window, from the first launch, the `welcome` command or Settings › About.
    /// Its buttons show the launcher, AI Chat or Settings over it and leave it open; closing it records
    /// it as done on this Mac.
    @objc func showWelcome() {
        panel.orderOut(nil)
        if let welcome { welcome.present(); return }
        let actions = WelcomeActions(
            tryQuery: { [weak self] text in self?.overWelcome { $0.showLauncher { $0.panel.setQuery(text) } } },
            connectAgent: { [weak self] provider in self?.overWelcome { $0.showLauncher { $0.panel.model.chooseAIProvider(provider) } } },
            browseCatalog: { [weak self] in self?.overWelcome { $0.showLauncher { $0.panel.model.openExtensionCatalog() } } },
            openDictationSettings: { [weak self] in self?.overWelcome { $0.showSettings(); $0.settingsPanel.state.section = .dictation } },
            openAISettings: { [weak self] in self?.overWelcome { $0.showAISettings() } },
            openSearchSettings: { [weak self] in self?.overWelcome { $0.showSettings(); $0.settingsPanel.state.section = .search } },
            configChanged: { [weak self] in self?.reloadConfig() })
        let model = WelcomeModel(config: config, summonRegistered: summonRegistered, actions: actions)
        let controller = WelcomeWindowController(model: model) { [weak self] in
            try? WelcomeModel.markCompleted()
            self?.reloadConfig()
        }
        welcome = controller
        controller.present()
    }

    /// Held long enough to be a hold rather than a tap, the release stops dictation. A tap leaves
    /// it listening so the same key can stop it, which is how push-to-talk and toggle both work.
    private var dictationPressedAt: Date?

    private func beginDictationFromHotkey() {
        let model = panel.model
        if model.dictation.isListening {
            dictationPressedAt = nil
            model.finishDictation()
            return
        }
        dictationPressedAt = Date()
        _ = dictationIndicator
        model.toggleDictation(stopHint: String(localized: "Release or press \(KeyCombo.display(config.talkHotKey)) to stop", comment: "Dictation indicator hint; the value is the dictation key combination"), surface: .indicator)
    }

    /// Holds unmodified Escape as a Carbon hotkey only while the indicator is listening, so Escape
    /// cancels without Volant taking focus, plus unmodified Return to finish when the dictation
    /// types at the cursor, and tells the indicator which of them to mention.
    private func updateDictationEscape(listening: Bool) {
        let model = panel.model
        model.dictationIndicator.escapeCancels = dictationEscape.update(
            listening: listening, finishesOnReturn: model.dictationTypesAtCursor,
            onEscape: { [weak model] in model?.cancelDictation() },
            onReturn: { [weak model] in model?.finishDictation() })
        model.dictationIndicator.returnFinishes = dictationEscape.isReturnRegistered
    }

    private func endDictationFromHotkey() {
        guard let pressedAt = dictationPressedAt else { return }
        dictationPressedAt = nil
        guard Date().timeIntervalSince(pressedAt) >= 0.4 else { return }
        panel.model.finishDictation()
    }

    private func togglePanelFromHotkey() {
        let started = ProcessInfo.processInfo.systemUptime
        panel.toggle(source: .hotkey, requestedAt: started)
    }
    @objc private func togglePanel() { panel.toggle(source: .menu) }

    /// Created on first use, so the camera is never touched before Open Camera is chosen.
    private lazy var cameraWindow: CameraPreviewWindow = {
        let window = CameraPreviewWindow()
        window.onFailure = { [weak self] message in
            guard let self else { return }
            if !self.panel.isVisible { self.panel.toggle() }
            self.panel.model.actionFeedback = message
        }
        return window
    }()

    private func showCamera() { cameraWindow.present() }

    /// One path for the launcher and the hotkeys. The launcher is hidden first and the action
    /// runs a moment later, so it is not on screen when the Mac locks or a dialog appears. A
    /// failure reopens the launcher with the reason rather than failing silently.
    private func performSystemAction(_ action: SystemAction) {
        panel.orderOut(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, let problem = SystemActions.perform(action) else { return }
            if !self.panel.isVisible { self.panel.toggle() }
            self.panel.model.actionFeedback = problem
        }
    }

    /// Applies the color theme and its light or dark appearance; a nil appearance follows macOS,
    /// including its automatic switching.
    private func applyTheme() {
        let appearance = config.appearance
        MainActor.assumeIsolated { ThemeStore.shared.apply(appearance) }
    }

    /// Starts or ends the Caffeinate session the "while Volant runs" setting keeps, in the owner's
    /// display mode. Quitting releases it through `applicationWillTerminate`.
    private func applyCaffeinateSetting() {
        panel.model.caffeinate.keepAwakeWhileRunning(config.caffeinateWhileRunning, display: config.caffeinateKeepsDisplayAwake)
    }

    @objc private func reloadConfig() {
        let loaded = Preferences.load()
        if let error = Preferences.loadError {
            let alert = NSAlert()
            alert.messageText = String(localized: "Configuration not applied", comment: "Alert title when config.json couldn't be loaded")
            alert.informativeText = error
            if let window = settingsPanel.window { settingsPanel.showWindow(nil); alert.beginSheetModal(for: window) }
            return
        }
        config = loaded
        breaks.apply(config.breaks)
        mcp.apply(config.mcpServer)
        applyCaffeinateSetting()
        if config.dictationOutput == .copy, !config.searchMenuItems, !panel.model.dictationTypesAtCursor { inputHost.disconnect() }
        NSApp.setActivationPolicy(config.showInDock ? .regular : .accessory)
        applyTheme()
        settingsPanel.refresh(config, apps: index.apps)
        registerHotKeys()
        welcome?.model.refresh(config: config, summonRegistered: summonRegistered)
        panel.apply(config: config)
        if rexOverviewCreated { rexOverview.model.updateAllowed(config.rexPanePreviews) }
        if let ai = try? AIConfiguration.load() { panel.model.conversations.apply(ai) }
        clipboardStore.retention = config.clipboardRetention
        settingsSync.update(enabled: config.syncSettingsWithICloud)
        notesSync.update(enabled: config.syncSettingsWithICloud)
        currencyRates.keyChanged()
    }
}
