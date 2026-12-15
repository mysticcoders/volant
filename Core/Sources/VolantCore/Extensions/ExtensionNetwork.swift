import Foundation

/// Network extensions never touch the network themselves. A run has two phases, each a separate,
/// ordinary invocation of the module with a JSON request as its input:
///
/// 1. `plan`: the module receives the query and returns `{"fetch": [url, …]}`, optionally with a
///    `state` string for the render that follows.
/// 2. `render`: Volant fetches the permitted URLs through its fetch helper and runs the module again
///    with the responses, the current time and that `state`; the module returns `{"items": […]}`. A
///    render may instead return another `{"fetch", "state"}`, for a lookup that needs one answer before
///    it can ask the next question, up to `maximumRounds` fetches in one run.
///
/// A URL is permitted only when it is https on the default port, carries no credentials, and its host
/// is one the manifest declares and the owner approved. Every request also says which measurement
/// system the owner uses. The plan, responses and items pass through `ExtensionLimits`.
public enum ExtensionNetwork {
    public static let maximumHosts = 8
    public static let maximumFetches = 4
    public static let maximumResponseBytes = 512 * 1024
    public static let maximumRounds = 3
    public static let maximumStateBytes = 4096
    public static let maximumItems = 100
    public static let maximumURLLength = 2048

    /// An exact, lowercase DNS hostname with at least two labels: no scheme, port, path, wildcard or IP literal.
    public static func isValidHost(_ host: String) -> Bool {
        guard (4...253).contains(host.count), host == host.lowercased() else { return false }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.last?.allSatisfy(\.isLetter) == true else { return false }
        return labels.allSatisfy { label in
            (1...63).contains(label.count) && label.first != "-" && label.last != "-" &&
                label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
    }

    /// The URL a plan asked for, if Volant may fetch it for an extension allowed to reach `hosts`.
    public static func permittedURL(_ string: String, hosts: Set<String>) -> URL? {
        permittedURL(string, reach: ExtensionReach(hosts: hosts))
    }

    /// The URL, if it has no credentials or fragment and is either https on the default port to an
    /// approved host, or on the scheme, host and port of one of the owner's servers for this extension.
    /// Plain http is possible only to a server's local address on a home network.
    public static func permittedURL(_ string: String, reach: ExtensionReach) -> URL? {
        guard string.count <= maximumURLLength, let components = URLComponents(string: string),
              components.user == nil, components.password == nil, components.fragment == nil,
              let host = components.host?.lowercased(), let url = components.url else { return nil }
        if components.scheme == "https" && (components.port == nil || components.port == 443) && reach.hosts.contains(host) { return url }
        return reach.server(for: components) == nil ? nil : url
    }

    /// The URLs from a plan's output, in order. Throws when the plan is malformed, asks for too many
    /// URLs, or names any URL outside `hosts`, rather than silently dropping it.
    public static func plannedURLs(from output: String, hosts: Set<String>) throws -> [URL] {
        try plannedFetch(from: output, hosts: hosts).urls
    }

    /// One round of fetching: the permitted requests and the state to hand the render that follows.
    /// Requests are GETs, apart from POSTs to a server's declared read paths.
    public struct Fetch: Equatable {
        public let requests: [ExtensionRequest]
        public let state: String?
        public var urls: [URL] { requests.map(\.url) }
    }

    /// The URLs and state from a plan, or from a render that asks for another round. A state longer
    /// than `maximumStateBytes` makes the whole plan malformed.
    public static func plannedFetch(from output: String, hosts: Set<String>) throws -> Fetch {
        try plannedFetch(from: output, reach: ExtensionReach(hosts: hosts))
    }

    /// A plan's requests for an extension's reach. Each entry is a URL to GET, or an object
    /// `{"url", "method", "json"}`: GET anywhere permitted, or POST with a JSON body of at most 64 KiB
    /// only to one of a server's `readPaths` with no query. Any other entry makes the whole plan malformed.
    public static func plannedFetch(from output: String, reach: ExtensionReach) throws -> Fetch {
        guard let data = output.data(using: .utf8), let plan = try? JSONDecoder().decode(Plan.self, from: data),
              (plan.state?.utf8.count ?? 0) <= maximumStateBytes else {
            throw ExtensionNetworkError.malformedPlan
        }
        guard plan.fetch.count <= maximumFetches else { throw ExtensionNetworkError.tooManyFetches }
        let requests = try plan.fetch.map { entry -> ExtensionRequest in
            guard let url = permittedURL(entry.url, reach: reach) else { throw ExtensionNetworkError.hostNotAllowed(entry.url) }
            switch entry.method {
            case "GET":
                guard entry.json == nil else { throw ExtensionNetworkError.malformedPlan }
                return ExtensionRequest(url: url)
            case "POST":
                guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false), components.query == nil,
                      let server = reach.server(for: components), server.readPaths.contains(components.percentEncodedPath) else {
                    throw ExtensionNetworkError.malformedPlan
                }
                let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
                let body = try entry.json.map { try encoder.encode($0) }
                guard (body?.count ?? 0) <= ExtensionRequest.maximumBodyBytes else { throw ExtensionNetworkError.malformedPlan }
                return ExtensionRequest(url: url, method: "POST", body: body)
            default:
                throw ExtensionNetworkError.malformedPlan
            }
        }
        return Fetch(requests: requests, state: plan.state)
    }

    /// "us" when the owner's system uses US customary units, otherwise "metric". The United Kingdom's
    /// mixed system reads as metric, since its weather and most measures are.
    public static func units(for locale: Locale = .current) -> String {
        locale.measurementSystem == .us ? "us" : "metric"
    }

    /// The JSON a module receives. `responses` is absent in the plan phase. Extensions that use
    /// storage also get their saved object, and the `action` and `opened` phases name the row and action.
    /// An extension with `filters` gets the one chosen in the launcher's dropdown as `filter`, and one
    /// allowed the clipboard gets its text as `clipboard`, and one allowed `local-time` its UTC offset and
    /// first weekday as `localTime`. A text extension's single request is `run`.
    public static func request(phase: String, query: String, now: Date, responses: [Response]? = nil,
                               storage: JSONValue? = nil, action: String? = nil, item: ExtensionItem? = nil,
                               state: String? = nil, units: String = units(), location: ExtensionLocation? = nil,
                               filter: String? = nil, preferences: [String: JSONValue]? = nil, clipboard: String? = nil,
                               servers: [String: String]? = nil, localTime: ExtensionLocalTime? = nil) throws -> String {
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        let body = Request(phase: phase, query: query, now: Int(now.timeIntervalSince1970), responses: responses,
                           storage: storage, action: action, item: item, state: state, units: units, location: location, filter: filter,
                           preferences: preferences.flatMap { $0.isEmpty ? nil : $0 }, clipboard: clipboard,
                           servers: servers.flatMap { $0.isEmpty ? nil : $0 }, localTime: localTime)
        return String(decoding: try encoder.encode(body), as: UTF8.self)
    }

    /// A reply that may carry rows, a text extension's result, data to save, a short confirmation, or
    /// several of these. Missing parts are nil; a reply with none of them, or that is not JSON, is malformed.
    public struct Reply: Equatable {
        public var items: [ExtensionItem]?
        public var storage: JSONValue?
        public var notice: String?
        public var text: String?
    }

    /// The longest confirmation Volant shows, such as "Completed “Ship 0.3.3”".
    public static let maximumNoticeLength = 120

    public static func reply(from output: String, appLinks: Set<String> = [], copyHosts: Set<String>? = nil,
                             imageHosts: Set<String>? = nil) throws -> Reply {
        guard let data = output.data(using: .utf8), let raw = try? JSONDecoder().decode(RawReply.self, from: data) else {
            throw ExtensionNetworkError.malformedItems
        }
        let notice = raw.notice.map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maximumNoticeLength)) }.flatMap { $0.isEmpty ? nil : $0 }
        guard raw.items != nil || raw.storage != nil || notice != nil || raw.text != nil else { throw ExtensionNetworkError.malformedItems }
        let items = raw.items.map { Array($0.prefix(maximumItems)).compactMap { $0.sanitized(appLinks: appLinks, copyHosts: copyHosts, imageHosts: imageHosts) } }
        return Reply(items: items, storage: raw.storage, notice: notice, text: raw.text)
    }

    /// A reply sanitized for `manifest`: links limited to its declared app links, and rows' copies and
    /// images kept only when it declares `clipboard-write` and `row-images`.
    public static func reply(from output: String, for manifest: ExtensionManifest) throws -> Reply {
        try reply(from: output, appLinks: Set(manifest.declaredAppLinks), copyHosts: manifest.rowCopyHosts, imageHosts: manifest.rowImageHosts)
    }

    /// The rows a render returned, trimmed to the launcher's limits. Links other than http, https and the
    /// manifest's declared `appLinks` schemes are dropped, so a row can never open anything else. A row's
    /// `copy` is kept only when `copyHosts` is given, which it is for a manifest declaring `clipboard-write`,
    /// and its `image` only when `imageHosts` is, for a manifest declaring `row-images`.
    public static func items(from output: String, appLinks: Set<String> = [], copyHosts: Set<String>? = nil,
                             imageHosts: Set<String>? = nil) throws -> [ExtensionItem] {
        guard let data = output.data(using: .utf8), let list = try? JSONDecoder().decode(ItemList.self, from: data) else {
            throw ExtensionNetworkError.malformedItems
        }
        return list.items.prefix(maximumItems).compactMap { $0.sanitized(appLinks: appLinks, copyHosts: copyHosts, imageHosts: imageHosts) }
    }

    private struct Plan: Decodable { let fetch: [PlanEntry]; let state: String? }

    /// A plan's fetch entry: a bare URL string, which is a GET, or an object with a method and JSON body.
    private struct PlanEntry: Decodable {
        let url: String
        let method: String
        let json: JSONValue?

        init(from decoder: Decoder) throws {
            if let url = try? decoder.singleValueContainer().decode(String.self) {
                self.url = url; method = "GET"; json = nil
                return
            }
            let container = try decoder.container(keyedBy: CodingKeys.self)
            url = try container.decode(String.self, forKey: .url)
            method = try container.decodeIfPresent(String.self, forKey: .method) ?? "GET"
            json = try container.decodeIfPresent(JSONValue.self, forKey: .json)
        }

        private enum CodingKeys: String, CodingKey { case url, method, json }
    }
    private struct ItemList: Decodable { let items: [ExtensionItem] }
    private struct RawReply: Decodable { let items: [ExtensionItem]?; let storage: JSONValue?; let notice: String?; let text: String? }
    private struct Request: Encodable {
        let phase: String
        let query: String
        let now: Int
        let responses: [Response]?
        let storage: JSONValue?
        let action: String?
        let item: ExtensionItem?
        let state: String?
        let units: String
        let location: ExtensionLocation?
        let filter: String?
        let preferences: [String: JSONValue]?
        let clipboard: String?
        let servers: [String: String]?
        let localTime: ExtensionLocalTime?
    }

    /// One fetched URL as the module sees it. A failed fetch has status 0 and an empty body.
    public struct Response: Codable, Equatable {
        public let url: String
        public let status: Int
        public let body: String
        public init(url: String, status: Int, body: String) { self.url = url; self.status = status; self.body = body }
    }
}

/// One row a list extension returns: Return opens `url`, Command-Return opens `secondaryURL`. A row
/// may offer `actions` in its Actions menu, and `onOpen` asks Volant to tell the extension after Return
/// opens the link; both run the module again with its saved data, never fetching.
public struct ExtensionItem: Codable, Hashable {
    public var title: String
    public var subtitle: String?
    public var url: String?
    public var secondaryURL: String?
    public var secondaryTitle: String?
    public var actions: [ExtensionItemAction]?
    public var onOpen: Bool?
    /// An action id that Return runs instead of opening `url`, such as adding the typed text as a task.
    public var primaryAction: String?
    /// A row icon chosen from `ExtensionItemSymbol`, which Volant draws itself; the extension's own
    /// icon shows when it is absent or unknown.
    public var symbol: String?
    /// Up to three short facts shown at the row's end in place of the extension's name, such as points
    /// and comments (see `ExtensionItemBadge`).
    public var badges: [ExtensionItemBadge]?
    /// Text or a downloadable image the row copies when the owner chooses it (see `ExtensionItemCopy`),
    /// kept only for an extension that declares `clipboard-write`.
    public var copy: ExtensionItemCopy?
    /// A picture from one of the extension's hosts shown in place of its icon (see `ExtensionItemImage`),
    /// kept only for an extension that declares `row-images`.
    public var image: ExtensionItemImage?
    /// A weather forecast the launcher draws as a card in place of the row (see `ExtensionItemForecast`).
    public var forecast: ExtensionItemForecast?
    /// How the row reads at a glance (see `ExtensionItemTone`), such as `positive` for a service that's up;
    /// an unknown tone is dropped.
    public var tone: String?
    /// How far along something is, from 0 to 1, such as how much of the year has passed. The launcher draws
    /// it as a short bar before the row's badges and a stats widget as a ring; values outside 0...1 are clamped.
    public var progress: Double?
    /// Progress as boxes, one per unit, such as the days of the year (see `ProgressBoxes`), drawn in place
    /// of the bar and, in a widget whose template is `boxes`, as the figure's grid.
    public var boxes: ProgressBoxes?

    public init(title: String, subtitle: String? = nil, url: String? = nil, secondaryURL: String? = nil, secondaryTitle: String? = nil,
                actions: [ExtensionItemAction]? = nil, onOpen: Bool? = nil, primaryAction: String? = nil, symbol: String? = nil,
                badges: [ExtensionItemBadge]? = nil, copy: ExtensionItemCopy? = nil, image: ExtensionItemImage? = nil,
                forecast: ExtensionItemForecast? = nil, tone: String? = nil, progress: Double? = nil, boxes: ProgressBoxes? = nil) {
        self.boxes = boxes
        self.tone = tone
        self.progress = progress
        self.title = title; self.subtitle = subtitle; self.url = url; self.secondaryURL = secondaryURL; self.secondaryTitle = secondaryTitle
        self.actions = actions; self.onOpen = onOpen; self.primaryAction = primaryAction; self.symbol = symbol; self.badges = badges
        self.copy = copy; self.image = image; self.forecast = forecast
    }

    /// Trims text to display limits and drops links that are not http or https, or a scheme from
    /// `appLinks`, the manifest's declared app links. A row without a title is dropped. Its `copy` survives
    /// only when `copyHosts`, the declared hosts of a manifest with `clipboard-write`, is given, and its
    /// `image` only when `imageHosts`, those of a manifest with `row-images`, is.
    func sanitized(appLinks: Set<String> = [], copyHosts: Set<String>? = nil, imageHosts: Set<String>? = nil) -> ExtensionItem? {
        let title = String(title.prefix(300)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        func link(_ value: String?) -> String? {
            guard let value, value.count <= ExtensionNetwork.maximumURLLength, let url = URL(string: value),
                  let scheme = url.scheme?.lowercased() else { return nil }
            if ["http", "https"].contains(scheme) { return url.host == nil ? nil : value }
            return appLinks.contains(scheme) && ExtensionManifest.isAllowedAppLink(scheme) ? value : nil
        }
        let secondary = link(secondaryURL)
        var seen = Set<String>()
        let unique = (actions ?? []).compactMap { $0.sanitized() }.filter { seen.insert($0.id).inserted }.prefix(ExtensionItemAction.maximumPerItem)
        let badges = (badges ?? []).compactMap { $0.sanitized() }.prefix(ExtensionItemBadge.maximumPerItem)
        return ExtensionItem(title: title, subtitle: subtitle.map { String($0.prefix(300)) }, url: link(url),
                             secondaryURL: secondary, secondaryTitle: secondary == nil ? nil : secondaryTitle.map { String($0.prefix(40)) },
                             actions: unique.isEmpty ? nil : Array(unique), onOpen: onOpen == true ? true : nil,
                             primaryAction: primaryAction.flatMap { ExtensionItemAction(id: $0, title: $0).sanitized()?.id },
                             symbol: symbol.flatMap(ExtensionItemSymbol.init(rawValue:))?.rawValue,
                             badges: badges.isEmpty ? nil : Array(badges),
                             copy: copyHosts.flatMap { hosts in copy?.sanitized(hosts: hosts) },
                             image: imageHosts.flatMap { hosts in image?.sanitized(hosts: hosts) },
                             forecast: forecast?.sanitized(), tone: tone.flatMap(ExtensionItemTone.init(rawValue:))?.rawValue,
                             progress: progress.flatMap { $0.isFinite ? min(1, max(0, $0)) : nil }, boxes: boxes?.sanitized())
    }
}

/// An action a row offers in its Actions menu, such as Pin Story. `id` is what the module receives.
public struct ExtensionItemAction: Codable, Hashable {
    public static let maximumPerItem = 6
    public var id: String
    public var title: String
    public init(id: String, title: String) { self.id = id; self.title = title }

    /// Lowercase ASCII identifiers of at most 32 characters and titles of at most 40; others are dropped.
    func sanitized() -> ExtensionItemAction? {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...32).contains(id.count), id.allSatisfy({ $0.isASCII && ($0.isLowercase || $0.isNumber || "-_.".contains($0)) }),
              (1...40).contains(title.count) else { return nil }
        return ExtensionItemAction(id: id, title: title)
    }
}

public enum ExtensionNetworkError: Error, LocalizedError, Equatable {
    case malformedPlan, tooManyFetches, tooManyRounds, hostNotAllowed(String), malformedItems, hostsNotApproved([String])
    public var errorDescription: String? {
        switch self {
        case .malformedPlan: return String(localized: "Extension returned an invalid fetch plan.", table: "Core", comment: "Extension error")
        case .tooManyFetches:
            return String(localized: "Extension asked for more than \(ExtensionNetwork.maximumFetches, specifier: "%lld") URLs.", table: "Core",
                          comment: "Extension error; the number is the most URLs one run may fetch")
        case .tooManyRounds:
            return String(localized: "Extension kept asking for more pages after \(ExtensionNetwork.maximumRounds, specifier: "%lld") rounds.", table: "Core",
                          comment: "Extension error; the number is the most fetch rounds one run may take")
        case .hostNotAllowed(let url):
            return String(localized: "Extension asked for a URL it is not allowed to reach: \(url, format: .verbatim)", table: "Core", comment: "Extension error; ends with the URL")
        case .malformedItems: return String(localized: "Extension returned an invalid list.", table: "Core", comment: "Extension error")
        case .hostsNotApproved(let hosts):
            return String(localized: "Allow access to \(hosts, format: .list(type: .and)) to use this extension.", table: "Core",
                          comment: "Extension error; the list names the web hosts the extension needs")
        }
    }
}

/// Hosts the owner allowed network extensions to reach, kept as `extensionHosts` in config.json. A host
/// is shared: removing it affects every extension that declares it. Writes patch only that key and
/// preserve every other field. The list is per Mac and is not synced through iCloud.
public enum ExtensionHostApprovals {
    public static let key = "extensionHosts"

    public static func approved(at url: URL) -> Set<String> {
        guard let object = try? read(url), let hosts = object[key] as? [String] else { return [] }
        return Set(hosts.filter(ExtensionNetwork.isValidHost))
    }

    public static func missing(_ manifest: ExtensionManifest, at url: URL) -> [String] {
        let approved = approved(at: url)
        return manifest.declaredHosts.filter { !approved.contains($0) }
    }

    public static func approve(_ hosts: [String], at url: URL) throws {
        try write(at: url) { $0.union(hosts.filter(ExtensionNetwork.isValidHost)) }
    }

    public static func remove(_ host: String, at url: URL) throws {
        try write(at: url) { $0.subtracting([host]) }
    }

    /// After an extension is removed, drops hosts it declared that no remaining extension declares.
    /// Hosts the removed extension did not declare are left alone.
    @discardableResult
    public static func pruneAfterRemoving(_ removed: ExtensionManifest, remaining: [ExtensionManifest], at url: URL) throws -> [String] {
        let stillUsed = Set(remaining.flatMap(\.declaredHosts))
        let orphaned = removed.declaredHosts.filter { !stillUsed.contains($0) && approved(at: url).contains($0) }
        if !orphaned.isEmpty { try write(at: url) { $0.subtracting(orphaned) } }
        return orphaned
    }

    private static func write(at url: URL, _ change: (Set<String>) -> Set<String>) throws {
        var object = try read(url)
        let current = Set((object[key] as? [String] ?? []).filter(ExtensionNetwork.isValidHost))
        object[key] = change(current).sorted()
        try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]).write(to: url, options: .atomic)
    }

    private static func read(_ url: URL) throws -> [String: Any] {
        guard let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any],
              object[key] == nil || object[key] is [String] else { throw CocoaError(.fileReadCorruptFile) }
        return object
    }
}

/// What the app asks the sandboxed fetch helper to do. The helper re-checks every URL against
/// `allowedHosts`, refuses redirects, sends no cookies and stops reading past `maximumBytes`. `request`
/// sends GET, or POST with a JSON body, with only the headers `ExtensionRequest.isAllowed` accepts, which
/// are those an extension's declared secrets add. `fetchCatalogFile` reads only the fixed extension
/// catalog paths that `ExtensionCatalog.url(for:)` accepts. `rowImage` GETs a row's image under the same
/// URL rules, at most `ExtensionItemImage.maximumDownloadBytes`, decodes a raster image inside the helper,
/// and replies with a PNG thumbnail it drew itself, never the downloaded bytes. A download that is SVG
/// markup is not drawn there: the reply's `isSVG` is true, with the markup when it passes
/// `ExtensionSVGPreview.check` (for Volant to hand, unread, to the extension helper to draw) and no data
/// when it does not.
@objc public protocol VolantFetchHostProtocol {
    func request(url: String, method: String, body: Data?, headers: [String: String], allowedHosts: [String], maximumBytes: Int,
                 reply: @escaping (Data?, Int, String?) -> Void)
    func fetchCatalogFile(path: String, maximumBytes: Int, reply: @escaping (Data?, Int, String?) -> Void)
    func rowImage(url: String, headers: [String: String], allowedHosts: [String], reply: @escaping (Data?, Bool, Int, String?) -> Void)
}
