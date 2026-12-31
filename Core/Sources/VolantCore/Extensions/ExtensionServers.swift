import Foundation

/// A server the owner names for one extension, such as their Home Assistant (ADR 0019,
/// docs/extension-servers.md). The manifest declares it; the owner types its address when enabling the
/// extension or in Settings; planned URLs on that address's host and port are permitted for that
/// extension only. `readPaths` are exact paths on it that plan and render may POST to. A server with
/// `local` may also have a local address, used only on the home Wi-Fi networks the owner names (see
/// `ExtensionLocalServer`).
public struct ExtensionServer: Codable, Hashable {
    public var id: String
    public var title: String
    public var help: String?
    public var placeholder: String?
    public var readPaths: [String]?
    public var local: Bool?

    public init(id: String, title: String, help: String? = nil, placeholder: String? = nil, readPaths: [String]? = nil, local: Bool? = nil) {
        self.id = id; self.title = title; self.help = help; self.placeholder = placeholder; self.readPaths = readPaths; self.local = local
    }

    /// Whether the owner may give this server a local address as well.
    public var allowsLocal: Bool { local == true }

    public static let maximumPerExtension = 2
    public static let maximumReadPaths = 4
    public static let maximumReadPathLength = 100

    public var declaredReadPaths: [String] { readPaths ?? [] }

    /// A lowercase id like a secret's, a short title, help and placeholder, and at most four unique read
    /// paths.
    func isValid() -> Bool {
        (1...32).contains(id.count) && id.allSatisfy({ $0.isASCII && ($0.isLowercase || $0.isNumber || "-_".contains($0)) }) &&
            (1...60).contains(title.count) && !title.contains(where: \.isNewline) && (help?.count ?? 0) <= 200 &&
            (placeholder?.count ?? 0) <= 80 && declaredReadPaths.count <= Self.maximumReadPaths &&
            Set(declaredReadPaths).count == declaredReadPaths.count && declaredReadPaths.allSatisfy(Self.isValidReadPath)
    }

    /// An absolute path of printable ASCII without a query, fragment, percent escape, whitespace or `..`
    /// segment, such as `/api/template`.
    public static func isValidReadPath(_ path: String) -> Bool {
        (2...maximumReadPathLength).contains(path.count) && path.hasPrefix("/") &&
            path.allSatisfy { $0.isASCII && !$0.isWhitespace && ($0.asciiValue ?? 0) > 32 && ($0.asciiValue ?? 127) < 127 && !"?#%\\".contains($0) } &&
            !path.split(separator: "/").contains("..") && !path.split(separator: "/").contains(".")
    }
}

/// A server address: a scheme, a host and a port. A remote address is https on a host name; a local
/// address may also be http, on a local name or private IPv4 address only. Stored and shown without
/// the scheme's default port, such as `https://host` or `http://homeassistant.local:8123`.
public struct ExtensionOrigin: Hashable, Codable, Sendable {
    public let scheme: String
    public let host: String
    public let port: Int

    public init?(host: String, port: Int) {
        guard ExtensionNetwork.isValidHost(host), (1...65535).contains(port) else { return nil }
        self.scheme = "https"; self.host = host; self.port = port
    }

    private init(scheme: String, host: String, port: Int) { self.scheme = scheme; self.host = host; self.port = port }

    /// Whether this address is local: `.local` and `.home.arpa` names and private IPv4 addresses.
    public var isLocal: Bool { Self.isLocalHost(host) }

    /// The normalized address, without the scheme's default port.
    public var address: String { port == Self.defaultPort(scheme) ? "\(scheme)://\(host)" : "\(scheme)://\(host):\(port)" }

    private static func defaultPort(_ scheme: String) -> Int { scheme == "http" ? 80 : 443 }

    /// Parses a local address the owner typed: `http://` or `https://`, a `.local` or `.home.arpa` name or
    /// a private IPv4 address (10/8, 172.16/12, 192.168/16), an optional port and an optional trailing
    /// slash. Public names and addresses, IPv6, credentials, paths, queries and fragments are refused, so
    /// plain http can only ever reach this Mac's own network.
    public static func parseLocal(_ typed: String) -> ExtensionOrigin? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count <= 300, let components = URLComponents(string: text), let scheme = components.scheme?.lowercased(),
              ["http", "https"].contains(scheme), components.user == nil, components.password == nil, components.query == nil,
              components.fragment == nil, ["", "/"].contains(components.percentEncodedPath),
              let host = components.host?.lowercased(), isLocalHost(host) else { return nil }
        let port = components.port ?? defaultPort(scheme)
        guard (1...65535).contains(port) else { return nil }
        return ExtensionOrigin(scheme: scheme, host: host, port: port)
    }

    /// Parses an address Volant stored or the fetch helper received: a remote https address or a local one.
    public static func parseAny(_ text: String) -> ExtensionOrigin? { parse(text) ?? parseLocal(text) }

    /// A `.local` or `.home.arpa` host name, or a private IPv4 address.
    static func isLocalHost(_ host: String) -> Bool {
        let octets = host.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        if octets.count == 4, octets.allSatisfy({ ($0 ?? -1) >= 0 && ($0 ?? 256) <= 255 }),
           host.split(separator: ".").allSatisfy({ $0.count == String(Int($0) ?? -1).count }) {
            let values = octets.compactMap { $0 }
            return values[0] == 10 || (values[0] == 172 && (16...31).contains(values[1])) || (values[0] == 192 && values[1] == 168)
        }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard host.count <= 253, labels.allSatisfy({ (1...63).contains($0.count) && $0.first != "-" && $0.last != "-" &&
            $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") } }) else { return false }
        if host.hasSuffix(".home.arpa") { return labels.count >= 3 }
        return host.hasSuffix(".local") && labels.count >= 2
    }

    /// Parses an address the owner typed. Accepts `https://`, a host name and an optional port, and an
    /// optional trailing slash; lowercases the host and converts it to Punycode. Refuses other schemes,
    /// IP literals, `localhost`, credentials, any path, query or fragment.
    public static func parse(_ typed: String) -> ExtensionOrigin? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count <= 300, let components = URLComponents(string: text), components.scheme?.lowercased() == "https",
              components.user == nil, components.password == nil, components.query == nil, components.fragment == nil,
              ["", "/"].contains(components.percentEncodedPath),
              let rawHost = components.host, !rawHost.isEmpty else { return nil }
        let host = URL(string: "https://\(rawHost)")?.host(percentEncoded: true)?.lowercased() ?? rawHost.lowercased()
        return ExtensionOrigin(host: host, port: components.port ?? 443)
    }

    /// Whether `url` is on this scheme, host and port.
    func matches(_ components: URLComponents) -> Bool {
        guard let scheme = components.scheme?.lowercased() else { return false }
        return scheme == self.scheme && components.host?.lowercased() == host && (components.port ?? Self.defaultPort(scheme)) == port
    }
}

/// Where one extension may send requests in a run: its declared hosts the owner approved, and the
/// servers the owner gave an address for, with each server's read paths.
public struct ExtensionReach: Equatable {
    public struct Server: Equatable {
        public let id: String
        public let origin: ExtensionOrigin
        public let readPaths: Set<String>
        public init(id: String, origin: ExtensionOrigin, readPaths: Set<String>) { self.id = id; self.origin = origin; self.readPaths = readPaths }
    }

    public var hosts: Set<String>
    public var servers: [Server]

    public init(hosts: Set<String>, servers: [Server] = []) { self.hosts = hosts; self.servers = servers }

    public var isEmpty: Bool { hosts.isEmpty && servers.isEmpty }

    /// The configured servers as the module sees them: id to address.
    public var serverAddresses: [String: String]? {
        servers.isEmpty ? nil : Dictionary(uniqueKeysWithValues: servers.map { ($0.id, $0.origin.address) })
    }

    /// The server a URL is on, if any.
    func server(for components: URLComponents) -> Server? { servers.first { $0.origin.matches(components) } }

    /// The reach for `manifest` given the owner's approved hosts and server addresses. A server's local
    /// address is used instead of its remote one only when it allows one and the Mac is on one of the
    /// owner's home networks for it; a server with neither usable address is left out.
    public static func of(_ manifest: ExtensionManifest, approvedHosts: Set<String>, addresses: [String: String],
                          local: [String: ExtensionLocalServer] = [:], network: String? = nil) -> ExtensionReach {
        let servers = manifest.declaredServers.compactMap { server -> Server? in
            let home = local[server.id].flatMap { entry in
                server.allowsLocal && network.map(entry.networks.contains) == true ? ExtensionOrigin.parseLocal(entry.address) : nil
            }
            guard let origin = home ?? addresses[server.id].flatMap(ExtensionOrigin.parse) else { return nil }
            return Server(id: server.id, origin: origin, readPaths: Set(server.declaredReadPaths))
        }
        return ExtensionReach(hosts: Set(manifest.declaredHosts).intersection(approvedHosts), servers: servers)
    }

    /// The allowed-host list the fetch helper receives: host names, and server addresses as origins.
    public var helperAllowList: [String] { hosts.sorted() + servers.map(\.origin.address).sorted() }

    /// The reverse of `helperAllowList`, as the fetch helper rebuilds it. Server read paths don't matter
    /// there: the helper checks only where a request goes.
    public static func fromHelperAllowList(_ list: [String]) -> ExtensionReach {
        ExtensionReach(hosts: Set(list.filter(ExtensionNetwork.isValidHost)),
                       servers: list.compactMap(ExtensionOrigin.parseAny).map { Server(id: $0.address, origin: $0, readPaths: []) })
    }
}

/// The owner's server addresses, kept in config.json `extensionServers` as
/// `{extension id: {server id: address}}`. Per Mac, never synced, removed on uninstall. Writes patch only
/// that key, read the file fresh, and refuse when the extension's addresses changed since `expected`.
public enum ExtensionServerAddresses {
    public static let key = "extensionServers"

    public static func all(at url: URL) -> [String: [String: String]] {
        guard let data = try? Data(contentsOf: url), let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = object[key] as? [String: Any] else { return [:] }
        return raw.compactMapValues { value in
            (value as? [String: Any])?.compactMapValues { ($0 as? String).flatMap(ExtensionOrigin.parse)?.address }
        }
    }

    public static func addresses(for extensionID: String, at url: URL) -> [String: String] { all(at: url)[extensionID] ?? [:] }

    /// Saves one extension's addresses, normalized; an empty value removes that server's address.
    public static func save(_ addresses: [String: String], for extensionID: String, expected: [String: String], at url: URL) throws {
        try patch(at: url) { all in
            guard (all[extensionID] ?? [:]) == expected else { throw CocoaError(.fileWriteFileExists) }
            let normalized = addresses.compactMapValues { ExtensionOrigin.parse($0)?.address }
            all[extensionID] = normalized.isEmpty ? nil : normalized
        }
    }

    public static func forget(_ extensionID: String, at url: URL) throws {
        guard all(at: url)[extensionID] != nil else { return }
        try patch(at: url) { $0[extensionID] = nil }
    }

    private static func patch(at url: URL, _ change: (inout [String: [String: String]]) throws -> Void) throws {
        let data = try Data(contentsOf: url)
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw CocoaError(.fileReadCorruptFile) }
        var current = all(at: url)
        try change(&current)
        object[key] = current.isEmpty ? nil : current
        try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]).write(to: url, options: .atomic)
    }
}

/// A server's local address and the home Wi-Fi networks it is used on, by name. Kept in config.json
/// `extensionLocalServers` as `{extension id: {server id: {"address", "networks"}}}`: per Mac, never
/// synced, removed on uninstall. The network names are the owner's own choices; Volant never stores the
/// networks it sees.
public struct ExtensionLocalServer: Codable, Equatable, Sendable {
    public var address: String
    public var networks: [String]

    public init(address: String, networks: [String]) { self.address = address; self.networks = networks }

    public static let maximumNetworks = 8

    /// The entry with a normalized address and trimmed, unique network names, or nil when the address
    /// isn't a local one or no network name is usable. A Wi-Fi name is 1 to 32 bytes.
    public var normalized: ExtensionLocalServer? {
        guard let origin = ExtensionOrigin.parseLocal(address) else { return nil }
        var seen = Set<String>()
        let names = networks.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { (1...32).contains($0.utf8.count) && !$0.contains(where: \.isNewline) && seen.insert($0).inserted }
        guard !names.isEmpty, names.count <= Self.maximumNetworks else { return nil }
        return ExtensionLocalServer(address: origin.address, networks: names)
    }
}

/// The owner's local server addresses, in config.json `extensionLocalServers`. Writes patch only that key,
/// read the file fresh, and refuse when the extension's entries changed since `expected`.
public enum ExtensionLocalServers {
    public static let key = "extensionLocalServers"

    public static func all(at url: URL) -> [String: [String: ExtensionLocalServer]] {
        guard let data = try? Data(contentsOf: url), let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = object[key], let encoded = try? JSONSerialization.data(withJSONObject: raw),
              let decoded = try? JSONDecoder().decode([String: [String: ExtensionLocalServer]].self, from: encoded) else { return [:] }
        return decoded.mapValues { $0.compactMapValues(\.normalized) }
    }

    public static func servers(for extensionID: String, at url: URL) -> [String: ExtensionLocalServer] { all(at: url)[extensionID] ?? [:] }

    /// Saves one extension's local servers, normalized; an entry that doesn't normalize is removed.
    public static func save(_ servers: [String: ExtensionLocalServer], for extensionID: String,
                            expected: [String: ExtensionLocalServer], at url: URL) throws {
        let data = try Data(contentsOf: url)
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw CocoaError(.fileReadCorruptFile) }
        var current = all(at: url)
        guard (current[extensionID] ?? [:]) == expected else { throw CocoaError(.fileWriteFileExists) }
        let normalized = servers.compactMapValues(\.normalized)
        current[extensionID] = normalized.isEmpty ? nil : normalized
        object[key] = current.isEmpty ? nil : try JSONSerialization.jsonObject(with: JSONEncoder().encode(current))
        try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]).write(to: url, options: .atomic)
    }

    public static func forget(_ extensionID: String, at url: URL) throws {
        let current = servers(for: extensionID, at: url)
        guard !current.isEmpty else { return }
        try save([:], for: extensionID, expected: current, at: url)
    }
}
