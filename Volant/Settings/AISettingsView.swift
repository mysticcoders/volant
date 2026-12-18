import AppKit
import SwiftUI
import VolantCore

struct AISettingsView: View {
    /// The launcher's conversations; changes inside the current one reach this view through the list.
    @ObservedObject var conversations: ACPConversations
    let configURL: URL
    let onChange: () -> Void
    let openConversation: (AIConfiguration) -> Void
    let chooseProject: (@escaping (URL?) -> Void) -> Void
    /// Opens a folder chooser for a new account folder.
    var chooseAccountFolder: (@escaping (URL?) -> Void) -> Void = { _ in }
    var credentials = AICredentials.keychain
    @StateObject var discovery = AIModelDiscovery()
    @StateObject var agentDetection = ACPAgentDetection()
    @State private var config = AIConfiguration()
    @State private var saved = AIConfiguration()
    @State private var feedback: String?
    @State private var failed = false
    @State private var loaded = false
    @State private var keyDraft = ""
    var body: some View {
        Form {
            Section {
                Picker(selection: $config.connection) {
                    ForEach(AIConnectionKind.allCases) { Text($0.title).tag($0) }
                } label: {
                    Text("Chat with", comment: "Settings › AI: the menu choosing how AI Chat connects")
                    Text(summary(config.connection))
                }
                .disabled(!loaded)
                .accessibilityIdentifier("settings-ai-connection")
                .onChange(of: config.connection) { _, kind in
                    keyDraft = ""; discovery.cancel(); persist()
                    if kind == .local { discovery.discover() }
                    if kind == .acp { agentDetection.detect() } else { agentDetection.cancel() }
                }
            }
            if config.connection == .acp { detectedAgents; acpControls; accountControls }
            else if config.connection == .apple { appleControls }
            else { apiControls }
            MCPSettingsSection(configURL: configURL, onChange: onChange)
            Section {
                conversationRow
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    if !conversations.live.isEmpty { Text("Settings apply to the next conversation.") }
                    if let feedback {
                        Text(feedback).foregroundStyle(failed ? Color.red : Color.secondary).accessibilityLabel(feedback)
                    }
                }.font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.settings)
        .onAppear {
            do {
                config = try AIConfiguration.load(at: configURL); saved = config; loaded = true
                if config.connection == .local { discovery.discover() }
                if config.connection == .acp { agentDetection.detect() }
            } catch { report(String(localized: "Couldn’t load AI settings. Fix or reload the configuration before editing."), failure: true) }
        }
        .onChange(of: config.http.endpoint) { _, _ in discovery.endpointChanged(config.http.endpoint); keyDraft = "" }
        .onDisappear { discovery.cancel(); agentDetection.cancel(); keyDraft = ""; if loaded && config != saved { persist() } }
    }
    private var appleAvailability: AppleFoundationModel.Availability { AppleFoundationModel.availability }

    /// One line under the connection menu saying what the chosen kind is. The choice is a menu, not
    /// segments: four segments wide enough for their names don't fit Settings' narrowest window and
    /// pushed the whole page past its edge.
    private func summary(_ kind: AIConnectionKind) -> String {
        switch kind {
        case .acp: String(localized: "A coding agent you already use, such as Claude Code or Codex, with its own sign-in and tools.", comment: "Settings › AI: description of the Coding Agent connection")
        case .byok: String(localized: "OpenAI, Anthropic or a compatible service, with your own key and billing.", comment: "Settings › AI: description of the Your API Key connection")
        case .local: String(localized: "A model server already running on this Mac, such as Ollama.", comment: "Settings › AI: description of the Local Models connection")
        case .apple: String(localized: "Apple’s on-device model. The conversation stays on this Mac.", comment: "Settings › AI: description of the Apple Intelligence connection")
        }
    }

    /// Its button acts on the conversation AI Chat shows: it opens that conversation while it runs
    /// and connects it once it has ended.
    @ViewBuilder private var conversationRow: some View {
        if conversations.current.active {
            LabeledContent(conversationTitle) {
                Button("Open Current Conversation") { openConversation(config) }
            }
        } else {
            LabeledContent(conversationTitle) {
                Button(config.connection == .acp ? String(localized: "Connect Agent", comment: "Settings › AI button that starts a coding-agent conversation") : String(localized: "Open AI Chat")) {
                    if persist() { openConversation(config) }
                }.disabled(!config.isConfigured || !loaded || (config.connection == .apple && !appleAvailability.isReady))
                    .background(ControlAnchor("settings.connect"))
            }
        }
    }
    /// With several conversations running, the row counts them instead of naming one.
    private var conversationTitle: String {
        let running = conversations.live.count
        if running > 1 { return String(localized: "\(running) conversations running", comment: "AI Settings row title when several AI Chat conversations are open") }
        if conversations.current.active { return String(localized: "Current conversation: \(conversations.current.providerTitle)", comment: "AI Settings row title; the value is the provider name") }
        return config.isConfigured ? String(localized: "Ready", comment: "AI Settings row title when a conversation can be connected") : String(localized: "Finish the settings above to connect")
    }

    /// Apple's model has nothing to configure. What matters is whether it can run here at all, and
    /// the reason is shown rather than leaving a disabled button unexplained.
    private var appleControls: some View {
        Section {
            if let reason = appleAvailability.reason {
                Label(reason, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
            } else {
                Label("Available on this Mac.", systemImage: "checkmark.circle")
            }
        } header: {
            Text("Apple Intelligence")
        } footer: {
            SettingsFooter(String(localized: "Runs Apple's on-device model. No API key, no network request and no helper process; the conversation stays on this Mac."))
        }
    }

    /// What is installed, so choosing a provider is not a guess. Ready means the files are present;
    /// whether the provider is signed in is only known once a conversation starts.
    private var detectedAgents: some View {
        Section {
            if let message = agentDetection.message { Text(message).foregroundStyle(.secondary) }
            else if agentDetection.agents.isEmpty { Text(agentDetection.checking ? "Checking…" : "No results yet.").foregroundStyle(.secondary) }
            ForEach(agentDetection.agents) { agent in
                LabeledContent {
                    if agent.provider == config.provider {
                        Text("Selected").foregroundStyle(.secondary)
                    } else if agent.state == .ready {
                        Button("Use") { config.provider = agent.provider; persist() }
                            .disabled(!loaded)
                            .background(ControlAnchor("settings.use-agent-" + agent.provider))
                    }
                } label: {
                    Label {
                        Text(agent.title)
                        Text(agent.detail)
                    } icon: {
                        Image(systemName: agent.symbol)
                            .foregroundStyle(agent.state == .ready ? Color.green : agent.state == .notInstalled ? Color.secondary : Color.orange)
                    }
                }
            }
        } header: {
            HStack {
                Text("Agents on This Mac").settingAnchor(.agentsOnThisMac)
                Spacer()
                if agentDetection.checking { ProgressView().controlSize(.small) }
                Button("Check Again") { agentDetection.detect() }.controlSize(.small).font(.callout).disabled(agentDetection.checking)
            }
        } footer: {
            SettingsFooter(String(localized: "Ready means installed; your first conversation confirms you’re signed in. Claude Code and Codex also need Volant’s ACP adapters and Node.js 22 or newer.",
                                  comment: "Settings › AI › Agents on This Mac footer"), learnMore: VolantDocs.agents)
        }
    }

    private var acpControls: some View {
        Section {
            LabeledContent("Provider") {
                Picker("Provider", selection: $config.provider) {
                    Text("Choose a provider…").tag("")
                    ForEach(ACPProvider.allCases) { Text($0.title).tag($0.rawValue) }
                }.labelsHidden().fixedSize()
            }.disabled(!loaded).onChange(of: config.provider) { _, _ in persist() }
            LabeledContent("Working folder") {
                Text(config.project.isEmpty ? String(localized: "General chat", comment: "AI Settings working folder value when no folder is chosen") : (config.project as NSString).lastPathComponent)
                    .lineLimit(1).help(config.project).foregroundStyle(.secondary)
                if !config.project.isEmpty { Button("Clear") { config.project = ""; persist() }.help("Use General Chat") }
                Button("Choose Folder…") { chooseProject { url in if let url { config.project = url.path; persist() } } }.disabled(!loaded)
                    .background(ControlAnchor("settings.choose-folder"))
            }
            .settingAnchor(.workingFolder)
        } header: {
            Text("Coding Agent", comment: "Settings › AI section header for the coding agent (ACP) connection")
        } footer: {
            SettingsFooter(acpFooter)
        }
    }
    /// Claude Code and Codex can run under an account folder; the other providers have no setting.
    @ViewBuilder private var accountControls: some View {
        if let provider = ACPProvider(rawValue: config.provider), ACPAccountProfile.environmentKey(for: provider) != nil {
            ACPAccountsSection(config: $config, provider: provider, enabled: loaded, chooseFolder: chooseAccountFolder,
                               save: { _ = persist() }, refuse: { report($0, failure: true) })
        }
    }
    private var acpFooter: String {
        let accounts = ACPProvider(rawValue: config.provider).flatMap(ACPAccountProfile.environmentKey(for:)) != nil
        return accounts
            ? String(localized: "Uses your agent’s existing CLI login, or the account chosen below; sign in with that provider first. A working folder is optional and is not a sandbox: your agent’s permissions still control tool access.")
            : String(localized: "Uses your agent’s existing CLI login; sign in with that provider first. A working folder is optional and is not a sandbox: your agent’s permissions still control tool access.")
    }
    private var httpBinding: Binding<AIHTTPConfiguration> {
        Binding(get: { config.http }, set: { if config.connection == .local { config.localAPI = $0 } else { config.api = $0 } })
    }
    @ViewBuilder private var apiControls: some View {
        if config.connection == .local { localServers }
        Section {
            if config.connection == .byok {
                LabeledContent("Provider") {
                    Picker("Provider", selection: $config.api.provider) {
                        ForEach(AIAPIProvider.allCases) { Text($0.title).tag($0) }
                    }.labelsHidden().fixedSize()
                }.onChange(of: config.api.provider) { _, provider in
                    config.api.endpoint = provider.endpoint; config.api.model = ""; keyDraft = ""; discovery.cancel(); persist()
                }
            }
            if config.http.provider == .compatible {
                LabeledContent("API base URL") {
                    TextField("API base URL", text: httpBinding.endpoint, prompt: Text("https://")).labelsHidden().frame(maxWidth: 280)
                        .onSubmit { discovery.cancel(); keyDraft = ""; persist() }
                }
            }
            LabeledContent("Model ID") {
                TextField("Model ID", text: httpBinding.model, prompt: Text("Model name")).labelsHidden().frame(maxWidth: 280).onSubmit { persist() }
            }
            .settingAnchor(.modelID)
            if !discovery.models.isEmpty {
                LabeledContent("Available models") {
                    Picker("Available models", selection: httpBinding.model) {
                        Text("Choose a model…").tag("")
                        if !config.http.model.isEmpty && !discovery.models.contains(config.http.model) { Text(config.http.model).tag(config.http.model) }
                        ForEach(discovery.models, id: \.self) { Text($0).tag($0) }
                    }.labelsHidden().fixedSize()
                }.onChange(of: config.http.model) { _, _ in persist() }
            }
            LabeledContent(config.connection == .local ? "API key (optional)" : "API key") {
                SecureField(config.connection == .local ? "API key (optional)" : "API key", text: $keyDraft, prompt: Text("Paste a key to save it"))
                    .labelsHidden().frame(maxWidth: 280)
            }
            LabeledContent {
                Button("Save Key") { saveKey() }.disabled(keyDraft.isEmpty || !loaded)
                Button("Remove Key") { removeKey() }.disabled(!loaded)
                Button("Test Connection") { testConnection() }.disabled(discovery.loading || !loaded)
            } label: {
                HStack(spacing: 6) {
                    if discovery.loading { ProgressView().controlSize(.small) }
                    if let message = discovery.message { Text(message).foregroundStyle(.secondary) }
                }
            }
        } header: {
            Text(config.connection == .byok ? "Bring Your Own Key" : "Model")
        } footer: {
            SettingsFooter(config.connection == .byok
                 ? String(localized: "Uses your API account and its billing. Keys stay in macOS Keychain and are excluded from configuration backups. Text chat only: no filesystem, terminal or other agent tools.")
                 : String(localized: "Text chat only: no filesystem, terminal or other agent tools."))
        }
        .disabled(!loaded)
    }
    private var localServers: some View {
        Section {
            if discovery.servers.isEmpty { Text("No servers found yet.").foregroundStyle(.secondary) }
            ForEach(discovery.servers) { server in
                LabeledContent {
                    if !server.models.isEmpty {
                        Button("Use") {
                            config.localAPI = server.configuration; config.localAPI.model = server.models[0]
                            discovery.select(server); keyDraft = ""; persist()
                        }.background(ControlAnchor("settings.use-server"))
                    }
                } label: {
                    Text(server.name)
                    Text(server.message)
                }
            }
        } header: {
            HStack {
                Text("Local Model Servers")
                Spacer()
                Button("Scan Again") { discovery.discover() }.controlSize(.small).font(.callout)
            }
        } footer: {
            SettingsFooter(String(localized: "Connects to a model server already running on this Mac. Detection lists available models; it does not load or download them."))
        }
    }
    private func saveKey() {
        do {
            try config.http.validate(requireModel: false)
            guard persist() else { return }
            try credentials.write(config.http.credentialID, keyDraft)
            keyDraft = ""; report(String(localized: "API key saved in Keychain"), failure: false)
        } catch { report((error as? LocalizedError)?.errorDescription ?? String(localized: "Couldn’t save the API key."), failure: true) }
    }
    private func removeKey() {
        do { guard persist() else { return }; try credentials.write(config.http.credentialID, nil); keyDraft = ""; report(String(localized: "API key removed"), failure: false) }
        catch { report(String(localized: "Couldn’t remove the API key from Keychain."), failure: true) }
    }
    private func testConnection() {
        do {
            guard keyDraft.isEmpty else { report(String(localized: "Save your key before testing the connection."), failure: true); return }
            guard persist() else { return }
            discovery.refresh(config.http, key: try credentials.read(config.http.credentialID) ?? "")
        } catch { report(String(localized: "Couldn’t read the API key from Keychain."), failure: true) }
    }
    @discardableResult private func persist() -> Bool {
        guard loaded else { return false }
        do {
            guard try AIConfiguration.load(at: configURL) == saved else {
                report(String(localized: "AI settings changed elsewhere. Reopen this section before editing again."), failure: true); return false
            }
            if config == saved { return true }
            try config.save(at: configURL, expected: saved); saved = config; onChange()
            report(String(localized: "Settings saved"), failure: false); return true
        } catch { report(String(localized: "Couldn’t save AI settings. Your edits remain here; try again."), failure: true); return false }
    }
    private func report(_ text: String, failure: Bool) { feedback = text; failed = failure }
}
