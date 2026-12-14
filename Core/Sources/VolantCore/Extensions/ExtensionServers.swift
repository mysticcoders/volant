import Foundation

/// A server the owner names for one extension, such as their Home Assistant (ADR 0019,
/// docs/extension-servers.md). The manifest declares it; the owner types its address when enabling the
/// extension or in Settings; planned URLs on that address's host and port are permitted for that
/// extension only. `readPaths` are exact paths on it that plan and render may POST to.
public struct ExtensionServer: Codable, Hashable {
    public var id: String
    public var title: String
    public var help: String?
    public var placeholder: String?
    public var readPaths: [String]?

    public init(id: String, title: String, help: String? = nil, placeholder: String? = nil, readPaths: [String]? = nil) {
        self.id = id; self.title = title; self.help = help; self.placeholder = placeholder; self.readPaths = readPaths
    }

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

/// An https server address: a host name and a port. Stored and shown as `https://host` or
/// `https://host:port`.
public struct ExtensionOrigin: Hashable, Codable, Sendable {
    public let host: String
    public let port: Int

    public init?(host: String, port: Int) {
        guard ExtensionNetwork.isValidHost(host), (1...65535).contains(port) else { return nil }
        self.host = host; self.port = port
    }

    /// The normalized address, without the port when it is 443.
    public var address: String { port == 443 ? "https://\(host)" : "https://\(host):\(port)" }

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

    /// Whether `url` is https on this host and port.
    func matches(_ components: URLComponents) -> Bool {
        components.scheme == "https" && components.host?.lowercased() == host && (components.port ?? 443) == port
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

    /// The reach for `manifest` given the owner's approved hosts and server addresses.
    public static func of(_ manifest: ExtensionManifest, approvedHosts: Set<String>, addresses: [String: String]) -> ExtensionReach {
        let servers = manifest.declaredServers.compactMap { server -> Server? in
            guard let origin = addresses[server.id].flatMap(ExtensionOrigin.parse) else { return nil }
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
                       servers: list.compactMap(ExtensionOrigin.parse).map { Server(id: $0.address, origin: $0, readPaths: []) })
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
