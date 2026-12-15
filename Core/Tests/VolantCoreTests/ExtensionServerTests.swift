import Foundation
import XCTest
@testable import VolantCore

/// Servers the owner names for an extension: manifest rules, address parsing, where requests may go,
/// read POSTs in plans, and the stored addresses (ADR 0019).
final class ExtensionServerTests: XCTestCase {
    private let home = ExtensionServer(id: "home", title: "Home Assistant address", placeholder: "https://abcd.ui.nabu.casa", readPaths: ["/api/template"])

    private func manifest(servers: [ExtensionServer]? = nil, secrets: [ExtensionSecret]? = nil, hosts: [String]? = nil,
                          output: String? = "items") -> ExtensionManifest {
        ExtensionManifest(id: "community.volant.homeassistant", name: "Home Assistant", version: "0.1.0", module: "ha.wasm", capabilities: [],
                          sha256: String(repeating: "a", count: 64), hosts: hosts, output: output, secrets: secrets, servers: servers)
    }

    private func reach(_ address: String = "https://ha.example.com:8123", hosts: Set<String> = []) -> ExtensionReach {
        ExtensionReach.of(manifest(servers: [home], hosts: hosts.isEmpty ? nil : Array(hosts)), approvedHosts: hosts, addresses: ["home": address])
    }

    // MARK: Manifest

    func testServersAndServerBoundSecretsValidate() throws {
        let token = ExtensionSecret(id: "token", title: "Long-lived access token", server: "home", header: "Authorization", prefix: "Bearer ")
        XCTAssertNoThrow(try manifest(servers: [home], secrets: [token]).validate())
        XCTAssertThrowsError(try manifest(servers: [home], output: nil).validate(), "servers need a list extension")
        XCTAssertThrowsError(try manifest(servers: [home, home]).validate(), "server ids are unique")
        let three = ["a", "b", "c"].map { ExtensionServer(id: $0, title: "Server \($0)") }
        XCTAssertThrowsError(try manifest(servers: three).validate(), "at most two servers")
        let unbound = ExtensionSecret(id: "token", title: "Token", server: "other", header: "Authorization")
        XCTAssertThrowsError(try manifest(servers: [home], secrets: [unbound]).validate(), "a secret's server must be declared")
        let both = ExtensionSecret(id: "token", title: "Token", host: "api.example.com", server: "home", header: "Authorization")
        XCTAssertThrowsError(try manifest(servers: [home], secrets: [both], hosts: ["api.example.com"]).validate(), "a secret binds to a host or a server, not both")
        let twice = [token, ExtensionSecret(id: "other", title: "Other", server: "home", header: "X-API-Key")]
        XCTAssertThrowsError(try manifest(servers: [home], secrets: twice).validate(), "one secret per server")
    }

    func testReadPathsAreExactSafePaths() {
        XCTAssertTrue(ExtensionServer.isValidReadPath("/api/template"))
        for path in ["api/template", "/", "/api/template?x=1", "/api/../services", "/api/./template", "/api/%2e", "/api/tem plate", "/a#b", "/a\\b"] {
            XCTAssertFalse(ExtensionServer.isValidReadPath(path), path)
        }
        XCTAssertFalse(ExtensionServer(id: "home", title: "Home", readPaths: ["/a", "/a"]).isValid(), "read paths are unique")
        XCTAssertFalse(ExtensionServer(id: "home", title: "Home", readPaths: ["/a", "/b", "/c", "/d", "/e"]).isValid(), "at most four read paths")
    }

    func testAnUpdateMayNotAddServersOrReadPaths() {
        let before = manifest(servers: [home])
        XCTAssertTrue(manifest(servers: [ExtensionServer(id: "home", title: "Renamed", readPaths: ["/api/template"])]).requestsNoMoreThan(before),
                      "a new title asks for nothing more")
        XCTAssertFalse(manifest(servers: [ExtensionServer(id: "home", title: "Home", readPaths: ["/api/template", "/api/states"])]).requestsNoMoreThan(before))
        XCTAssertFalse(manifest(servers: [home, ExtensionServer(id: "second", title: "Second")]).requestsNoMoreThan(before))
        XCTAssertFalse(manifest(servers: [home]).requestsNoMoreThan(manifest()))
    }

    // MARK: Addresses

    func testOwnerAddressesAreHttpsHostNamesWithAnOptionalPort() {
        XCTAssertEqual(ExtensionOrigin.parse("https://abcd.ui.nabu.casa")?.address, "https://abcd.ui.nabu.casa")
        XCTAssertEqual(ExtensionOrigin.parse("  https://HA.Example.com:8123/ ")?.address, "https://ha.example.com:8123")
        XCTAssertEqual(ExtensionOrigin.parse("https://ha.example.com:443")?.address, "https://ha.example.com")
        for refused in ["http://ha.example.com", "ha.example.com", "https://192.168.1.10:8123", "https://[::1]:8123", "https://localhost:8123",
                        "https://homeassistant.local:8123/lovelace", "https://user:pass@ha.example.com", "https://ha.example.com/?a=1",
                        "https://ha.example.com/#x", "https://ha.example.com:0", "ftp://ha.example.com", ""] {
            XCTAssertNil(ExtensionOrigin.parse(refused), refused)
        }
    }

    // MARK: Where requests go

    func testURLsOnTheOwnersServerArePermittedOnItsPortOnly() {
        let reach = reach()
        XCTAssertNotNil(ExtensionNetwork.permittedURL("https://ha.example.com:8123/api/states", reach: reach))
        XCTAssertNotNil(ExtensionNetwork.permittedURL("https://ha.example.com:8123/history?entity_id=light.kitchen", reach: reach))
        XCTAssertNil(ExtensionNetwork.permittedURL("https://ha.example.com/api/states", reach: reach), "the default port is another origin")
        XCTAssertNil(ExtensionNetwork.permittedURL("http://ha.example.com:8123/api/states", reach: reach))
        XCTAssertNil(ExtensionNetwork.permittedURL("https://evil.example.com:8123/api/states", reach: reach))
        let unset = ExtensionReach.of(manifest(servers: [home]), approvedHosts: [], addresses: [:])
        XCTAssertNil(ExtensionNetwork.permittedURL("https://ha.example.com:8123/api/states", reach: unset), "no address, no reach")
        XCTAssertEqual(reach.serverAddresses, ["home": "https://ha.example.com:8123"])
    }

    func testHelperAllowListCarriesServersAsOrigins() {
        let reach = reach(hosts: ["api.example.com"])
        XCTAssertEqual(reach.helperAllowList, ["api.example.com", "https://ha.example.com:8123"])
        let rebuilt = ExtensionReach.fromHelperAllowList(reach.helperAllowList)
        XCTAssertNotNil(ExtensionNetwork.permittedURL("https://ha.example.com:8123/api/template", reach: rebuilt))
        XCTAssertNotNil(ExtensionNetwork.permittedURL("https://api.example.com/x", reach: rebuilt))
        XCTAssertNil(ExtensionNetwork.permittedURL("https://ha.example.com/api/template", reach: rebuilt))
    }

    func testPlansMayPostOnlyToAServersReadPaths() throws {
        let reach = reach()
        let plan = #"{"fetch":[{"url":"https://ha.example.com:8123/api/template","method":"POST","json":{"template":"{{ 1 }}"}},"https://ha.example.com:8123/api/config"],"state":"s"}"#
        let fetch = try ExtensionNetwork.plannedFetch(from: plan, reach: reach)
        XCTAssertEqual(fetch.requests.map(\.method), ["POST", "GET"])
        XCTAssertEqual(fetch.requests.first?.body, Data(#"{"template":"{{ 1 }}"}"#.utf8))
        XCTAssertEqual(fetch.state, "s")
        for refused in [#"{"fetch":[{"url":"https://ha.example.com:8123/api/services/light/turn_on","method":"POST","json":{}}]}"#,
                        #"{"fetch":[{"url":"https://ha.example.com:8123/api/template?x=1","method":"POST","json":{}}]}"#,
                        #"{"fetch":[{"url":"https://ha.example.com:8123/api/template","method":"DELETE"}]}"#,
                        #"{"fetch":[{"url":"https://ha.example.com:8123/api/config","method":"GET","json":{}}]}"#] {
            XCTAssertThrowsError(try ExtensionNetwork.plannedFetch(from: refused, reach: reach), refused)
        }
        let big = String(repeating: "x", count: ExtensionRequest.maximumBodyBytes)
        XCTAssertThrowsError(try ExtensionNetwork.plannedFetch(from: #"{"fetch":[{"url":"https://ha.example.com:8123/api/template","method":"POST","json":{"t":"\#(big)"}}]}"#, reach: reach))
        XCTAssertEqual(try ExtensionNetwork.plannedURLs(from: #"{"fetch":["https://api.example.com/a"]}"#, hosts: ["api.example.com"]).count, 1,
                       "plain string plans still work")
    }

    func testActionsMayPostToAnyPathOnTheServer() throws {
        let output = #"{"fetch":[{"url":"https://ha.example.com:8123/api/services/homeassistant/toggle","method":"POST","json":{"entity_id":"light.kitchen"}}]}"#
        let submitted = try ExtensionNetwork.submissions(from: output, reach: reach())
        XCTAssertEqual(submitted.requests.first?.url.path, "/api/services/homeassistant/toggle")
        XCTAssertThrowsError(try ExtensionNetwork.submissions(from: output, reach: reach("https://other.example.com")))
    }

    func testRequestsCarryTheServers() throws {
        let request = try ExtensionNetwork.request(phase: "plan", query: "", now: Date(timeIntervalSince1970: 0), units: "metric",
                                                   servers: ["home": "https://ha.example.com:8123"])
        XCTAssertTrue(request.contains(#""servers":{"home":"https:\/\/ha.example.com:8123"}"#), request)
        XCTAssertFalse(try ExtensionNetwork.request(phase: "plan", query: "", now: Date(), servers: [:]).contains("servers"))
    }

    // MARK: Local addresses

    func testLocalAddressesReachOnlyThisMacsNetwork() {
        XCTAssertEqual(ExtensionOrigin.parseLocal("http://HomeAssistant.local:8123/")?.address, "http://homeassistant.local:8123")
        XCTAssertEqual(ExtensionOrigin.parseLocal("http://192.168.1.10:8123")?.address, "http://192.168.1.10:8123")
        XCTAssertEqual(ExtensionOrigin.parseLocal("https://ha.home.arpa")?.address, "https://ha.home.arpa")
        XCTAssertEqual(ExtensionOrigin.parseLocal("http://10.0.0.5")?.address, "http://10.0.0.5")
        XCTAssertEqual(ExtensionOrigin.parseLocal("http://172.20.1.2:80")?.address, "http://172.20.1.2")
        for refused in ["http://ha.example.com:8123", "http://8.8.8.8", "http://172.32.0.1", "http://192.169.1.1", "http://127.0.0.1:8123",
                        "http://localhost:8123", "http://homeassistant", "http://[fd00::1]:8123", "http://192.168.01.10",
                        "http://homeassistant.local:8123/lovelace", "http://user:pw@homeassistant.local", "ftp://homeassistant.local",
                        "http://home.arpa", "http://169.254.1.1"] {
            XCTAssertNil(ExtensionOrigin.parseLocal(refused), refused)
        }
        XCTAssertNil(ExtensionOrigin.parse("http://homeassistant.local:8123"), "a remote address is never plain http")
    }

    func testTheLocalAddressIsUsedOnlyOnAHomeNetwork() {
        let localHome = ExtensionServer(id: "home", title: "Home Assistant address", readPaths: ["/api/template"], local: true)
        let manifest = manifest(servers: [localHome])
        let local = ["home": ExtensionLocalServer(address: "http://homeassistant.local:8123", networks: ["Fictional Home"])]
        let remote = ["home": "https://ha.example.com"]
        let atHome = ExtensionReach.of(manifest, approvedHosts: [], addresses: remote, local: local, network: "Fictional Home")
        XCTAssertEqual(atHome.serverAddresses, ["home": "http://homeassistant.local:8123"])
        XCTAssertNotNil(ExtensionNetwork.permittedURL("http://homeassistant.local:8123/api/template", reach: atHome))
        XCTAssertNil(ExtensionNetwork.permittedURL("https://ha.example.com/api/template", reach: atHome))
        let away = ExtensionReach.of(manifest, approvedHosts: [], addresses: remote, local: local, network: "Fictional Cafe")
        XCTAssertEqual(away.serverAddresses, ["home": "https://ha.example.com"])
        XCTAssertNil(ExtensionNetwork.permittedURL("http://homeassistant.local:8123/api/template", reach: away), "never plain http away from home")
        let unknown = ExtensionReach.of(manifest, approvedHosts: [], addresses: remote, local: local, network: nil)
        XCTAssertEqual(unknown.serverAddresses, ["home": "https://ha.example.com"], "an unreadable network counts as away")
        let localOnly = ExtensionReach.of(manifest, approvedHosts: [], addresses: [:], local: local, network: "Fictional Cafe")
        XCTAssertTrue(localOnly.servers.isEmpty, "away with no remote address, the server is unavailable")
        let undeclared = ExtensionReach.of(self.manifest(servers: [home]), approvedHosts: [], addresses: remote, local: local, network: "Fictional Home")
        XCTAssertEqual(undeclared.serverAddresses, ["home": "https://ha.example.com"], "a server must declare local to use a local address")
        let helper = ExtensionReach.fromHelperAllowList(atHome.helperAllowList)
        XCTAssertNotNil(ExtensionNetwork.permittedURL("http://homeassistant.local:8123/api/template", reach: helper))
        XCTAssertTrue(ExtensionReach.fromHelperAllowList(["http://ha.example.com"]).servers.isEmpty, "the helper refuses public plain http")
    }

    func testAnUpdateMayNotAddALocalAddress() {
        let local = ExtensionServer(id: "home", title: "Home", readPaths: ["/api/template"], local: true)
        XCTAssertFalse(manifest(servers: [local]).requestsNoMoreThan(manifest(servers: [home])))
        XCTAssertTrue(manifest(servers: [home]).requestsNoMoreThan(manifest(servers: [local])))
    }

    func testLocalServersAreNormalizedPatchedAndForgotten() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("local-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(#"{"kept":1}"#.utf8).write(to: url)
        let entry = ExtensionLocalServer(address: "http://HomeAssistant.local:8123/", networks: [" Fictional Home ", "Fictional Home", ""])
        try ExtensionLocalServers.save(["home": entry], for: "ext", expected: [:], at: url)
        XCTAssertEqual(ExtensionLocalServers.servers(for: "ext", at: url),
                       ["home": ExtensionLocalServer(address: "http://homeassistant.local:8123", networks: ["Fictional Home"])])
        XCTAssertThrowsError(try ExtensionLocalServers.save([:], for: "ext", expected: [:], at: url), "a stale edit is refused")
        XCTAssertNil(ExtensionLocalServer(address: "http://ha.example.com", networks: ["A"]).normalized)
        XCTAssertNil(ExtensionLocalServer(address: "http://homeassistant.local", networks: []).normalized, "a local address needs a network")
        try ExtensionLocalServers.forget("ext", at: url)
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        XCTAssertNil(object?[ExtensionLocalServers.key])
        XCTAssertEqual(object?["kept"] as? Int, 1)
        XCTAssertFalse(SettingsSync.keys.contains(ExtensionLocalServers.key))
    }

    // MARK: Stored addresses

    func testAddressesArePatchedNormalizedAndForgotten() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("servers-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(#"{"summonHotKey":"option+space","unknown":{"kept":true}}"#.utf8).write(to: url)
        try ExtensionServerAddresses.save(["home": "https://HA.example.com:8123/"], for: "ext", expected: [:], at: url)
        XCTAssertEqual(ExtensionServerAddresses.addresses(for: "ext", at: url), ["home": "https://ha.example.com:8123"])
        XCTAssertThrowsError(try ExtensionServerAddresses.save(["home": "https://b.example.com"], for: "ext", expected: [:], at: url), "a stale edit is refused")
        try ExtensionServerAddresses.save(["home": "not an address"], for: "ext", expected: ["home": "https://ha.example.com:8123"], at: url)
        XCTAssertEqual(ExtensionServerAddresses.addresses(for: "ext", at: url), [:], "an invalid address is not stored")
        try ExtensionServerAddresses.save(["home": "https://ha.example.com"], for: "ext", expected: [:], at: url)
        try ExtensionServerAddresses.forget("ext", at: url)
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        XCTAssertNil(object?[ExtensionServerAddresses.key])
        XCTAssertEqual(object?["summonHotKey"] as? String, "option+space")
        XCTAssertNotNil(object?["unknown"], "other keys are kept")
        XCTAssertFalse(SettingsSync.keys.contains(ExtensionServerAddresses.key))
    }
}
