import SwiftUI
import VolantCore

/// Installed extensions, with updates from the signed catalog applied here; Browse opens the catalog in
/// its own sheet for finding new ones. Reloads whenever a window becomes key as well as on appear, so
/// enabling an extension or allowing hosts from the launcher shows here when Settings comes back, even if
/// this pane never left the screen. The catalog is fetched only when the owner chooses Check for Updates
/// or Browse; fixtures pass `catalog` to start loaded.
struct ExtensionSettingsView: View {
    let configURL: URL
    let onChange: () -> Void
    var roots: [URL]?
    var directory: URL?
    var dataDirectory: URL?
    var catalogClient: ExtensionCatalogClient
    @State private var installed: [InstalledExtension] = []
    @State private var problems: [String] = []
    @State private var error: String?
    @State private var communityAllowed = false
    @State private var approvedHosts: [String] = []
    @State private var confirmingHosts: InstalledExtension?
    @State private var editingServer: ExtensionServerEditor.Target?
    @State private var confirmingUninstall: InstalledExtension?
    @State private var confirmingClear: InstalledExtension?
    @State private var showingDetail: InstalledExtension?
    @State private var catalog: ExtensionCatalog?
    @State private var catalogLoading = false
    @State private var catalogError: String?
    @State private var installing: String?
    @State private var updatingAll = false
    @State private var notices: [String] = []
    /// The daily background check (`extensionUpdateChecks`), read from this view's config file.
    @State private var dailyChecks = false
    @State private var browsing = false
    @State private var showingActivity = false
    private let secretStore: ExtensionSecretStore
    init(configURL: URL, onChange: @escaping () -> Void, roots: [URL]? = nil, directory: URL? = nil, dataDirectory: URL? = nil,
         catalogClient: ExtensionCatalogClient = .live, catalog: ExtensionCatalog? = nil, secretStore: ExtensionSecretStore = .keychain) {
        self.configURL = configURL; self.onChange = onChange; self.roots = roots; self.directory = directory; self.dataDirectory = dataDirectory
        self.catalogClient = catalogClient; self.secretStore = secretStore
        _catalog = State(initialValue: catalog)
    }
    private var manager: ExtensionManager {
        let manager = ExtensionManager(configURL: configURL, roots: roots, directory: directory, dataDirectory: dataDirectory)
        manager.secretStore = secretStore
        return manager
    }
    private func reload() {
        let manager = manager; manager.reload()
        installed = manager.extensions; problems = manager.loadErrors; communityAllowed = manager.communityAllowed
        approvedHosts = ExtensionHostApprovals.approved(at: configURL).sorted()
    }
    private func setEnabled(_ ext: InstalledExtension, _ enabled: Bool) {
        do { try manager.setEnabled(ext, enabled); reload(); onChange() }
        catch { self.error = error.localizedDescription; reload() }
    }
    /// Fetches the signed catalog and turns off any installed extension it revokes.
    private func loadCatalog() {
        catalogLoading = true; catalogError = nil; notices = []
        catalogClient.load { result in
            catalogLoading = false
            switch result {
            case .success(let loaded):
                let withdrawn = manager.applyRevocations(from: loaded)
                catalog = loaded
                ExtensionCatalogIcons.shared.fetch(loaded.installable, using: catalogClient)
                notices = withdrawn.map { String(localized: "Turned off \($0.name): it was withdrawn from the catalog.", comment: "Settings → Extensions notice; the value is the extension name") }
                reload(); if !withdrawn.isEmpty { onChange() }
            case .failure(let failure): catalogError = failure.localizedDescription
            }
        }
    }
    private func checkForUpdates() { reload(); onChange(); loadCatalog() }
    /// Downloads and installs one listing, then reports a failure message, or nil on success. An update
    /// that asks for new access leaves the extension off, and says so.
    private func install(_ listing: ExtensionCatalog.Listing, from catalog: ExtensionCatalog, completion: @escaping (String?) -> Void = { _ in }) {
        installing = listing.id
        let wasEnabled = installed.first { $0.id == listing.id }?.enabled == true
        catalogClient.download(listing) { result in
            installing = nil
            do {
                let manager = manager
                guard manager.communityAllowed else { throw ExtensionManager.ExtensionError.communityDisabled }
                let files = try result.get()
                let updated = try manager.install(listing, manifest: files.manifest, module: files.module, icon: files.icon, from: catalog)
                if wasEnabled && !updated.enabled { notices.append(String(localized: "\(updated.name) \(updated.manifest.version) asks for new access, so it is off. Turn it on to review it.", comment: "Settings → Extensions notice; the values are the extension name and version")) }
                reload(); onChange(); completion(nil)
            } catch { reload(); completion(error.localizedDescription) }
        }
    }
    private func update(_ listing: ExtensionCatalog.Listing) {
        guard let catalog else { return }
        notices = []
        install(listing, from: catalog) { failure in if let failure { error = failure } }
    }
    /// Installs every available update one at a time, then shows any failures together.
    private func updateAll() {
        guard let catalog else { return }
        var queue = updates.map(\.listing)
        var failures: [String] = []
        updatingAll = true; notices = []
        func next() {
            guard !queue.isEmpty else {
                updatingAll = false
                if !failures.isEmpty { error = failures.joined(separator: "\n") }
                return
            }
            install(queue.removeFirst(), from: catalog) { failure in
                if let failure { failures.append(failure) }
                next()
            }
        }
        next()
    }
    /// Installed community extensions with a newer version in the loaded catalog.
    private var updates: [(ext: InstalledExtension, listing: ExtensionCatalog.Listing)] {
        guard let catalog else { return [] }
        return installed.compactMap { ext in
            guard let listing = catalog.installable.first(where: { $0.id == ext.id }),
                  case .update = ExtensionManager.catalogStatus(listing, installed: installed) else { return nil }
            return (ext, listing)
        }
    }
    /// Server addresses the owner gave installed extensions, one entry per extension and server, with
    /// the local address and its home networks when there is one.
    private var serverAddresses: [(ext: InstalledExtension, server: ExtensionServer, address: String?, local: ExtensionLocalServer?)] {
        installed.flatMap { ext in
            let addresses = ExtensionServerAddresses.addresses(for: ext.id, at: configURL)
            let local = ExtensionLocalServers.servers(for: ext.id, at: configURL)
            return ext.manifest.declaredServers.compactMap { server in
                let home = server.allowsLocal ? local[server.id] : nil
                return addresses[server.id] == nil && home == nil ? nil : (ext, server, addresses[server.id], home)
            }
        }
    }
    private func users(of host: String) -> [String] {
        installed.filter { $0.manifest.declaredHosts.contains(host) }.map(\.name)
    }
    var body: some View {
        Form {
            if communityAllowed {
                Section {
                    LabeledContent {
                        Button("Turn Off") { setCommunityAllowed(false) }
                            .accessibilityIdentifier("community-extensions-turn-off")
                    } label: {
                        Text("Community extensions are on")
                        Text("Turn off to stop every community extension at once. Your choices are kept for when you turn them back on.")
                    }
                }
            } else {
                communityIntro
            }
            if communityAllowed { updatesSection }
            Section {
                if visibleExtensions.isEmpty { Text("No extensions installed.").foregroundStyle(.secondary) }
                ForEach(visibleExtensions) { ext in extensionRow(ext) }
                ForEach(problems, id: \.self) { Text($0).foregroundStyle(.secondary) }
            } header: {
                HStack {
                    Text(communityAllowed ? "Installed" : "Built In")
                    Spacer()
                    Button("Activity…") { showingActivity = true }.controlSize(.small).font(.callout)
                        .accessibilityIdentifier("extension-activity")
                    if communityAllowed {
                        Button("Open Folder") { NSWorkspace.shared.open(ExtensionManager.directory) }.controlSize(.small).font(.callout)
                        Button("Browse Extensions…") { browsing = true }.controlSize(.small).font(.callout)
                            .accessibilityIdentifier("extension-browse")
                    }
                }
            } footer: {
                SettingsFooter(String(localized: "Extensions start off and run only when you invoke them. An update keeps an extension on unless it asks for new access; other changed code needs enabling again. Turned-off extensions stay out of search; type ext and a name to find one. Uninstalling moves an extension to the Trash with its data and unused host access. Try Hello World: turn it on, then type hello Andrew", comment: "Footer in Settings → Extensions; ext and hello are typed launcher commands and stay in English"))
            }
            if communityAllowed || !approvedHosts.isEmpty || !serverAddresses.isEmpty { networkAccessSection }
            if communityAllowed || !locationSharing.isEmpty { locationSection }
        }
        .formStyle(.settings)
        .onAppear(perform: reload)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in reload() }
        .sheet(isPresented: $browsing) {
            ExtensionBrowseView(catalog: catalog, loading: catalogLoading, error: catalogError, installing: installing, installed: installed,
                                communityAllowed: communityAllowed, load: loadCatalog,
                                install: { listing in
                                    guard let catalog else { return }
                                    install(listing, from: catalog) { failure in if let failure { error = failure } }
                                },
                                done: { browsing = false })
        }
        .sheet(isPresented: $showingActivity) {
            ExtensionActivityView(extensions: installed, turnOff: { setEnabled($0, false) }, done: { showingActivity = false })
        }
        .sheet(item: $showingDetail) { ext in
            ExtensionDetailView(ext: ext, manager: manager, changed: { reload(); onChange() },
                                clearData: { showingDetail = nil; Task { @MainActor in confirmingClear = ext } },
                                uninstall: { showingDetail = nil; Task { @MainActor in confirmingUninstall = ext } },
                                done: { showingDetail = nil; reload() })
        }
        .sheet(item: $editingServer) { target in
            ExtensionServerEditor(target: target, configURL: configURL) { editingServer = nil; reload(); onChange() }
        }
        .sheet(item: $confirmingHosts) { ext in
            VStack(alignment: .leading, spacing: 16) {
                Text("Enable \(ext.name)?").font(.title2.bold())
                ExtensionHostList(hosts: ExtensionHostApprovals.missing(ext.manifest, at: configURL))
                HStack {
                    Spacer()
                    Button("Cancel") { confirmingHosts = nil }.keyboardShortcut(.cancelAction)
                    Button("Allow and Enable") { confirmingHosts = nil; setEnabled(ext, true) }.keyboardShortcut(.defaultAction)
                }
            }.padding(24).frame(width: 420).background(Color(nsColor: .windowBackgroundColor))
        }
        .alert("Uninstall \(confirmingUninstall?.name ?? "extension")?", isPresented: Binding(get: { confirmingUninstall != nil }, set: { if !$0 { confirmingUninstall = nil } })) {
            Button("Cancel", role: .cancel) { confirmingUninstall = nil }
            Button("Uninstall", role: .destructive) {
                guard let ext = confirmingUninstall else { return }
                confirmingUninstall = nil
                do { try manager.uninstall(ext); reload(); onChange() }
                catch { self.error = error.localizedDescription; reload() }
            }
        } message: {
            Text("Volant moves it to the Trash and removes host access that no other extension needs.")
        }
        .alert("Clear data for \(confirmingClear?.name ?? "extension")?", isPresented: Binding(get: { confirmingClear != nil }, set: { if !$0 { confirmingClear = nil } })) {
            Button("Cancel", role: .cancel) { confirmingClear = nil }
            Button("Clear Data", role: .destructive) {
                guard let ext = confirmingClear else { return }
                confirmingClear = nil
                do { try manager.clearStoredData(ext); reload() }
                catch { self.error = error.localizedDescription; reload() }
            }
        } message: {
            Text("Volant forgets what this extension saved on this Mac, such as pinned or hidden items. The extension stays installed and keeps its permissions.")
        }
        .alert("Couldn’t change extension", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    /// One installed extension: icon, name and details beside its switch, with its management buttons
    /// on a line of their own so the details keep their width at Settings' minimum size.
    private func extensionRow(_ ext: InstalledExtension) -> some View {
        let manager = manager
        let update = updates.first { $0.ext.id == ext.id }?.listing
        let hasSettings = !ext.manifest.declaredPreferences.isEmpty || !ext.manifest.declaredSecrets.isEmpty || !ext.manifest.declaredServers.isEmpty ||
            !ext.manifest.declaredWidgets.isEmpty || ext.manifest.usesStorage || ext.manifest.usesNetwork
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Group {
                    if let icon = ExtensionIcon.image(for: ext) {
                        Image(nsImage: icon).resizable().clipShape(RoundedRectangle(cornerRadius: 5))
                    } else {
                        Image(systemName: "puzzlepiece.extension").font(.system(size: 16)).foregroundStyle(.secondary)
                    }
                }.frame(width: 24, height: 24).accessibilityHidden(true)
                Toggle(isOn: Binding(get: { ext.enabled }, set: { enabled in
                    if enabled && !ExtensionHostApprovals.missing(ext.manifest, at: configURL).isEmpty { confirmingHosts = ext }
                    else { setEnabled(ext, enabled) }
                })) {
                    Text(ext.name)
                    Text(rowDetails(ext))
                }.disabled(ext.communityBlocked || (ext.revocation != nil && !ext.enabled)).accessibilityIdentifier("extension-toggle-" + ext.id)
            }
            if let revocation = ext.revocation {
                Label(revocation.reason.map { String(localized: "Withdrawn from the catalog: \($0)", comment: "Settings → Extensions row warning; the value is the catalog's reason") }
                      ?? String(localized: "Withdrawn from the catalog. Update or uninstall it.", comment: "Settings → Extensions row warning"),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 34).accessibilityIdentifier("extension-revoked-" + ext.id)
            }
            if hasSettings || ext.isCommunity || update != nil {
                HStack(spacing: 8) {
                    if let update {
                        if installing == update.id {
                            ProgressView().controlSize(.small)
                        } else {
                            Button("Update to \(update.version)") { self.update(update) }.controlSize(.small)
                                .disabled(installing != nil || updatingAll || ext.communityBlocked)
                                .accessibilityIdentifier("extension-update-" + ext.id)
                        }
                    }
                    if hasSettings {
                        Button(String(localized: "Settings…", comment: "Button opening one extension's settings page")) { showingDetail = ext }
                            .controlSize(.small).accessibilityIdentifier("extension-settings-" + ext.id)
                    }
                    if ext.isCommunity {
                        Button("Uninstall…") { confirmingUninstall = ext }.controlSize(.small)
                            .accessibilityIdentifier("extension-uninstall-" + ext.id)
                    }
                }
                .padding(.leading, 34)
            }
        }
    }

    /// The details under an extension's name: where it came from, its version, its access and whether
    /// it still needs host approval, separated by middle dots.
    private func rowDetails(_ ext: InstalledExtension) -> String {
        let origin = ext.isCommunity
            ? (ext.communityBlocked ? String(localized: "Community · Blocked by master switch", comment: "Settings → Extensions row detail")
                : String(localized: "Community", comment: "Settings → Extensions row detail: a community extension"))
            : String(localized: "Bundled with Volant", comment: "Settings → Extensions row detail")
        var parts = [origin]
        if ext.catalogOrigin != nil { parts.append(String(localized: "From catalog", comment: "Settings → Extensions row detail")) }
        parts.append(String(localized: "Version \(ext.manifest.version)", comment: "Settings → Extensions row detail; the value is a version number"))
        parts.append(ext.accessDescription)
        if ext.enabled && !ExtensionHostApprovals.missing(ext.manifest, at: configURL).isEmpty {
            parts.append(String(localized: "Asks for host access on next use", comment: "Settings → Extensions row detail"))
        }
        return parts.joined(separator: " · ")
    }

    /// Community rows show only while the master switch is on; built-in extensions always show.
    private var visibleExtensions: [InstalledExtension] { communityAllowed ? installed : installed.filter { !$0.isCommunity } }
    private var locationSharing: [InstalledExtension] { let manager = manager; return installed.filter { manager.locationApproved($0) } }
    private var blockedCommunityCount: Int { installed.filter(\.isCommunity).count }

    private func setCommunityAllowed(_ allowed: Bool) {
        do { try manager.setCommunityAllowed(allowed, expected: communityAllowed); reload(); onChange() }
        catch { self.error = error.localizedDescription; reload() }
    }

    /// What Volant does to keep community extensions safe, and the one way to turn them on. Shown
    /// while they are off, in place of the catalog and community rows.
    @ViewBuilder private var communityIntro: some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                Text("Community extensions run code written by other people. Here is how Volant keeps them in check:")
                    .fixedSize(horizontal: false, vertical: true)
                Grid(alignment: .topLeading, horizontalSpacing: 20, verticalSpacing: 14) {
                    GridRow {
                        CommunityPoint(symbol: "shield.lefthalf.filled", title: String(localized: "Sandboxed", comment: "Community extensions safety point title"),
                                       text: String(localized: "Each runs as WebAssembly in a separate sandboxed helper, with no access to your files or the network."))
                        CommunityPoint(symbol: "checkmark.seal", title: String(localized: "Reviewed and signed", comment: "Community extensions safety point title"),
                                       text: String(localized: "Catalog extensions are reviewed for Volant, and every download is checked against the signed catalog."))
                    }
                    GridRow {
                        CommunityPoint(symbol: "hand.raised", title: String(localized: "You approve access", comment: "Community extensions safety point title"),
                                       text: String(localized: "Volant fetches only from sites you allow for each extension. Location needs its own approval."))
                        CommunityPoint(symbol: "chevron.left.forwardslash.chevron.right", title: String(localized: "Source you can read", comment: "Community extensions safety point title"),
                                       text: String(localized: "Every catalog listing links to the exact source it was built from."))
                    }
                }
            }
            .padding(.vertical, 4)
            LabeledContent {
                Button("Turn On") { setCommunityAllowed(true) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("community-extensions-turn-on")
            } label: {
                Text("Allow community extensions")
                Text(blockedCommunityCount == 0
                     ? String(localized: "You choose which ones to install and turn on.", comment: "Settings → Extensions, Allow community extensions detail")
                     : String(localized: "Your \(blockedCommunityCount) installed community extensions come back as you left them.", comment: "Settings → Extensions, Allow community extensions detail; the value is a count"))
            }
        } footer: {
            Link("Learn more about extension security", destination: URL(string: "https://usevolant.com/docs/privacy-and-security")!)
                .font(.callout)
        }
    }

    /// Whether installed catalog extensions are current: check the signed catalog, then update one or all.
    @ViewBuilder private var updatesSection: some View {
        Section {
            LabeledContent {
                if catalogLoading || updatingAll {
                    ProgressView().controlSize(.small)
                } else if !updates.isEmpty {
                    Button("Update All") { updateAll() }.buttonStyle(.borderedProminent)
                        .disabled(installing != nil).accessibilityIdentifier("extension-update-all")
                } else {
                    Button("Check for Updates") { checkForUpdates() }
                        .disabled(installing != nil).accessibilityIdentifier("extension-refresh")
                }
            } label: {
                Text(updatesTitle)
                Text(updatesDetail)
            }
            ForEach(notices, id: \.self) { Text($0).font(.callout).foregroundStyle(.secondary) }
            Toggle(isOn: Binding(get: { dailyChecks }, set: setDailyChecks)) {
                Text("Check for updates daily")
                Text("Volant checks the signed catalog once a day and lists updates at the top of the launcher. Nothing is installed until you choose Update.")
            }
            .accessibilityIdentifier("extension-daily-checks")
        }
        .onAppear { dailyChecks = Self.dailyChecks(at: configURL) }
    }

    private static func dailyChecks(at url: URL) -> Bool {
        guard let object = (try? Data(contentsOf: url)).flatMap({ try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) else { return false }
        return object["extensionUpdateChecks"] as? Bool ?? false
    }

    private func setDailyChecks(_ on: Bool) {
        do { try Preferences.updateBoolean("extensionUpdateChecks", value: on, at: configURL); dailyChecks = on; onChange() }
        catch { self.error = error.localizedDescription }
    }

    private var updatesTitle: String {
        if updatingAll { return String(localized: "Updating extensions…", comment: "Settings → Extensions updates status") }
        if catalogLoading { return String(localized: "Checking the catalog…", comment: "Settings → Extensions updates status") }
        if catalogError != nil { return String(localized: "Couldn’t check for updates", comment: "Settings → Extensions updates status") }
        guard catalog != nil else { return String(localized: "Updates", comment: "Settings → Extensions updates row title before checking") }
        let count = updates.count
        if count > 0 { return String(localized: "\(count) updates available", comment: "Settings → Extensions updates status; the value is a count") }
        let withdrawn = installed.filter { $0.revocation != nil }.count
        return withdrawn == 0 ? String(localized: "Your extensions are up to date", comment: "Settings → Extensions updates status")
            : String(localized: "\(withdrawn) extensions were withdrawn", comment: "Settings → Extensions updates status; the value is a count")
    }

    private var updatesDetail: String {
        if let catalogError, !catalogLoading { return catalogError }
        guard catalog != nil else {
            return dailyChecks ? String(localized: "Volant checks the signed catalog once a day, and whenever you ask.", comment: "Settings → Extensions updates detail")
                : String(localized: "Volant checks the signed catalog only when you ask.", comment: "Settings → Extensions updates detail")
        }
        let names = updates.map { "\($0.ext.name) \($0.listing.version)" }
        if !names.isEmpty { return names.joined(separator: ", ") }
        return installed.contains { $0.revocation != nil } ? String(localized: "Uninstall below, or update when a fixed version is listed.", comment: "Settings → Extensions updates detail")
            : String(localized: "Checked the signed catalog.", comment: "Settings → Extensions updates detail")
    }

    @ViewBuilder private var networkAccessSection: some View {
            Section {
                let servers = serverAddresses
                if approvedHosts.isEmpty && servers.isEmpty { Text("No hosts allowed.").foregroundStyle(.secondary) }
                ForEach(servers, id: \.ext.id) { entry in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.address ?? String(localized: "No remote address", comment: "Settings → Extensions server row when only a local address is set"))
                                .font(.body.monospaced())
                            if let local = entry.local {
                                Text(String(localized: "At home: \(local.address, format: .verbatim) on \(local.networks.joined(separator: ", "), format: .verbatim)", comment: "Settings → Extensions server local address detail; the values are the local address and the home Wi-Fi network names"))
                                    .font(.callout.monospaced()).foregroundStyle(.secondary)
                            }
                            Text(String(localized: "Your \(entry.server.title), only for \(entry.ext.name)", comment: "Settings → Extensions server address detail; the values are the server's title and the extension's name"))
                                .font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Edit…") { editingServer = ExtensionServerEditor.Target(ext: entry.ext, server: entry.server) }
                            .controlSize(.small).accessibilityIdentifier("extension-server-edit-\(entry.ext.id)-\(entry.server.id)")
                        Button("Remove") {
                            do {
                                var addresses = ExtensionServerAddresses.addresses(for: entry.ext.id, at: configURL)
                                let expected = addresses
                                addresses[entry.server.id] = nil
                                try ExtensionServerAddresses.save(addresses, for: entry.ext.id, expected: expected, at: configURL)
                                var local = ExtensionLocalServers.servers(for: entry.ext.id, at: configURL)
                                let expectedLocal = local
                                local[entry.server.id] = nil
                                try ExtensionLocalServers.save(local, for: entry.ext.id, expected: expectedLocal, at: configURL)
                                reload(); onChange()
                            } catch { self.error = error.localizedDescription }
                        }.controlSize(.small).accessibilityIdentifier("extension-server-remove-\(entry.ext.id)-\(entry.server.id)")
                    }
                }
                ForEach(approvedHosts, id: \.self) { host in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(host).font(.body.monospaced())
                            let names = users(of: host)
                            Text(names.isEmpty ? String(localized: "Not used by any installed extension", comment: "Settings → Extensions network host detail")
                                 : String(localized: "Used by \(names.joined(separator: ", "))", comment: "Settings → Extensions network host detail; the value lists extension names"))
                                .font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Remove") {
                            do { try ExtensionHostApprovals.remove(host, at: configURL); reload(); onChange() }
                            catch { self.error = error.localizedDescription }
                        }.controlSize(.small).accessibilityIdentifier("extension-host-remove-" + host)
                    }
                }
            } header: {
                Text("Network Access")
            } footer: {
                SettingsFooter(String(localized: "Volant fetches from these hosts for network extensions, which have no network access themselves. Removing a host stops every extension that uses it until you allow it again.", comment: "Footer in Settings → Extensions"))
            }
    }

    @ViewBuilder private var locationSection: some View {
            Section {
                let sharing = locationSharing
                if sharing.isEmpty { Text("No extensions use your location.").foregroundStyle(.secondary) }
                ForEach(sharing) { ext in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ext.name)
                            Text(String(localized: "Approximate location, about 11 km, shared with \(ext.manifest.declaredHosts.joined(separator: ", "))", comment: "Settings → Extensions location detail; the value lists web hosts"))
                                .font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Stop Sharing") {
                            do { try manager.stopSharingLocation(ext); reload(); onChange() }
                            catch { self.error = error.localizedDescription }
                        }.controlSize(.small).accessibilityIdentifier("extension-stop-location-" + ext.id)
                    }
                }
            } header: {
                Text("Location")
            } footer: {
                SettingsFooter(String(localized: "Each extension here was allowed your location separately. Volant asks macOS for it only when the extension runs, rounds it to about 11 km, and never saves it. Stopping makes the extension ask again on its next run.", comment: "Footer in Settings → Extensions"))
            }
    }
}

struct ExtensionPermissionRequest: Identifiable {
    let id = UUID()
    let extensionItem: InstalledExtension
    let input: String
    var hosts: [String] = []
    /// Declared tokens not saved yet; the prompt asks for each before it can run.
    var secrets: [ExtensionSecret] = []
    /// Declared servers without the owner's address yet; the prompt asks for each before it can run.
    var servers: [ExtensionServer] = []
    /// The extension asks for the owner's location and has not been allowed it; Allow grants it to this
    /// extension only.
    var location = false
}

/// What the owner typed in the first-run prompt: tokens and server addresses, each by its declared id.
struct ExtensionSetupValues {
    var secrets: [String: String] = [:]
    var servers: [String: String] = [:]
    /// Local addresses and their home networks, typed as one comma-separated list of Wi-Fi names.
    var localAddresses: [String: String] = [:]
    var localNetworks: [String: String] = [:]

    /// The local servers to save: those with both an address and at least one network.
    var localServers: [String: ExtensionLocalServer] {
        Dictionary(uniqueKeysWithValues: localAddresses.compactMap { id, address -> (String, ExtensionLocalServer)? in
            let names = (localNetworks[id] ?? "").split(separator: ",").map(String.init)
            return ExtensionLocalServer(address: address, networks: names).normalized.map { (id, $0) }
        })
    }

    /// Whether a server has a usable remote or local address, and no half-typed one.
    func isComplete(_ server: ExtensionServer) -> Bool {
        let remote = servers[server.id, default: ""].trimmingCharacters(in: .whitespaces)
        let localText = localAddresses[server.id, default: ""].trimmingCharacters(in: .whitespaces)
        let remoteOK = !remote.isEmpty && ExtensionOrigin.parse(remote) != nil
        let localOK = server.allowsLocal && localServers[server.id] != nil
        return (remote.isEmpty || remoteOK) && (localText.isEmpty || localOK) && (remoteOK || localOK)
    }
}

struct ExtensionPermissionView: View {
    let request: ExtensionPermissionRequest
    let enable: (ExtensionSetupValues) -> Void
    let cancel: () -> Void
    @State private var values = ExtensionSetupValues()
    private var complete: Bool {
        request.secrets.allSatisfy { ExtensionSecret.isValidValue(values.secrets[$0.id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)) } &&
            request.servers.allSatisfy(values.isComplete)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(request.extensionItem.enabled ? "Allow \(request.extensionItem.name) to go online?" : "Enable \(request.extensionItem.name)?")
                .font(.title2.bold())
            if request.hosts.isEmpty {
                Text(request.extensionItem.accessDescription)
            } else {
                ExtensionHostList(hosts: request.hosts)
                if request.extensionItem.manifest.wantsClipboardWrite {
                    Label(InstalledExtension.clipboardWriteDescription, systemImage: "doc.on.clipboard")
                        .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("extension-clipboard-write-grant")
                }
                if request.extensionItem.manifest.wantsRowImages {
                    Label(InstalledExtension.rowImagesDescription, systemImage: "photo")
                        .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("extension-row-images-grant")
                }
                if request.extensionItem.manifest.wantsLocalTime {
                    Label(InstalledExtension.localTimeDescription(online: true), systemImage: "clock")
                        .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("extension-local-time-grant")
                }
            }
            if request.location {
                Label("Share your approximate location (about 11 km) with \(request.extensionItem.name) and the sites it reads. Volant asks macOS for it only when the extension runs, and never saves it.",
                      systemImage: "location").fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("extension-location-grant")
            }
            ForEach(request.servers, id: \.id) { server in
                ExtensionServerField(server: server, value: Binding(get: { values.servers[server.id, default: ""] }, set: { values.servers[server.id] = $0 }))
                if server.allowsLocal {
                    ExtensionLocalServerFields(server: server,
                                               address: Binding(get: { values.localAddresses[server.id, default: ""] }, set: { values.localAddresses[server.id] = $0 }),
                                               networks: Binding(get: { values.localNetworks[server.id, default: ""] }, set: { values.localNetworks[server.id] = $0 }))
                }
            }
            ForEach(request.secrets, id: \.id) { secret in
                ExtensionSecretField(secret: secret, servers: request.extensionItem.manifest.declaredServers,
                                     value: Binding(get: { values.secrets[secret.id, default: ""] }, set: { values.secrets[secret.id] = $0 }))
            }
            Text("This extension will run now and stay enabled. You can turn it off, or remove its hosts, in Settings → Extensions.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button(request.hosts.isEmpty && request.servers.isEmpty && !request.location ? "Enable and Run" : "Allow and Run") { enable(values) }
                    .keyboardShortcut(.defaultAction).disabled(!complete)
            }
        }.padding(24).frame(width: 390)
            .background(Color(nsColor: .windowBackgroundColor))
    }
}

/// One token field in the first-run prompt, with where the token goes and that the extension never sees it.
struct ExtensionSecretField: View {
    let secret: ExtensionSecret
    var servers: [ExtensionServer] = []
    @Binding var value: String
    /// Where the token goes: the declared host, or the title of the server whose address the owner gives.
    private var destination: String {
        if let host = secret.host { return host }
        let title = servers.first { $0.id == secret.server }?.title ?? ""
        return String(localized: "your \(title)", comment: "Where an extension token is sent, completing 'adds it only to requests to …'; the value is a server's title, such as Home Assistant address")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(secret.title).font(.headline)
            SecureField(secret.title, text: $value).textFieldStyle(.roundedBorder).labelsHidden()
                .accessibilityIdentifier("extension-secret-\(secret.id)")
            Text(secret.help.map { String(localized: "\($0) Volant keeps it in your Keychain and adds it only to requests to \(destination). The extension never sees it.", comment: "Extension token field note; the values are the extension's own help text and a web host") }
                 ?? String(localized: "Volant keeps it in your Keychain and adds it only to requests to \(destination). The extension never sees it.", comment: "Extension token field note; the value is a web host"))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A server's optional local address and the home Wi-Fi networks it is used on, with a button that fills
/// in the current network (asking for Location access the first time, since macOS hides Wi-Fi names
/// without it).
struct ExtensionLocalServerFields: View {
    let server: ExtensionServer
    @Binding var address: String
    @Binding var networks: String
    @State private var reader = HomeNetworkReader()
    @State private var readFailure: String?
    private var refused: Bool { !address.trimmingCharacters(in: .whitespaces).isEmpty && ExtensionOrigin.parseLocal(address) == nil }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("At home (optional)").font(.headline)
            TextField("Local address", text: $address, prompt: Text(verbatim: "http://homeassistant.local:8123"))
                .textFieldStyle(.roundedBorder).labelsHidden().autocorrectionDisabled()
                .accessibilityIdentifier("extension-local-server-\(server.id)")
            if refused {
                Text("Enter an address on your own network: a .local or .home.arpa name, or a private IP address such as 192.168.1.10.")
                    .font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                TextField("Home Wi-Fi networks", text: $networks, prompt: Text("Wi-Fi names, separated by commas"))
                    .textFieldStyle(.roundedBorder).labelsHidden().autocorrectionDisabled()
                    .accessibilityIdentifier("extension-local-networks-\(server.id)")
                Button("Use Current Network") { useCurrentNetwork() }
                    .accessibilityIdentifier("extension-local-current-network-\(server.id)")
            }
            if let readFailure { Text(readFailure).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            Text("Volant uses this address, which may be plain http, only while this Mac is on one of these Wi-Fi networks, and the address above everywhere else. macOS shows Wi-Fi names only to apps with Location access.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Adds the current Wi-Fi network to the list, asking for Location access the first time.
    private func useCurrentNetwork() {
        reader.read { outcome in
            switch outcome {
            case .network(let name):
                readFailure = nil
                let names = networks.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                if !names.contains(name) { networks = (names + [name]).joined(separator: ", ") }
            case .denied:
                readFailure = String(localized: "macOS hides the Wi-Fi name without Location access. Allow Volant in System Settings › Privacy & Security › Location Services, or type the name.", comment: "Shown when Use Current Network can't read the Wi-Fi name")
            case .none:
                readFailure = String(localized: "This Mac isn’t on a Wi-Fi network right now.", comment: "Shown when Use Current Network finds no Wi-Fi network")
            }
        }
    }
}

/// Edits a server's remote and local addresses: as a sheet from Settings › Extensions › Network Access,
/// or `embedded` in an extension's settings page. Saving rereads both and refuses when either changed
/// since they were last read here.
struct ExtensionServerEditor: View {
    struct Target: Identifiable {
        let ext: InstalledExtension
        let server: ExtensionServer
        var id: String { ext.id + "/" + server.id }
    }
    let target: Target
    let configURL: URL
    var embedded = false
    let done: () -> Void
    @State private var values: ExtensionSetupValues
    @State private var expectedRemote: [String: String]
    @State private var expectedLocal: [String: ExtensionLocalServer]
    @State private var failure: String?
    @State private var saved = false

    /// Reads the saved addresses once, as the ones a save must still find.
    init(target: Target, configURL: URL, embedded: Bool = false, done: @escaping () -> Void) {
        self.target = target; self.configURL = configURL; self.embedded = embedded; self.done = done
        let remote = ExtensionServerAddresses.addresses(for: target.ext.id, at: configURL)
        let local = ExtensionLocalServers.servers(for: target.ext.id, at: configURL)
        _expectedRemote = State(initialValue: remote); _expectedLocal = State(initialValue: local)
        _values = State(initialValue: Self.values(target.server, remote: remote, local: local))
    }

    private static func values(_ server: ExtensionServer, remote: [String: String], local: [String: ExtensionLocalServer]) -> ExtensionSetupValues {
        var values = ExtensionSetupValues()
        values.servers[server.id] = remote[server.id] ?? ""
        values.localAddresses[server.id] = local[server.id]?.address ?? ""
        values.localNetworks[server.id] = local[server.id]?.networks.joined(separator: ", ") ?? ""
        return values
    }

    var body: some View {
        let form = VStack(alignment: .leading, spacing: 16) {
            if !embedded { Text(target.server.title).font(.title2.bold()) }
            ExtensionServerField(server: target.server, value: Binding(get: { values.servers[target.server.id, default: ""] },
                                                                       set: { values.servers[target.server.id] = $0; saved = false }))
            if target.server.allowsLocal {
                ExtensionLocalServerFields(server: target.server,
                                           address: Binding(get: { values.localAddresses[target.server.id, default: ""] }, set: { values.localAddresses[target.server.id] = $0; saved = false }),
                                           networks: Binding(get: { values.localNetworks[target.server.id, default: ""] }, set: { values.localNetworks[target.server.id] = $0; saved = false }))
            }
            if let failure { Text(failure).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                if saved { Label("Saved", systemImage: "checkmark").foregroundStyle(.secondary) }
                Spacer()
                if !embedded { Button("Cancel", action: done).keyboardShortcut(.cancelAction) }
                Button(embedded ? String(localized: "Save Addresses", comment: "Saves a server's addresses in an extension's settings") : String(localized: "Save"), action: save)
                    .keyboardShortcut(embedded ? nil : .defaultAction).disabled(!values.isComplete(target.server))
                    .accessibilityIdentifier("extension-server-save-\(target.server.id)")
            }
        }
        if embedded {
            form
        } else {
            form.padding(24).frame(width: 440).background(Color(nsColor: .windowBackgroundColor))
        }
    }

    private func save() {
        do {
            var remote = expectedRemote
            remote[target.server.id] = values.servers[target.server.id].flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
            try ExtensionServerAddresses.save(remote, for: target.ext.id, expected: expectedRemote, at: configURL)
            if target.server.allowsLocal {
                var local = expectedLocal
                local[target.server.id] = values.localServers[target.server.id]
                try ExtensionLocalServers.save(local, for: target.ext.id, expected: expectedLocal, at: configURL)
            }
            expectedRemote = ExtensionServerAddresses.addresses(for: target.ext.id, at: configURL)
            expectedLocal = ExtensionLocalServers.servers(for: target.ext.id, at: configURL)
            failure = nil; saved = embedded
            done()
        } catch {
            failure = String(localized: "These addresses changed elsewhere. Close and open them again.", comment: "Shown when saving server addresses finds they changed since the editor opened")
        }
    }
}

/// One server address field in the first-run prompt: the owner's https address for a server the
/// extension declares, which only this extension may reach.
struct ExtensionServerField: View {
    let server: ExtensionServer
    @Binding var value: String
    private var refused: Bool { !value.trimmingCharacters(in: .whitespaces).isEmpty && ExtensionOrigin.parse(value) == nil }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(server.title).font(.headline)
            TextField(server.title, text: $value, prompt: server.placeholder.map { Text(verbatim: $0) })
                .textFieldStyle(.roundedBorder).labelsHidden().autocorrectionDisabled()
                .accessibilityIdentifier("extension-server-\(server.id)")
            if refused {
                Text("Enter an https address with a host name, such as https://home.example.com or https://home.example.com:8123.")
                    .font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            Text(server.help.map { String(localized: "\($0) Volant lets only this extension reach this address, over https.", comment: "Extension server field note; the value is the extension's own help text") }
                 ?? String(localized: "Volant lets only this extension reach this address, over https.", comment: "Extension server field note"))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The hosts an extension needs, as shown before the owner allows them.
struct ExtensionHostList: View {
    let hosts: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("To use this extension, Volant needs to allow access to the following hosts:")
                .fixedSize(horizontal: false, vertical: true)
            ForEach(hosts, id: \.self) { host in
                Label(host, systemImage: "network").font(.body.monospaced())
            }
            Text("Volant fetches pages from these hosts for the extension. The extension itself has no network access.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One point in the community extensions explanation: a symbol, a short title and a sentence.
private struct CommunityPoint: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
