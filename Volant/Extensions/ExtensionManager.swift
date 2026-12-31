import AppKit
import VolantCore

struct InstalledExtension: Identifiable, Hashable {
    let id: String
    let manifest: ExtensionManifest
    let directory: URL
    var enabled = false
    var communityBlocked = false
    /// Set when the catalog withdrew this extension's code; it stays off and cannot be enabled.
    var revocation: ExtensionCatalog.Revocation?
    var isCommunity: Bool { !ExtensionManager.isBundled(directory) }
    var name: String { manifest.name }
    /// The catalog record beside this extension, if the catalog installed it.
    var catalogOrigin: ExtensionCatalogOrigin? {
        let url = directory.appendingPathComponent(ExtensionCatalogOrigin.fileName)
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 4096,
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(ExtensionCatalogOrigin.self, from: data)
    }
    var accessDescription: String {
        Self.accessDescription(capabilities: manifest.capabilities, hosts: manifest.declaredHosts, storage: manifest.usesStorage, secrets: manifest.declaredSecrets,
                               appLinks: manifest.declaredAppLinks, location: manifest.wantsLocation, clipboard: manifest.wantsClipboard,
                               clipboardWrite: manifest.wantsClipboardWrite, rowImages: manifest.wantsRowImages, servers: manifest.declaredServers,
                               localTime: manifest.wantsLocalTime)
    }
    static func accessDescription(capabilities: [String], hosts: [String], storage: Bool = false, secrets: [ExtensionSecret] = [],
                                  appLinks: [String] = [], location: Bool = false, clipboard: Bool = false, clipboardWrite: Bool = false,
                                  rowImages: Bool = false, servers: [ExtensionServer] = [], localTime: Bool = false) -> String {
        var access: [String] = capabilities.sorted().map { $0 == "clipboard.write" ? String(localized: "Write to clipboard", comment: "Extension permission summary item, joined with commas") : String(localized: "Send diagnostic messages", comment: "Extension permission summary item, joined with commas") }
        if clipboard { access.append(String(localized: "Read your clipboard’s text when you run it", comment: "Extension permission summary item, joined with commas")) }
        if clipboardWrite { access.append(Self.clipboardWriteDescription) }
        if rowImages { access.append(Self.rowImagesDescription) }
        if !hosts.isEmpty { access.append(String(localized: "Read \(hosts.joined(separator: ", "))", comment: "Extension permission summary item; the value lists the web hosts it reads")) }
        access += servers.map { String(localized: "Reach your \($0.title)", comment: "Extension permission summary item; the value names a server the owner gives the address of, such as Home Assistant address") }
        if storage { access.append(String(localized: "Remember settings and lists on this Mac", comment: "Extension permission summary item, joined with commas")) }
        access += secrets.map { String(localized: "Uses your \($0.title)", comment: "Extension permission summary item; the value names an access token, such as GitHub token") }
        access += appLinks.map { String(localized: "Opens \($0): links", comment: "Extension permission summary item; the value is a URL scheme") }
        if location { access.append(String(localized: "Share your approximate location with the sites it reads", comment: "Extension permission summary item, joined with commas")) }
        if localTime { access.append(Self.localTimeDescription(online: !hosts.isEmpty || !servers.isEmpty)) }
        return access.isEmpty ? String(localized: "No permissions required", comment: "Extension permission summary") : access.joined(separator: ", ")
    }
    /// What the `clipboard-write` permission allows, in the approval prompt and Settings.
    static var clipboardWriteDescription: String {
        String(localized: "Copy text and images to your clipboard when you choose them", comment: "Extension permission summary item, joined with commas")
    }
    /// What the `local-time` permission allows, in the approval prompt and Settings: the UTC offset hints at
    /// where the owner is, which matters only when the extension can send it somewhere.
    static func localTimeDescription(online: Bool) -> String {
        online ? String(localized: "Know your time zone’s offset from UTC, and share it with the sites it reads",
                        comment: "Extension permission summary item for an extension that reaches the network, joined with commas")
            : String(localized: "Know your time zone’s offset from UTC", comment: "Extension permission summary item, joined with commas")
    }
    /// What the `row-images` permission allows, in the approval prompt and Settings.
    static var rowImagesDescription: String {
        String(localized: "Show images from its sites in its rows", comment: "Extension permission summary item, joined with commas")
    }
}

final class ExtensionManager {
    private(set) var extensions: [InstalledExtension] = []
    private(set) var loadErrors: [String] = []
    var onLog: (String) -> Void = { _ in }
    var configURL: URL { didSet { if configURL != oldValue { invalidateCatalog() } } }
    private var catalogLoaded = false
    private let roots: [URL]?
    private let installRoot: URL?
    let dataStore: ExtensionDataStore
    /// Where declared tokens live; tests replace the Keychain with `ExtensionSecretStore.memory()`.
    var secretStore: ExtensionSecretStore = .keychain
    /// Reads the clipboard's text under `ExtensionClipboard`'s rules; tests replace it.
    var readClipboard: () -> String? = {
        let board = NSPasteboard.general
        return ExtensionClipboard.text(board.string(forType: .string), types: board.types?.map(\.rawValue) ?? [])
    }
    /// Puts a row's copy on the clipboard; tests replace it.
    var writeClipboard: (ExtensionCopyContent) -> Void = { $0.write(to: .general) }
    /// Downloads a row's copy through the fetch helper; tests replace it.
    var fetchCopy: (ExtensionRequest, [String], @escaping (Data?, Int) -> Void) -> Void = ExtensionFetcher.fetchData
    /// Asks the fetch helper for a row image's thumbnail; tests replace it.
    var fetchRowImage: (ExtensionRequest, [String], @escaping (ExtensionFetcher.RowImageReply) -> Void) -> Void = ExtensionFetcher.fetchRowImage
    /// Hands checked SVG markup to the extension helper to draw a row image preview; tests replace it.
    var rasterizeSVG: (Data, @escaping (ExtensionSVGRendering.Reply) -> Void) -> Void = ExtensionSVGRendering.rasterize
    /// Finds the owner's rounded location for extensions allowed to receive it; tests replace it.
    var locate: (@escaping (ExtensionLocation?) -> Void) -> Void = { completion in
        MainActor.assumeIsolated { ExtensionLocationProvider.shared.locate(completion) }
    }
    /// Replaces the extension helper in tests: given the extension and its request, returns its output.
    var invokeOverride: ((InstalledExtension, String, @escaping (Result<String, Error>) -> Void) -> Void)?
    private var execution: ExtensionExecution?
    /// The list run in progress, which a newer query or leaving the extension may cancel.
    private var itemsRun: ItemsRun?
    /// Stops the extension fetches in flight when a list run is cancelled; tests replace it.
    var cancelFetches: () -> Void = ExtensionFetcher.cancelReads
    /// Where host-observed activity goes; tests use their own.
    var activity: ExtensionActivityRecorder = .shared
    private static var running = false
    /// Whether the module running now is a widget refresh, which an owner's run waits for instead of failing.
    private static var runningInBackground = false
    /// Owner's runs waiting for a widget refresh to finish, started in order when it does.
    private static var waitingForBackground: [() -> Void] = []
    private static weak var activeExecution: ExtensionExecution?
    /// `roots` lists extension folders to load instead of the bundled example and the Extensions folder.
    /// `directory` replaces the Extensions folder, which is also where the catalog installs.
    init(configURL: URL = Preferences.configURL, roots: [URL]? = nil, directory: URL? = nil, dataDirectory: URL? = nil) {
        self.configURL = configURL; self.roots = roots; self.installRoot = directory
        self.dataStore = ExtensionDataStore(directory: dataDirectory ?? ExtensionDataStore.defaultDirectory)
    }
    var installDirectory: URL { installRoot ?? Self.directory }
    static var directory: URL {
        let dir = Preferences.supportDirectory.appendingPathComponent("Extensions", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static func isBundled(_ directory: URL) -> Bool {
        guard let bundled = Bundle.main.url(forResource: "HelloWorld", withExtension: nil) else { return false }
        return sameLocation(directory, bundled)
    }
    /// Compares resolved file paths rather than URLs, so a directory URL with or without a trailing
    /// slash still matches. On macOS 27 an unslashed directory URL can stay unslashed after resolving.
    static func sameLocation(_ first: URL, _ second: URL) -> Bool {
        first.resolvingSymlinksInPath().path == second.resolvingSymlinksInPath().path
    }
    var communityAllowed: Bool { ExtensionApproval.communityAllowed(at: configURL) }
    func isBlocked(_ ext: InstalledExtension) -> Bool { ext.isCommunity && !communityAllowed }
    func setCommunityAllowed(_ allowed: Bool, expected: Bool) throws {
        try ExtensionApproval.updateCommunityAllowed(allowed, expected: expected, at: configURL)
        if !allowed, let active = Self.activeExecution, active.isCommunity, active.configURL == configURL {
            active.finish(.failure(ExtensionError.communityDisabled))
        }
        reload()
    }
    /// Where the accepted catalog sequence and the applied revocations are kept, beside the config file.
    var catalogStateURL: URL { ExtensionCatalogState.url(besideConfig: configURL) }
    /// The applied revocation covering this community extension's code, read fresh from disk.
    func revocation(for manifest: ExtensionManifest, in directory: URL) -> ExtensionCatalog.Revocation? {
        guard !Self.isBundled(directory) else { return nil }
        return ExtensionCatalog.revocation(in: ExtensionCatalogState.revoked(at: catalogStateURL), id: manifest.id, sha256: manifest.sha256)
    }
    func invalidateCatalog() { catalogLoaded = false }
    func loadIfNeeded() { if !catalogLoaded { reload() } }
    func reload() {
        catalogLoaded = true
        let folders = roots ?? ((Bundle.main.url(forResource: "HelloWorld", withExtension: nil).map { [$0] } ?? []) +
            ((try? FileManager.default.contentsOfDirectory(at: installDirectory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []))
        loadErrors = []
        let revoked = ExtensionCatalogState.revoked(at: catalogStateURL)
        let candidates = folders.compactMap { dir -> InstalledExtension? in
            do {
                let manifest = try readManifest(dir)
                guard ExtensionCompatibility.isSupported(minimum: manifest.minimumVolant) else {
                    throw ExtensionError.needsNewerVolant(manifest.name, manifest.minimumVolant ?? "")
                }
                return InstalledExtension(id: manifest.id, manifest: manifest, directory: dir,
                    enabled: ExtensionApproval.enabled(manifest, at: configURL),
                    communityBlocked: !Self.isBundled(dir) && !communityAllowed,
                    revocation: Self.isBundled(dir) ? nil : ExtensionCatalog.revocation(in: revoked, id: manifest.id, sha256: manifest.sha256))
            } catch { loadErrors.append(String(localized: "\(dir.lastPathComponent): \(error.localizedDescription)", comment: "Extension load problem; the values are the folder name and the reason")); return nil }
        }
        let counts = Dictionary(grouping: candidates, by: \.id)
        extensions = candidates.filter { counts[$0.id]?.count == 1 }.sorted { $0.name < $1.name }
        if counts.values.contains(where: { $0.count > 1 }) { loadErrors.append(String(localized: "Duplicate extension IDs are disabled. Remove the duplicate folder.", comment: "Extension load problem")) }
    }
    func search(_ term: String) -> [InstalledExtension] {
        extensions.filter { term.isEmpty || $0.name.localizedCaseInsensitiveContains(term) || $0.id.lowercased().hasSuffix(term.lowercased()) }
    }
    /// Search metadata only. Execution and current approval checks happen on activation.
    /// A full display name or final ID component introduces input; partial names only search.
    func commandMatches(_ query: String) -> [(extensionItem: InstalledExtension, input: String)] {
        loadIfNeeded()
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        return extensions.compactMap { ext in
            let triggers = [ext.name, String(ext.id.split(separator: ".").last ?? "")]
                .filter { !$0.isEmpty }.sorted { $0.count > $1.count }
            for trigger in triggers {
                guard let range = text.range(of: trigger, options: [.anchored, .caseInsensitive]) else { continue }
                let remainder = text[range.upperBound...]
                if remainder.isEmpty || remainder.first?.isWhitespace == true {
                    return (extensionItem: ext, input: String(remainder.drop(while: \.isWhitespace)))
                }
            }
            if ext.name.localizedCaseInsensitiveContains(text) || ext.id.lowercased().hasSuffix(text.lowercased()) {
                return (extensionItem: ext, input: "")
            }
            return nil
        }
    }
    private func readManifest(_ dir: URL) throws -> ExtensionManifest {
        let url = dir.appendingPathComponent("manifest.json")
        guard Self.sameLocation(url.resolvingSymlinksInPath().deletingLastPathComponent(), dir),
              (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 32_768 else { throw ExtensionValidationError.invalidManifest }
        let manifest = try JSONDecoder().decode(ExtensionManifest.self, from: Data(contentsOf: url))
        try manifest.validate()
        return manifest
    }
    private func verifiedModule(_ ext: InstalledExtension) throws -> Data {
        guard try readManifest(ext.directory) == ext.manifest else { throw ExtensionError.changed }
        let url = ext.directory.appendingPathComponent(ext.manifest.module)
        guard Self.sameLocation(url.resolvingSymlinksInPath().deletingLastPathComponent(), ext.directory),
              (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 2_097_152 else { throw ExtensionError.missingModule }
        let module = try Data(contentsOf: url)
        guard Integrity.sha256(module) == ext.manifest.sha256?.lowercased() else { throw ExtensionError.hashMismatch }
        try ExtensionMemory.validate(module)
        return module
    }
    /// Hosts this extension declares that the owner has not allowed yet. A host removed in Settings
    /// shows up here again, so the next run asks before fetching.
    func missingHosts(_ ext: InstalledExtension) -> [String] { ExtensionHostApprovals.missing(ext.manifest, at: configURL) }
    /// Ready to run without asking: enabled, every declared host allowed and every declared token saved.
    func isReady(_ ext: InstalledExtension) -> Bool {
        ext.enabled && missingHosts(ext).isEmpty && missingSecrets(ext).isEmpty && missingServers(ext).isEmpty && !missingLocation(ext)
    }

    /// Declared servers the owner has given neither a remote nor a local address for.
    func missingServers(_ ext: InstalledExtension) -> [ExtensionServer] {
        let addresses = serverAddresses(ext), local = localServers(ext)
        return ext.manifest.declaredServers.filter { addresses[$0.id] == nil && ($0.allowsLocal ? local[$0.id] == nil : true) }
    }
    /// The owner's local addresses and home networks for this extension's servers, by server id.
    func localServers(_ ext: InstalledExtension) -> [String: ExtensionLocalServer] { ExtensionLocalServers.servers(for: ext.id, at: configURL) }
    /// Saves the local addresses the owner set, refusing when they changed since `expected` was read.
    func saveLocalServers(_ ext: InstalledExtension, _ servers: [String: ExtensionLocalServer], expected: [String: ExtensionLocalServer]) throws {
        let allowed = Set(ext.manifest.declaredServers.filter(\.allowsLocal).map(\.id))
        try ExtensionLocalServers.save(servers.filter { allowed.contains($0.key) }, for: ext.id, expected: expected, at: configURL)
    }
    /// Servers that have an address but none usable here: a local address only, while away from home.
    func unavailableServers(_ ext: InstalledExtension) -> [ExtensionServer] {
        let reachable = Set(reach(ext).servers.map(\.id)), missing = Set(missingServers(ext).map(\.id))
        return ext.manifest.declaredServers.filter { !reachable.contains($0.id) && !missing.contains($0.id) }
    }
    /// The owner's server addresses for this extension, by server id.
    func serverAddresses(_ ext: InstalledExtension) -> [String: String] { ExtensionServerAddresses.addresses(for: ext.id, at: configURL) }
    /// Saves the server addresses the owner typed, refusing when they changed since `expected` was read.
    func saveServerAddresses(_ ext: InstalledExtension, _ addresses: [String: String], expected: [String: String]) throws {
        let declared = Set(ext.manifest.declaredServers.map(\.id))
        try ExtensionServerAddresses.save(addresses.filter { declared.contains($0.key) }, for: ext.id, expected: expected, at: configURL)
    }
    /// Where this extension may send requests now: approved declared hosts and the owner's servers.
    func reach(_ ext: InstalledExtension) -> ExtensionReach {
        let local = ext.manifest.declaredServers.contains(where: \.allowsLocal) ? localServers(ext) : [:]
        return ExtensionReach.of(ext.manifest, approvedHosts: ExtensionHostApprovals.approved(at: configURL), addresses: serverAddresses(ext),
                                 local: local, network: local.isEmpty ? nil : currentNetwork())
    }
    /// Why a run can't reach a server now, or nil when it can.
    private func unavailableError(_ ext: InstalledExtension) -> Error? {
        guard let server = unavailableServers(ext).first else { return nil }
        return ExtensionError.runtime(String(localized: "This Mac isn’t on a home network you chose for your \(server.title), and it has no remote address. Connect to that network, or add a remote address in Settings → Extensions.", comment: "Extension error when only a local server address is set and the Mac is away from home; the value is the server's title, such as Home Assistant address"))
    }
    /// The current Wi-Fi network's name for choosing local server addresses; tests supply their own.
    var currentNetwork: () -> String? = HomeNetwork.current
    /// What still has to be given before a run: the titles of missing tokens and server addresses.
    private func missingSetup(_ ext: InstalledExtension) -> [String] { missingServers(ext).map(\.title) + missingSecrets(ext).map(\.title) }

    /// Whether this extension asks for the owner's location and has not been allowed it yet.
    func missingLocation(_ ext: InstalledExtension) -> Bool { ExtensionLocationApprovals.missing(ext.manifest, at: configURL) }
    /// Extensions allowed to receive the owner's location, for Settings.
    func locationApproved(_ ext: InstalledExtension) -> Bool {
        ext.manifest.wantsLocation && ExtensionLocationApprovals.approved(at: configURL).contains(ext.id)
    }
    /// The first-run prompt's grant, for this one extension only.
    func allowLocation(_ ext: InstalledExtension) throws {
        guard ext.manifest.wantsLocation else { return }
        try ExtensionLocationApprovals.approve(ext.id, at: configURL)
    }
    /// Settings → Location → Stop Sharing; the next run asks again.
    func stopSharingLocation(_ ext: InstalledExtension) throws { try ExtensionLocationApprovals.remove(ext.id, at: configURL) }

    /// The clipboard text this run may send, read once as it starts: only for an extension that declares
    /// the permission and is enabled and not blocked, otherwise nil without reading the clipboard.
    private func runClipboard(_ ext: InstalledExtension, invocation: Int) -> String? {
        guard ext.manifest.wantsClipboard else { return nil }
        guard !isBlocked(ext), ExtensionApproval.enabled(ext.manifest, at: configURL) else {
            record(ext, invocation, .clipboardRead, .denied); return nil
        }
        let text = readClipboard()
        record(ext, invocation, .clipboardRead, .completed, detail: text == nil ? "empty" : nil)
        return text
    }

    /// Records one host-observed event of this extension's run `invocation`, with its duration when
    /// `start` is given.
    private func record(_ ext: InstalledExtension, _ invocation: Int, _ operation: ExtensionActivity.Operation, _ outcome: ExtensionActivity.Outcome,
                        detail: String? = nil, since start: Date? = nil) {
        activity.record(ExtensionActivity(extensionID: ext.id, version: ext.manifest.version, codeHash: ext.manifest.sha256 ?? "",
                                          invocation: invocation, time: Date(), operation: operation, outcome: outcome, detail: detail,
                                          duration: start.map { Date().timeIntervalSince($0) }))
    }

    /// Records a refused URL or host from a failed run as a denied request, naming only the host.
    private func recordRefusal(_ error: Error, _ ext: InstalledExtension, _ invocation: Int, _ operation: ExtensionActivity.Operation) {
        switch error as? ExtensionNetworkError {
        case .hostsNotApproved(let hosts)?: hosts.forEach { record(ext, invocation, operation, .denied, detail: $0) }
        case .hostNotAllowed(let url)?: record(ext, invocation, operation, .denied, detail: ExtensionActivity.host(of: url))
        default: break
        }
    }

    /// Records each response of one round of requests by host: completed with any HTTP status, failed
    /// when nothing came back, cancelled when the run was.
    private func recordResponses(_ responses: [ExtensionNetwork.Response], _ ext: InstalledExtension, _ invocation: Int,
                                 _ operation: ExtensionActivity.Operation, cancelled: Bool, since start: Date) {
        for response in responses {
            record(ext, invocation, operation, cancelled ? .cancelled : (response.status == 0 ? .failed : .completed),
                   detail: ExtensionActivity.host(of: response.url), since: start)
        }
    }

    /// The location this run may send: looked up only for an extension that declares the permission and
    /// is allowed it, otherwise nil without asking Location Services.
    private func runLocation(_ ext: InstalledExtension, invocation: Int, _ completion: @escaping (ExtensionLocation?) -> Void) {
        guard locationApproved(ext) else { completion(nil); return }
        locate { [self] location in
            record(ext, invocation, .location, location == nil ? .failed : .completed)
            completion(location)
        }
    }

    /// Declared tokens the owner has not given yet, or that the Keychain cannot read now.
    func missingSecrets(_ ext: InstalledExtension) -> [ExtensionSecret] {
        ext.manifest.declaredSecrets.filter { (try? secretStore.read(ExtensionSecretStore.account(ext.id, $0))) == nil }
    }
    func hasSecrets(_ ext: InstalledExtension) -> Bool { ext.manifest.declaredSecrets.count > missingSecrets(ext).count }

    /// Saves the tokens the owner typed in the first-run prompt, by secret id. Unknown ids are ignored.
    func saveSecrets(_ ext: InstalledExtension, _ values: [String: String]) throws {
        for secret in ext.manifest.declaredSecrets {
            guard let value = values[secret.id]?.trimmingCharacters(in: .whitespacesAndNewlines) else { continue }
            try secretStore.write(ExtensionSecretStore.account(ext.id, secret), value)
        }
    }

    /// Whether one declared token is saved and readable.
    func hasSecret(_ ext: InstalledExtension, _ secret: ExtensionSecret) -> Bool {
        (try? secretStore.read(ExtensionSecretStore.account(ext.id, secret))) != nil
    }
    /// Deletes one token; the extension asks for it again on its next run.
    func forgetSecret(_ ext: InstalledExtension, _ secret: ExtensionSecret) throws {
        try secretStore.write(ExtensionSecretStore.account(ext.id, secret), nil)
    }

    /// Settings → Remove Tokens, and uninstall: deletes every token this extension declared.
    func forgetSecrets(_ ext: InstalledExtension) throws {
        for secret in ext.manifest.declaredSecrets { try secretStore.write(ExtensionSecretStore.account(ext.id, secret), nil) }
    }

    /// The request Volant sends for a URL: the declared token for that exact host, or for the server whose
    /// address has this host and port, if one is saved, as its header. A token is never attached to any
    /// other host or port.
    private func authorized(_ request: ExtensionRequest, for ext: InstalledExtension) -> ExtensionRequest {
        var request = request
        let host = request.url.host?.lowercased()
        let scheme = request.url.scheme?.lowercased()
        let port = request.url.port ?? (scheme == "http" ? 80 : 443)
        let servers = reach(ext).servers
        func bound(_ secret: ExtensionSecret) -> Bool {
            if let declared = secret.host { return scheme == "https" && declared == host && port == 443 }
            guard let server = secret.server, let origin = servers.first(where: { $0.id == server })?.origin else { return false }
            return origin.scheme == scheme && origin.host == host && origin.port == port
        }
        for secret in ext.manifest.declaredSecrets where bound(secret) {
            if let value = try? secretStore.read(ExtensionSecretStore.account(ext.id, secret)) { request.headers[secret.header] = secret.headerValue(value) }
        }
        return request
    }

    /// Enabling also allows the extension's declared hosts; the caller has shown the owner that list.
    /// Disabling leaves host approvals alone, because other extensions may share them.
    func setEnabled(_ ext: InstalledExtension, _ enabled: Bool) throws {
        if enabled && isBlocked(ext) { throw ExtensionError.communityDisabled }
        if enabled, let revocation = revocation(for: ext.manifest, in: ext.directory) { throw ExtensionError.revoked(ext.name, revocation.reason) }
        if enabled { _ = try verifiedModule(ext) }
        if enabled && ext.enabled { try ExtensionHostApprovals.approve(ext.manifest.declaredHosts, at: configURL); reload(); return }
        try ExtensionApproval.update(ext.manifest, enabled: enabled, expected: ext.enabled, at: configURL)
        if enabled { try ExtensionHostApprovals.approve(ext.manifest.declaredHosts, at: configURL) }
        if !enabled, Self.activeExecution?.extensionID == ext.id, Self.activeExecution?.configURL == configURL {
            Self.activeExecution?.finish(.failure(ExtensionError.disabled))
        }
        reload()
    }
    /// Every declared preference's value for a run: the owner's stored choice when it still fits the
    /// declaration, otherwise its default.
    func preferenceValues(_ ext: InstalledExtension) -> [String: JSONValue] {
        ExtensionPreferences.resolve(ext.manifest.declaredPreferences, stored: ExtensionPreferenceStore.values(for: ext.id, at: configURL))
    }

    /// Saves the owner's choices for an extension's preferences, refusing when they changed since `expected`
    /// was read. Values equal to the default are not stored, so a changed default reaches the owner.
    func savePreferences(_ values: [String: JSONValue], for ext: InstalledExtension, expected: [String: JSONValue]) throws {
        let declared = ext.manifest.declaredPreferences
        let kept = values.filter { key, value in declared.first { $0.id == key }.map { $0.accepted(value) != nil && value != $0.fallback } ?? false }
        try ExtensionPreferenceStore.save(kept, for: ext.id, expected: expected, at: configURL)
    }

    /// Moves a community extension's folder to the Trash, forgets its approval, and removes any host
    /// approvals that no other installed extension declares. Bundled extensions cannot be removed.
    /// Tests pass `remove` so fixtures are deleted rather than put in the owner's Trash.
    @discardableResult
    func uninstall(_ ext: InstalledExtension,
                   remove: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) throws -> [String] {
        guard ext.isCommunity else { throw ExtensionError.runtime(String(localized: "Extensions bundled with Volant cannot be uninstalled.", comment: "Extension error")) }
        if Self.activeExecution?.extensionID == ext.id { Self.activeExecution?.finish(.failure(ExtensionError.disabled)) }
        try remove(ext.directory)
        try ExtensionApproval.forget(ext.manifest.id, at: configURL)
        try? dataStore.clear(ext.id)
        try? ExtensionPreferenceStore.forget(ext.id, at: configURL)
        try? forgetSecrets(ext)
        try? stopSharingLocation(ext)
        try? ExtensionServerAddresses.forget(ext.id, at: configURL)
        try? ExtensionLocalServers.forget(ext.id, at: configURL)
        reload()
        return try ExtensionHostApprovals.pruneAfterRemoving(ext.manifest, remaining: extensions.map(\.manifest), at: configURL)
    }

    /// Records a newly loaded catalog's revocations and turns off every installed community extension
    /// whose code they cover, ending its run if one is in progress. Returns the extensions turned off.
    @discardableResult
    func applyRevocations(from catalog: ExtensionCatalog) -> [InstalledExtension] {
        try? ExtensionCatalogState.recordRevocations(catalog.revoked ?? [], sequence: catalog.sequence, at: catalogStateURL)
        reload()
        let affected = extensions.filter { $0.revocation != nil && $0.enabled }
        for ext in affected {
            try? ExtensionApproval.update(ext.manifest, enabled: false, expected: true, at: configURL)
            if Self.activeExecution?.extensionID == ext.id, Self.activeExecution?.configURL == configURL {
                Self.activeExecution?.finish(.failure(ExtensionError.revoked(ext.name, ext.revocation?.reason)))
            }
        }
        if !affected.isEmpty { reload() }
        return affected
    }

    /// How a catalog listing relates to what is installed. A listing is current only when its version,
    /// module hash, permissions and hosts all match the installed manifest.
    enum CatalogStatus: Hashable {
        case available, installed, update(from: String), bundled
        /// Needs a newer Volant than this one, given as the version it needs; never offered to install.
        case needsNewerVolant(String)
    }
    static func catalogStatus(_ listing: ExtensionCatalog.Listing, installed: [InstalledExtension],
                              appVersion: String = ExtensionCompatibility.appVersion) -> CatalogStatus {
        let existing = installed.first(where: { $0.id == listing.id })
        if existing?.isCommunity == false { return .bundled }
        let status = existingStatus(listing, existing)
        guard status != .installed, !listing.isSupported(appVersion: appVersion), let minimum = listing.minimumVolant else { return status }
        return .needsNewerVolant(minimum)
    }
    private static func existingStatus(_ listing: ExtensionCatalog.Listing, _ existing: InstalledExtension?) -> CatalogStatus {
        guard let existing else { return .available }
        let manifest = existing.manifest
        let iconPresent = manifest.icon.map { FileManager.default.fileExists(atPath: existing.directory.appendingPathComponent($0).path) } ?? true
        let current = manifest.version == listing.version && manifest.sha256?.lowercased() == listing.moduleFile.sha256 &&
            manifest.capabilities == listing.capabilities && manifest.declaredHosts == listing.hosts &&
            manifest.iconSha256 == listing.iconFile?.sha256 && iconPresent
        return current ? .installed : .update(from: manifest.version)
    }

    /// Installs or updates a catalog extension from downloaded bytes. The bytes must match the signed
    /// listing, a bundled extension is never replaced, and an unrelated folder already using the ID's
    /// name is left alone. Files are written to a hidden staging folder and moved into place in one
    /// step; an update moves the old folder aside first and puts it back if the move fails.
    ///
    /// Installing never enables or runs the extension. An update keeps an enabled extension enabled when
    /// its manifest asks for nothing the old one did not (`requestsNoMoreThan`); one that asks for more
    /// is off until the owner enables it again. Hosts only the old version declared are pruned like an
    /// uninstall. Revoked code is never installed.
    /// Tests pass `move` to fail a step deliberately.
    @discardableResult
    func install(_ listing: ExtensionCatalog.Listing, manifest manifestData: Data, module moduleData: Data, icon iconData: Data? = nil,
                 from catalog: ExtensionCatalog,
                 move: (URL, URL) throws -> Void = { try FileManager.default.moveItem(at: $0, to: $1) }) throws -> InstalledExtension {
        guard listing.isSupported() else { throw ExtensionError.needsNewerVolant(listing.name, listing.minimumVolant ?? "") }
        let manifest = try listing.verify(manifest: manifestData, module: moduleData, icon: iconData, sha256: Integrity.sha256)
        if ExtensionCatalog.revocation(in: (catalog.revoked ?? []) + ExtensionCatalogState.revoked(at: catalogStateURL),
                                       id: listing.id, sha256: listing.moduleFile.sha256) != nil {
            throw ExtensionCatalogError.conflict(String(localized: "\(listing.name) \(listing.version) was withdrawn from the catalog and can’t be installed.", comment: "Extension catalog error; the values are the extension name and version"))
        }
        reload()
        let existing = extensions.first { $0.id == listing.id }
        if let existing, !existing.isCommunity {
            throw ExtensionCatalogError.conflict(String(localized: "\(listing.name) is bundled with Volant and can’t be replaced.", comment: "Extension catalog error"))
        }
        let keepEnabled = existing.map { $0.enabled && manifest.requestsNoMoreThan($0.manifest) } ?? false
        let files = FileManager.default
        let root = installDirectory
        let target = existing?.directory ?? root.appendingPathComponent(listing.id, isDirectory: true)
        if existing == nil, files.fileExists(atPath: target.path) {
            throw ExtensionCatalogError.conflict(String(localized: "A folder named \(listing.id) is already in the Extensions folder. Remove it, then install again.", comment: "Extension catalog error; the value is a folder name"))
        }
        let staging = root.appendingPathComponent(".staging-" + UUID().uuidString, isDirectory: true)
        defer { try? files.removeItem(at: staging) }
        do {
            try files.createDirectory(at: staging, withIntermediateDirectories: true)
            try manifestData.write(to: staging.appendingPathComponent("manifest.json"))
            try moduleData.write(to: staging.appendingPathComponent(listing.module))
            if let icon = listing.icon, let iconData { try iconData.write(to: staging.appendingPathComponent(icon)) }
            let origin = ExtensionCatalogOrigin(id: listing.id, version: listing.version, sequence: catalog.sequence,
                                                revision: catalog.revision, source: listing.source)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(origin).write(to: staging.appendingPathComponent(ExtensionCatalogOrigin.fileName))
            if Self.activeExecution?.extensionID == listing.id, Self.activeExecution?.configURL == configURL {
                Self.activeExecution?.finish(.failure(ExtensionError.changed))
            }
            if let existing {
                let previous = root.appendingPathComponent(".previous-" + UUID().uuidString, isDirectory: true)
                try move(existing.directory, previous)
                do { try move(staging, target) } catch {
                    try? move(previous, target)
                    throw error
                }
                try? files.removeItem(at: previous)
            } else {
                try move(staging, target)
            }
        } catch let error as ExtensionCatalogError {
            reload(); throw error
        } catch {
            reload()
            throw ExtensionCatalogError.conflict(String(localized: "Couldn’t install \(listing.name): \(error.localizedDescription)", comment: "Extension catalog error; the values are the extension name and the reason"))
        }
        reload()
        if let existing {
            _ = try? ExtensionHostApprovals.pruneAfterRemoving(existing.manifest, remaining: extensions.map(\.manifest), at: configURL)
        }
        guard var installed = extensions.first(where: { $0.id == listing.id }) else {
            throw ExtensionCatalogError.conflict(String(localized: "\(listing.name) was installed but couldn’t be loaded. Check the Extensions folder.", comment: "Extension catalog error"))
        }
        if keepEnabled && !installed.enabled {
            try ExtensionApproval.update(installed.manifest, enabled: true, expected: false, at: configURL)
            reload()
            installed = extensions.first { $0.id == listing.id } ?? installed
        }
        return installed
    }

    /// Runs a list extension. With declared hosts it plans, fetches the permitted URLs through the fetch
    /// helper, then renders; without hosts it renders straight away. A plan may instead return items, for
    /// example a row explaining an unusable query, and those are shown without fetching. A render may ask
    /// for another round of URLs with a `state` for the next render, up to `ExtensionNetwork.maximumRounds`
    /// fetches in one run. Approval and hosts are checked again before every fetch and render, so a change
    /// made mid-run stops it. An extension that uses storage receives its saved object with every request,
    /// and any reply's `storage` replaces it (see `save(_:for:run:)`).
    /// A run that `cancelItemsRun` stopped completes with `ExtensionError.cancelled` instead of its result.
    func runItems(_ ext: InstalledExtension, query: String, filter: String? = nil, now: Date = Date(),
                  fetch: @escaping ([ExtensionRequest], [String], @escaping ([ExtensionNetwork.Response]) -> Void) -> Void = ExtensionFetcher.fetch,
                  completion: @escaping (Result<[ExtensionItem], Error>) -> Void) {
        guard !missingLocation(ext) else { completion(.failure(ExtensionError.locationNotAllowed)); return }
        let run = ItemsRun()
        itemsRun = run
        let sequence = beginRun(ext)
        let finish: (Result<[ExtensionItem], Error>) -> Void = { [weak self] result in
            if self?.itemsRun === run { self?.itemsRun = nil }
            if case .failure(let error) = result { self?.recordRefusal(error, ext, sequence, .fetch) }
            completion(run.cancelled ? .failure(ExtensionError.cancelled) : result)
        }
        let clipboard = runClipboard(ext, invocation: sequence)
        runLocation(ext, invocation: sequence) { [self] location in
            guard !run.cancelled else { finish(.failure(ExtensionError.cancelled)); return }
            runItems(ext, query: query, filter: filter, now: now, location: location, clipboard: clipboard, run: run, sequence: sequence,
                     fetch: fetch, completion: finish)
        }
    }

    /// One list run, so cancelling it can stop it between steps. A widget refresh is `background`.
    final class ItemsRun {
        var cancelled = false
        var background = false
    }

    /// Whether any extension module is running now, so a widget refresh can wait for a quieter moment.
    static var isRunning: Bool { running }

    /// The extensions offering widgets that can run now: enabled, not blocked or revoked, with every host
    /// approved and every secret given. Loads the extension folders if they haven't been read yet.
    func widgetSources() -> [(ext: InstalledExtension, widget: ExtensionWidget)] {
        loadIfNeeded()
        return extensions.filter { $0.manifest.listsItems && !$0.manifest.declaredWidgets.isEmpty }.flatMap { ext in
            ext.manifest.declaredWidgets.map { (ext, $0) }
        }
    }

    /// Whether a widget of `ext` may refresh now: enabled, not blocked or revoked, hosts approved and secrets given.
    func widgetReady(_ ext: InstalledExtension) -> Bool {
        !isBlocked(ext) && ExtensionApproval.enabled(ext.manifest, at: configURL) && revocation(for: ext.manifest, in: ext.directory) == nil &&
            missingHosts(ext).isEmpty && missingSecrets(ext).isEmpty && missingServers(ext).isEmpty
    }

    /// Refreshes a widget: the extension's list for the widget's query, under every check a launcher run
    /// has, but never in the launcher's run slot, so a widget never cancels the owner's run or is cancelled
    /// by a newer query. It gets no clipboard and no location. Returns false without starting when another
    /// module is running or the extension isn't ready, so the widget tries again later.
    @discardableResult
    func runWidget(_ ext: InstalledExtension, query: String, now: Date = Date(),
                   fetch: @escaping ([ExtensionRequest], [String], @escaping ([ExtensionNetwork.Response]) -> Void) -> Void = ExtensionFetcher.fetch,
                   completion: @escaping (Result<[ExtensionItem], Error>) -> Void) -> Bool {
        guard !Self.running, widgetReady(ext), !ext.manifest.wantsLocation else { return false }
        let run = ItemsRun()
        run.background = true
        let sequence = beginRun(ext)
        runItems(ext, query: query, filter: nil, now: now, location: nil, clipboard: nil, run: run, sequence: sequence, fetch: fetch) { [weak self] result in
            if case .failure(let error) = result { self?.recordRefusal(error, ext, sequence, .fetch) }
            completion(result)
        }
        return true
    }

    /// Stops the list run in progress, for a newer query or leaving the extension. Fetches in flight stop
    /// at once and no further module call starts; a module already running finishes within its time limit
    /// and its reply is dropped, storage included. Row actions are never cancelled, since a POST may
    /// already have reached its server.
    func cancelItemsRun() {
        guard let run = itemsRun, !run.cancelled else { return }
        run.cancelled = true
        cancelFetches()
    }

    /// One list run with the location this run may send, which plan and every render receive.
    private func runItems(_ ext: InstalledExtension, query: String, filter: String?, now: Date, location: ExtensionLocation?, clipboard: String?,
                          run: ItemsRun, sequence: Int,
                          fetch: @escaping ([ExtensionRequest], [String], @escaping ([ExtensionNetwork.Response]) -> Void) -> Void,
                          completion: @escaping (Result<[ExtensionItem], Error>) -> Void) {
        let usesNetwork = ext.manifest.usesNetwork
        let storage = ext.manifest.usesStorage ? dataStore.load(ext.id) : nil
        let preferences = preferenceValues(ext)
        let servers = reach(ext).serverAddresses
        let localTime = Self.localTime(ext, at: now)
        func fetchRound(_ planned: ExtensionNetwork.Fetch, round: Int) {
            let start = Date()
            fetch(planned.requests.map { self.authorized($0, for: ext) }, reach(ext).helperAllowList) { responses in
                self.recordResponses(responses, ext, sequence, .fetch, cancelled: run.cancelled, since: start)
                guard !run.cancelled else { completion(.failure(ExtensionError.cancelled)); return }
                let missing = self.missingHosts(ext)
                guard missing.isEmpty else { completion(.failure(ExtensionNetworkError.hostsNotApproved(missing))); return }
                render(responses, state: planned.state, round: round)
            }
        }
        func render(_ responses: [ExtensionNetwork.Response], state: String?, round: Int) {
            do {
                let input = try ExtensionNetwork.request(phase: "render", query: query, now: now, responses: usesNetwork ? responses : nil,
                                                         storage: storage, state: state, location: location, filter: filter,
                                                         preferences: preferences, clipboard: clipboard, servers: servers, localTime: localTime)
                invoke(ext, input, phase: "render", invocation: sequence, run: run) { [self] result in
                    do {
                        let output = try result.get()
                        if let reply = try? ExtensionNetwork.reply(from: output, for: ext.manifest) {
                            try self.save(reply.storage, for: ext, run: sequence)
                            guard let items = reply.items else { throw ExtensionNetworkError.malformedItems }
                            completion(.success(items)); return
                        }
                        guard usesNetwork, let planned = try? ExtensionNetwork.plannedFetch(from: output, reach: self.reach(ext)) else {
                            throw ExtensionNetworkError.malformedItems
                        }
                        guard round < ExtensionNetwork.maximumRounds else { throw ExtensionNetworkError.tooManyRounds }
                        let missing = self.missingHosts(ext)
                        guard missing.isEmpty else { throw ExtensionNetworkError.hostsNotApproved(missing) }
                        fetchRound(planned, round: round + 1)
                    } catch { completion(.failure(error)) }
                }
            } catch { completion(.failure(error)) }
        }
        guard usesNetwork else { render([], state: nil, round: 0); return }
        let missing = missingHosts(ext)
        guard missing.isEmpty else { completion(.failure(ExtensionNetworkError.hostsNotApproved(missing))); return }
        let setup = missingSetup(ext)
        guard setup.isEmpty else { completion(.failure(ExtensionError.secretsMissing(setup))); return }
        if let unavailable = unavailableError(ext) { completion(.failure(unavailable)); return }
        do {
            invoke(ext, try ExtensionNetwork.request(phase: "plan", query: query, now: now, storage: storage, location: location, filter: filter,
                                                     preferences: preferences, clipboard: clipboard, servers: servers, localTime: localTime),
                   phase: "plan", invocation: sequence, run: run) { [self] result in
                do {
                    let output = try result.get()
                    if let reply = try? ExtensionNetwork.reply(from: output, for: ext.manifest), let items = reply.items {
                        try self.save(reply.storage, for: ext, run: sequence)
                        completion(.success(items)); return
                    }
                    fetchRound(try ExtensionNetwork.plannedFetch(from: output, reach: self.reach(ext)), round: 1)
                } catch { completion(.failure(error)) }
            }
        } catch { completion(.failure(error)) }
    }

    /// The owner's UTC offset and first weekday at `now`, only for an extension that declared `local-time`.
    static func localTime(_ ext: InstalledExtension, at now: Date) -> ExtensionLocalTime? {
        ext.manifest.wantsLocalTime ? ExtensionLocalTime.current(at: now) : nil
    }

    /// What a row's action produced: rows to show instead of the list, a confirmation to show, or
    /// neither, in which case the list runs again.
    struct ActionOutcome: Equatable {
        var items: [ExtensionItem]?
        var notice: String?
    }

    /// Runs a row's action, or with `action` nil tells the extension a row's link was opened. The module
    /// gets the row, the query that produced it and its saved object. An action, never an `opened` notice,
    /// may reply `{"fetch": [{"url", "method": "POST", "json"}], "state"}`: Volant checks approval, hosts
    /// and tokens again, sends those requests with the declared tokens as headers, and renders with the
    /// responses and that state. A reply's `storage` is saved under the same rules as a list run.
    func runAction(_ ext: InstalledExtension, item: ExtensionItem, action: String?, query: String, filter: String? = nil, now: Date = Date(),
                   fetch: @escaping ([ExtensionRequest], [String], @escaping ([ExtensionNetwork.Response]) -> Void) -> Void = ExtensionFetcher.fetch,
                   completion completed: @escaping (Result<ActionOutcome, Error>) -> Void) {
        let sequence = beginRun(ext)
        let completion: (Result<ActionOutcome, Error>) -> Void = { [weak self] result in
            if case .failure(let error) = result { self?.recordRefusal(error, ext, sequence, .post) }
            completed(result)
        }
        let storage = ext.manifest.usesStorage ? dataStore.load(ext.id) : nil
        let preferences = preferenceValues(ext)
        let clipboard = runClipboard(ext, invocation: sequence)
        let servers = reach(ext).serverAddresses
        let localTime = Self.localTime(ext, at: now)
        func outcome(_ output: String) throws -> ActionOutcome {
            let reply = try ExtensionNetwork.reply(from: output, for: ext.manifest)
            try save(reply.storage, for: ext, run: sequence)
            return ActionOutcome(items: reply.items, notice: reply.notice)
        }
        do {
            let input = try ExtensionNetwork.request(phase: action == nil ? "opened" : "action", query: query, now: now,
                                                     storage: storage, action: action, item: item, filter: filter, preferences: preferences,
                                                     clipboard: clipboard, servers: servers, localTime: localTime)
            invoke(ext, input, phase: action == nil ? "opened" : "action", invocation: sequence) { [self] result in
                do {
                    let output = try result.get()
                    if let done = try? outcome(output) { completion(.success(done)); return }
                    guard action != nil, ext.manifest.usesNetwork else { throw ExtensionNetworkError.malformedItems }
                    let reach = reach(ext)
                    let submitted = try ExtensionNetwork.submissions(from: output, reach: reach)
                    let missing = missingHosts(ext)
                    guard missing.isEmpty else { throw ExtensionNetworkError.hostsNotApproved(missing) }
                    let setup = missingSetup(ext)
                    guard setup.isEmpty else { throw ExtensionError.secretsMissing(setup) }
                    if let unavailable = unavailableError(ext) { throw unavailable }
                    let start = Date()
                    fetch(submitted.requests.map { self.authorized($0, for: ext) }, reach.helperAllowList) { responses in
                        self.recordResponses(responses, ext, sequence, .post, cancelled: false, since: start)
                        do {
                            let render = try ExtensionNetwork.request(phase: "render", query: query, now: now, responses: responses,
                                                                      storage: storage, action: action, item: item, state: submitted.state,
                                                                      filter: filter, preferences: preferences, clipboard: clipboard, servers: servers,
                                                                      localTime: localTime)
                            self.invoke(ext, render, phase: "render", invocation: sequence) { result in completion(result.flatMap { output in Result { try outcome(output) } }) }
                        } catch { completion(.failure(error)) }
                    }
                } catch { completion(.failure(error)) }
            }
        } catch { completion(.failure(error)) }
    }

    /// Copies a row's `copy` because the owner chose it, never while listing, and returns the confirmation
    /// to show. Nothing reaches the module. The extension must declare `clipboard-write` and still be
    /// enabled, unchanged, not revoked and not blocked by the community switch, checked again after any
    /// download. Text is copied as it is. A URL must still be https on a host the manifest declares and the
    /// owner allows; it is fetched once through the fetch helper (no redirects, at most 512 KB, with that
    /// host's declared token), and the bytes must be the declared type before anything is copied: SVG and
    /// text as plain text, images decoded by ImageIO and copied as PNG and TIFF. Each copy is recorded as
    /// a clipboard write naming only the host, never the content.
    func copy(_ ext: InstalledExtension, item: ExtensionItem, completion: @escaping (Result<String, Error>) -> Void) {
        let sequence = beginRun(ext)
        let host = item.copy?.url.flatMap(ExtensionActivity.host(of:))
        func refusal() -> Error? {
            if !ext.manifest.wantsClipboardWrite { return ExtensionCopyError.notAllowed }
            if isBlocked(ext) { return ExtensionError.communityDisabled }
            if let revocation = revocation(for: ext.manifest, in: ext.directory) { return ExtensionError.revoked(ext.name, revocation.reason) }
            if !ExtensionApproval.enabled(ext.manifest, at: configURL) { return ExtensionError.disabled }
            if (try? readManifest(ext.directory)) != ext.manifest { return ExtensionError.changed }
            return nil
        }
        func fail(_ error: Error, _ outcome: ExtensionActivity.Outcome) {
            record(ext, sequence, .clipboardWrite, outcome, detail: host)
            completion(.failure(error))
        }
        guard let copy = item.copy?.sanitized(hosts: ext.manifest.rowCopyHosts ?? []) else { fail(ExtensionCopyError.notAllowed, .denied); return }
        if let error = refusal() { fail(error, .denied); return }
        if let text = copy.text {
            writeClipboard(.text(text))
            record(ext, sequence, .clipboardWrite, .completed)
            completion(.success(copy.confirmation)); return
        }
        guard let link = copy.url, let kind = copy.kind else { fail(ExtensionCopyError.notAllowed, .denied); return }
        let approved = Set(ext.manifest.declaredHosts).intersection(ExtensionHostApprovals.approved(at: configURL))
        guard let url = ExtensionNetwork.permittedURL(link, hosts: approved) else { fail(ExtensionCopyError.hostNotApproved(host ?? link), .denied); return }
        let start = Date()
        fetchCopy(authorized(ExtensionRequest(url: url), for: ext), approved.sorted()) { [self] data, status in
            record(ext, sequence, .fetch, data == nil ? .failed : .completed, detail: host, since: start)
            if let error = refusal() { fail(error, .denied); return }
            guard ExtensionHostApprovals.approved(at: configURL).contains(url.host?.lowercased() ?? "") else {
                fail(ExtensionCopyError.hostNotApproved(host ?? link), .denied); return
            }
            guard let data, (200...299).contains(status) else { fail(ExtensionCopyError.unavailable(status), .failed); return }
            guard data.count <= ExtensionItemCopy.maximumDownloadBytes else { fail(ExtensionCopyError.tooLarge, .failed); return }
            guard let content = ExtensionCopyContent(data, kind: kind) else { fail(ExtensionCopyError.wrongType(kind), .failed); return }
            writeClipboard(content)
            record(ext, sequence, .clipboardWrite, .completed, detail: host)
            completion(.success(copy.confirmation))
        }
    }

    /// How loading a row image ended. `failed` stays failed for the session; `refused` (the extension or
    /// host is not allowed right now) and `stopped` (cancelled, or the helper went away) may load later.
    enum RowImageOutcome {
        case image(NSImage)
        case failed, refused, stopped
    }

    /// The URL a row's image may load from right now, or nil: the extension declares `row-images` and is
    /// enabled, unchanged, not revoked and not blocked by the community switch, and the URL is https on
    /// the default port to a host its manifest declares and the owner allows.
    func rowImageURL(_ ext: InstalledExtension, _ link: String) -> URL? {
        guard ext.manifest.wantsRowImages, !isBlocked(ext), revocation(for: ext.manifest, in: ext.directory) == nil,
              ExtensionApproval.enabled(ext.manifest, at: configURL), (try? readManifest(ext.directory)) == ext.manifest else { return nil }
        return ExtensionNetwork.permittedURL(link, hosts: Set(ext.manifest.declaredHosts).intersection(ExtensionHostApprovals.approved(at: configURL)))
    }

    /// Loads one row image for a row on screen. Nothing reaches the module. The URL must pass
    /// `rowImageURL` before the fetch and again after it; the fetch helper downloads it (no redirects, at
    /// most 256 KB, with the host's declared token) and returns a PNG thumbnail it drew, which must pass
    /// `ExtensionRowImages.thumbnail` before it is shown. SVG the fetch helper checked goes, unread, to
    /// the extension helper to draw (`drawSVG`). Each load is recorded as a GET naming only the host.
    func loadRowImage(_ ext: InstalledExtension, url link: String, completion: @escaping (RowImageOutcome) -> Void) {
        let sequence = beginRun(ext)
        let host = ExtensionActivity.host(of: link)
        guard let url = rowImageURL(ext, link) else { record(ext, sequence, .fetch, .denied, detail: host); completion(.refused); return }
        let approved = Set(ext.manifest.declaredHosts).intersection(ExtensionHostApprovals.approved(at: configURL))
        let start = Date()
        fetchRowImage(authorized(ExtensionRequest(url: url), for: ext), approved.sorted()) { [self] reply in
            let image: NSImage?
            switch reply {
            case .stopped:
                record(ext, sequence, .fetch, .cancelled, detail: host, since: start); completion(.stopped); return
            case .svg(let markup):
                record(ext, sequence, .fetch, .completed, detail: host, since: start)
                drawSVG(markup, ext, link, sequence, completion: completion); return
            case .svgRefused:
                record(ext, sequence, .fetch, .completed, detail: host, since: start)
                record(ext, sequence, .svgRender, .denied)
                completion(rowImageURL(ext, link) == nil ? .refused : .failed); return
            case .failed: image = nil
            case .thumbnail(let data): image = ExtensionRowImages.thumbnail(data)
            }
            record(ext, sequence, .fetch, image == nil ? .failed : .completed, detail: host, since: start)
            guard rowImageURL(ext, link) != nil else { completion(.refused); return }
            completion(image.map(RowImageOutcome.image) ?? .failed)
        }
    }

    /// Has the extension helper draw a row image's SVG preview, after checking the extension and host are
    /// still allowed, and accepts only its PNG under the usual thumbnail checks. The outcome (drawn,
    /// refused, timed out or failed) is recorded without any of the markup.
    private func drawSVG(_ markup: Data, _ ext: InstalledExtension, _ link: String, _ sequence: Int, completion: @escaping (RowImageOutcome) -> Void) {
        guard rowImageURL(ext, link) != nil else { completion(.refused); return }
        let start = Date()
        rasterizeSVG(markup) { [self] reply in
            let image: NSImage?
            let outcome: ExtensionActivity.Outcome
            switch reply {
            case .png(let png): image = ExtensionRowImages.thumbnail(png); outcome = image == nil ? .failed : .completed
            case .refused: image = nil; outcome = .denied
            case .timedOut: image = nil; outcome = .timedOut
            case .failed: image = nil; outcome = .failed
            }
            record(ext, sequence, .svgRender, outcome, since: start)
            guard rowImageURL(ext, link) != nil else { completion(.refused); return }
            completion(image.map(RowImageOutcome.image) ?? .failed)
        }
    }

    /// What a text extension produced: its text, a short confirmation, or both.
    struct TextOutcome: Equatable {
        var text: String?
        var notice: String?
    }

    /// Runs a text extension. One with `"input": "json"` gets a single `run` request carrying the typed
    /// text as `query`, its preferences, its saved object and, when allowed, the clipboard, and replies
    /// `{"text", "notice", "storage"}`, whose storage is saved under the same rules as a list run. Any other
    /// gets the typed text as it is, and its whole output is the text.
    func runText(_ ext: InstalledExtension, input: String, now: Date = Date(), completion: @escaping (Result<TextOutcome, Error>) -> Void) {
        let sequence = beginRun(ext)
        guard ext.manifest.takesJSON else {
            invoke(ext, input, phase: "run", invocation: sequence) { completion($0.map { TextOutcome(text: $0) }) }; return
        }
        do {
            let request = try ExtensionNetwork.request(phase: "run", query: input, now: now,
                                                       storage: ext.manifest.usesStorage ? dataStore.load(ext.id) : nil,
                                                       preferences: preferenceValues(ext), clipboard: runClipboard(ext, invocation: sequence),
                                                       localTime: Self.localTime(ext, at: now))
            invoke(ext, request, phase: "run", invocation: sequence) { [self] result in
                completion(result.flatMap { output in
                    Result {
                        guard let reply = try? ExtensionNetwork.reply(from: output) else {
                            throw ExtensionError.runtime(String(localized: "Extension returned an invalid reply.", comment: "Extension error"))
                        }
                        try save(reply.storage, for: ext, run: sequence)
                        return TextOutcome(text: reply.text, notice: reply.notice)
                    }
                })
            }
        } catch { completion(.failure(error)) }
    }

    /// Saved data for an extension that declares storage; `{}` before its first save.
    func storedData(_ ext: InstalledExtension) -> JSONValue { dataStore.load(ext.id) }
    func hasStoredData(_ ext: InstalledExtension) -> Bool { dataStore.hasData(ext.id) }
    /// Clear Data in Settings: forgets the saved object without changing approval.
    func clearStoredData(_ ext: InstalledExtension) throws { try dataStore.clear(ext.id) }

    private static var runSequence = 0
    private static var lastSaved: [String: Int] = [:]

    private func beginRun(_ ext: InstalledExtension) -> Int {
        Self.runSequence += 1
        return Self.runSequence
    }

    /// Saves a reply's storage only when the extension declares storage, is still approved and not
    /// blocked by the community switch, its manifest is unchanged, and no later run has saved since.
    /// Otherwise the reply's storage is discarded and the saved object stays as it was.
    private func save(_ value: JSONValue?, for ext: InstalledExtension, run sequence: Int) throws {
        guard let value, ext.manifest.usesStorage else { return }
        guard !isBlocked(ext), ExtensionApproval.enabled(ext.manifest, at: configURL),
              (try? readManifest(ext.directory)) == ext.manifest, sequence >= Self.lastSaved[ext.id, default: 0] else {
            record(ext, sequence, .storageSave, .denied); return
        }
        do { try dataStore.save(value, for: ext.id) } catch { record(ext, sequence, .storageSave, .failed); throw error }
        record(ext, sequence, .storageSave, .completed)
        Self.lastSaved[ext.id] = sequence
    }

    /// Runs the module through the extension helper; tests replace it to return fixed output. A list run
    /// cancelled before the call starts or while it runs gets `ExtensionError.cancelled` instead. Each call
    /// is recorded as module activity named by its `phase`.
    private func invoke(_ ext: InstalledExtension, _ input: String, phase: String, invocation: Int, run itemsRun: ItemsRun? = nil,
                        completion: @escaping (Result<String, Error>) -> Void) {
        guard itemsRun?.cancelled != true else {
            record(ext, invocation, .module, .cancelled, detail: phase)
            completion(.failure(ExtensionError.cancelled)); return
        }
        let start = Date()
        let finish: (Result<String, Error>) -> Void = { [weak self] result in
            let result = itemsRun?.cancelled == true ? .failure(ExtensionError.cancelled) : result
            let outcome = Self.outcome(of: result, duration: Date().timeIntervalSince(start), timeout: ext.manifest.timeoutSeconds ?? 2)
            self?.record(ext, invocation, .module, outcome, detail: phase, since: start)
            completion(result)
        }
        if let invokeOverride { invokeOverride(ext, input, finish) }
        else { run(ext, input: input, invocation: invocation, background: itemsRun?.background == true, completion: finish) }
    }

    /// How a module call ended, for activity. A helper that stopped once its time limit had passed was
    /// stopped by its watchdog, so it timed out.
    static func outcome(of result: Result<String, Error>, duration: TimeInterval, timeout: Double) -> ExtensionActivity.Outcome {
        guard case .failure(let error) = result else { return .completed }
        switch error as? ExtensionError {
        case .cancelled?: return .cancelled
        case .disabled?, .communityDisabled?, .revoked?: return .denied
        case .timedOut?: return .timedOut
        case .stopped?: return duration >= timeout ? .timedOut : .failed
        default: return .failed
        }
    }

    func run(_ ext: InstalledExtension, input: String, invocation: Int = 0, background: Bool = false, completion: @escaping (Result<String, Error>) -> Void) {
        if Self.running && Self.runningInBackground && !background {
            Self.waitingForBackground.append { [weak self] in
                guard let self else { return completion(.failure(ExtensionError.cancelled)) }
                self.run(ext, input: input, invocation: invocation, background: background, completion: completion)
            }
            return
        }
        do {
            guard !isBlocked(ext) else { throw ExtensionError.communityDisabled }
            guard ExtensionApproval.enabled(ext.manifest, at: configURL) else { throw ExtensionError.disabled }
            if let revocation = revocation(for: ext.manifest, in: ext.directory) { throw ExtensionError.revoked(ext.name, revocation.reason) }
            guard !Self.running else { throw ExtensionError.runtime(String(localized: "An extension is already running.", comment: "Extension error")) }
            guard input.utf8.count <= ExtensionLimits.maximumInputBytes else { throw ExtensionError.runtime(String(localized: "Extension input exceeds \(ExtensionLimits.inputDescription).", comment: "Extension error; the value is a size such as 1 MiB")) }
            let module = try verifiedModule(ext)
            Self.running = true
            Self.runningInBackground = background
            let callback: (ExtensionActivity.Operation, ExtensionActivity.Outcome) -> Void = { [weak self] operation, outcome in
                self?.record(ext, invocation, operation, outcome)
            }
            let execution = ExtensionExecution(manifest: ext.manifest, configURL: configURL, isCommunity: ext.isCommunity, onLog: onLog,
                                               onActivity: callback) { [self] result in
                Self.running = false; Self.runningInBackground = false; Self.activeExecution = nil; self.execution = nil; completion(result)
                let waiting = Self.waitingForBackground
                Self.waitingForBackground = []
                waiting.forEach { $0() }
            }
            self.execution = execution
            Self.activeExecution = execution
            execution.start(module: module, input: input)
        } catch { completion(.failure(error)) }
    }
    enum ExtensionError: Error, LocalizedError {
        case missingModule, hashMismatch, changed, disabled, communityDisabled, secretsMissing([String]), locationNotAllowed, revoked(String, String?), cancelled, timedOut, stopped, runtime(String)
        case needsNewerVolant(String, String)
        var errorDescription: String? {
            switch self {
            case .missingModule: return String(localized: "Extension module is missing, too large, or outside its folder.", comment: "Extension error")
            case .hashMismatch: return String(localized: "Extension module does not match its manifest hash.", comment: "Extension error")
            case .changed: return String(localized: "Extension changed. Refresh and review it before enabling.", comment: "Extension error")
            case .disabled: return String(localized: "Extension is disabled. Enable it before running.", comment: "Extension error")
            case .communityDisabled: return String(localized: "Community extensions are off. Allow them in Settings → Extensions.", comment: "Extension error")
            case .locationNotAllowed: return String(localized: "Allow this extension to use your approximate location to run it.", comment: "Extension error")
            case .secretsMissing(let titles):
                let names = titles.joined(separator: String(localized: " and ", comment: "Separator between access token names in an extension error, with its spaces"))
                return String(localized: "Add your \(names) to use this extension.", comment: "Extension error; the value names the missing access tokens")
            case .revoked(let name, let reason):
                if let reason { return String(localized: "\(name) was withdrawn from the extension catalog: \(reason) Update or uninstall it.", comment: "Extension error; the values are the extension name and the catalog's reason") }
                return String(localized: "\(name) was withdrawn from the extension catalog. Update or uninstall it.", comment: "Extension error; the value is the extension name")
            case .timedOut: return String(localized: "Extension exceeded its time limit.", comment: "Extension error")
            case .stopped: return String(localized: "Extension stopped or exceeded its time limit.", comment: "Extension error")
            case .cancelled: return String(localized: "The extension stopped for a newer search.", comment: "Extension error after a newer query replaced its run")
            case .runtime(let message): return message
            case .needsNewerVolant(let name, let version):
                return String(localized: "\(name) needs Volant \(version) or later. Update Volant to use it.", comment: "Extension error; the values are the extension name and a Volant version")
            }
        }
        static func isCancellation(_ error: Error) -> Bool {
            if case .cancelled? = error as? ExtensionError { return true }
            return false
        }
    }
}

/// One connection, one permission snapshot, one completion. No shared active manifest.
private final class ExtensionExecution: NSObject, VolantCapabilityClientProtocol {
    private let manifest: ExtensionManifest
    var extensionID: String { manifest.id }
    let configURL: URL
    let isCommunity: Bool
    private let onLog: (String) -> Void
    private let onActivity: (ExtensionActivity.Operation, ExtensionActivity.Outcome) -> Void
    private var completion: ((Result<String, Error>) -> Void)?
    private var connection: NSXPCConnection?
    private var deadline: DispatchWorkItem?
    init(manifest: ExtensionManifest, configURL: URL, isCommunity: Bool, onLog: @escaping (String) -> Void,
         onActivity: @escaping (ExtensionActivity.Operation, ExtensionActivity.Outcome) -> Void, completion: @escaping (Result<String, Error>) -> Void) {
        self.manifest = manifest; self.configURL = configURL; self.isCommunity = isCommunity; self.onLog = onLog; self.onActivity = onActivity
        self.completion = completion
    }
    private var approved: Bool {
        (!isCommunity || ExtensionApproval.communityAllowed(at: configURL)) && ExtensionApproval.enabled(manifest, at: configURL)
    }
    private var attempt = UUID()
    private var connectionAttempts = 0
    private var submitted = false
    func start(module: Data, input: String) {
        // launchd normally throttles rapid service restarts for up to ten seconds.
        armDeadline(15, error: .runtime(String(localized: "Extension service could not start. Try again.", comment: "Extension error")))
        connect(module: module, input: input)
    }
    private func armDeadline(_ seconds: Double, error: ExtensionManager.ExtensionError) {
        deadline?.cancel()
        let deadline = DispatchWorkItem { [weak self] in
            self?.finish(.failure(error))
        }
        self.deadline = deadline
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: deadline)
    }
    private func connect(module: Data, input: String) {
        guard completion != nil else { return }
        connectionAttempts += 1
        let token = UUID(); attempt = token
        let connection = NSXPCConnection(serviceName: "com.mysticcoders.volant.ExtensionHost")
        self.connection = connection
        connection.remoteObjectInterface = NSXPCInterface(with: VolantExtensionHostProtocol.self)
        connection.exportedInterface = NSXPCInterface(with: VolantCapabilityClientProtocol.self)
        connection.exportedObject = self
        let failure = { [weak self] in DispatchQueue.main.async {
            guard let self, self.completion != nil, self.attempt == token else { return }
            self.attempt = UUID()
            // Retry only service readiness. A submitted module is never replayed.
            if !self.submitted && self.connectionAttempts < 4 {
                self.clearConnection()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.connect(module: module, input: input) }
            } else {
                self.finish(.failure(ExtensionManager.ExtensionError.stopped))
            }
        } }
        connection.interruptionHandler = failure; connection.invalidationHandler = failure
        connection.resume()
        let proxy = connection.remoteObjectProxyWithErrorHandler { _ in failure() } as? VolantExtensionHostProtocol
        proxy?.prepare { [weak self] in DispatchQueue.main.async {
            guard let self, self.completion != nil, self.attempt == token else { return }
            guard self.approved else { self.finish(.failure(ExtensionManager.ExtensionError.disabled)); return }
            self.submitted = true
            self.armDeadline((self.manifest.timeoutSeconds ?? 2) + 1, error: .timedOut)
            let reply: (String?, String?) -> Void = { [weak self] output, error in
                DispatchQueue.main.async {
                    guard let self, self.attempt == token else { return }
                    guard self.approved else { self.finish(.failure(ExtensionManager.ExtensionError.disabled)); return }
                    if let error { self.finish(.failure(ExtensionManager.ExtensionError.runtime(error))) }
                    else if let output, output.utf8.count <= ExtensionLimits.maximumOutputBytes { self.finish(.success(output)) }
                    else { self.finish(.failure(ExtensionManager.ExtensionError.runtime(String(localized: "Invalid extension output.", comment: "Extension error")))) }
                }
            }
            if self.manifest.abiVersion == 2 {
                proxy?.runCommand(module: module, input: input, timeout: self.manifest.timeoutSeconds ?? 2, reply: reply)
            } else {
                proxy?.run(module: module, capabilities: self.manifest.capabilities, input: input, timeout: self.manifest.timeoutSeconds ?? 2, reply: reply)
            }
        } }
    }
    private func clearConnection() {
        connection?.invalidationHandler = nil; connection?.interruptionHandler = nil
        connection?.invalidate(); connection = nil
    }
    func finish(_ result: Result<String, Error>) {
        guard let completion else { return }
        self.completion = nil
        deadline?.cancel(); deadline = nil
        clearConnection()
        completion(result)
    }
    private func permitted(_ capability: String) -> Bool {
        completion != nil && manifest.capabilities.contains(capability) && approved
    }
    /// Each callback is recorded as activity: denied after the run ended or without the capability, failed
    /// when oversized, completed otherwise. The message and text themselves are never recorded.
    func log(_ message: String) {
        let fits = message.utf8.count <= 4096
        DispatchQueue.main.async {
            guard self.permitted("log") else { self.onActivity(.log, .denied); return }
            guard fits else { self.onActivity(.log, .failed); return }
            self.onLog(message)
            self.onActivity(.log, .completed)
        }
    }
    func clipboardWrite(_ text: String) {
        let fits = text.utf8.count <= 65_536
        DispatchQueue.main.async {
            guard self.permitted("clipboard.write") else { self.onActivity(.clipboardWrite, .denied); return }
            guard fits else { self.onActivity(.clipboardWrite, .failed); return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            self.onActivity(.clipboardWrite, .completed)
        }
    }
}

enum Integrity {
    static func sha256(_ data: Data) -> String { import_CryptoKit_sha256(data) }
}
