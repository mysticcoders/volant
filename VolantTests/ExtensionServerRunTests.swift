import XCTest
import VolantCore
@testable import Volant

/// An extension that reaches a server the owner names, against a fake fetch helper and a fictional
/// module: the address gates runs, reaches the module, carries its token only to that origin, allows
/// read POSTs in plans, and is forgotten on uninstall.
final class ExtensionServerRunTests: XCTestCase {
    private let address = "https://ha.example.com:8123"

    private func fixture(_ replies: [String]) throws -> (URL, URL, ExtensionManager, () -> [String]) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let folder = root.appendingPathComponent("fixture.home", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let config = root.appendingPathComponent("config.json")
        try Data(#"{"extensions":{},"communityExtensionsAllowed":true}"#.utf8).write(to: config)
        let module = Data([0,97,115,109,1,0,0,0,5,4,1,1,1,1])
        try module.write(to: folder.appendingPathComponent("home.wasm"))
        let server = ExtensionServer(id: "home", title: "Fictional Home address", readPaths: ["/api/template"], local: true)
        let token = ExtensionSecret(id: "token", title: "Fictional Home token", server: "home", header: "Authorization", prefix: "Bearer ")
        let manifest = VolantCore.ExtensionManifest(id: "fixture.home", name: "Fictional Home", version: "1", module: "home.wasm", capabilities: [],
                                                    sha256: Volant.Integrity.sha256(module), hosts: ["cdn.example.com"], output: "items",
                                                    secrets: [token], servers: [server])
        try JSONEncoder().encode(manifest).write(to: folder.appendingPathComponent("manifest.json"))
        let data = FileManager.default.temporaryDirectory.appendingPathComponent("volant-extension-data-" + UUID().uuidString, isDirectory: true)
        let manager = ExtensionManager(configURL: config, roots: [folder], dataDirectory: data); manager.secretStore = .memory(); manager.reload()
        manager.currentNetwork = { nil }
        var queue = replies, requests: [String] = []
        manager.invokeOverride = { _, input, completion in
            requests.append(input)
            completion(.success(queue.isEmpty ? #"{"items":[]}"# : queue.removeFirst()))
        }
        return (root, config, manager, { requests })
    }

    func testTheAddressIsAskedForThenReachesTheModuleAndCarriesTheTokenOnlyThere() throws {
        let plan = #"{"fetch":[{"url":"https://ha.example.com:8123/api/template","method":"POST","json":{"template":"{{ 1 }}"}},"https://cdn.example.com/icon"]}"#
        let (root, config, manager, requests) = try fixture([plan, #"{"items":[{"title":"Kitchen"}]}"#])
        defer { try? FileManager.default.removeItem(at: root) }
        try manager.setEnabled(try XCTUnwrap(manager.extensions.first), true)
        let home = try XCTUnwrap(manager.extensions.first)
        try manager.saveSecrets(home, ["token": "fictional-token-123"])
        XCTAssertFalse(manager.isReady(home), "a declared server needs the owner's address before the first run")
        XCTAssertEqual(manager.missingServers(home).map(\.id), ["home"])
        XCTAssertFalse(manager.widgetReady(home))
        var refusal: Result<[ExtensionItem], Error>?
        manager.runItems(home, query: "", fetch: { _, _, _ in XCTFail("must not fetch without the address") }) { refusal = $0 }
        guard case .failure(let error) = try XCTUnwrap(refusal) else { return XCTFail("a missing address must stop the run") }
        XCTAssertTrue(error.localizedDescription.contains("Fictional Home address"), error.localizedDescription)

        try manager.saveServerAddresses(home, ["home": "https://HA.example.com:8123/"], expected: [:])
        XCTAssertTrue(manager.isReady(home))
        var sent: [ExtensionRequest] = [], allowed: [String] = [], outcome: Result<[ExtensionItem], Error>?
        manager.runItems(home, query: "kit", fetch: { batch, hosts, reply in
            sent += batch; allowed = hosts; reply(batch.map { .init(url: $0.url.absoluteString, status: 200, body: "[]") })
        }) { outcome = $0 }
        XCTAssertEqual(try XCTUnwrap(outcome).get().map(\.title), ["Kitchen"])
        XCTAssertTrue(requests()[0].contains(#""servers":{"home":"https:\/\/ha.example.com:8123"}"#), requests()[0])
        XCTAssertTrue(requests()[1].contains(#""servers""#), "render gets the servers too")
        XCTAssertEqual(sent.map(\.method), ["POST", "GET"])
        XCTAssertEqual(sent.first?.headers, ["Authorization": "Bearer fictional-token-123"])
        XCTAssertEqual(sent.last?.headers, [:], "the token never goes to a declared host")
        XCTAssertEqual(allowed, ["cdn.example.com", address])
        XCTAssertFalse(requests().contains { $0.contains("fictional-token-123") }, "the module never sees the token")
        XCTAssertFalse(String(decoding: try Data(contentsOf: config), as: UTF8.self).contains("fictional-token-123"))
    }

    func testPlansMayNotPostOutsideReadPathsButActionsMay() throws {
        let toggle = #"{"fetch":[{"url":"https://ha.example.com:8123/api/services/homeassistant/toggle","method":"POST","json":{"entity_id":"light.kitchen"}}]}"#
        let (root, _, manager, _) = try fixture([toggle, toggle, #"{"notice":"Kitchen turned off"}"#])
        defer { try? FileManager.default.removeItem(at: root) }
        try manager.setEnabled(try XCTUnwrap(manager.extensions.first), true)
        let home = try XCTUnwrap(manager.extensions.first)
        try manager.saveSecrets(home, ["token": "fictional-token-123"])
        try manager.saveServerAddresses(home, ["home": address], expected: [:])

        var listed: Result<[ExtensionItem], Error>?
        manager.runItems(home, query: "", fetch: { _, _, _ in XCTFail("a plan may not POST to a service") }) { listed = $0 }
        guard case .failure = try XCTUnwrap(listed) else { return XCTFail("the plan must be refused") }

        var sent: [ExtensionRequest] = [], outcome: Result<ExtensionManager.ActionOutcome, Error>?
        manager.runAction(home, item: ExtensionItem(title: "Kitchen", primaryAction: "toggle"), action: "toggle", query: "", fetch: { batch, _, reply in
            sent += batch; reply(batch.map { .init(url: $0.url.absoluteString, status: 200, body: "[]") })
        }) { outcome = $0 }
        XCTAssertEqual(try XCTUnwrap(outcome).get().notice, "Kitchen turned off")
        XCTAssertEqual(sent.first?.url.absoluteString, "https://ha.example.com:8123/api/services/homeassistant/toggle")
        XCTAssertEqual(sent.first?.headers["Authorization"], "Bearer fictional-token-123")
    }

    func testAChangedAddressMovesTheTokenAndUninstallForgetsIt() throws {
        let (root, config, manager, _) = try fixture([#"{"fetch":["https://ha.example.com:8123/api/config"]}"#, #"{"items":[]}"#,
                                                       #"{"fetch":["https://ha.example.com:8123/api/config"]}"#])
        defer { try? FileManager.default.removeItem(at: root) }
        try manager.setEnabled(try XCTUnwrap(manager.extensions.first), true)
        let home = try XCTUnwrap(manager.extensions.first)
        try manager.saveSecrets(home, ["token": "fictional-token-123"])
        try manager.saveServerAddresses(home, ["home": address], expected: [:])
        XCTAssertThrowsError(try manager.saveServerAddresses(home, ["home": "https://other.example.com"], expected: [:]), "a stale edit is refused")
        var sent: [ExtensionRequest] = []
        manager.runItems(home, query: "", fetch: { batch, _, reply in sent += batch; reply(batch.map { .init(url: $0.url.absoluteString, status: 200, body: "{}") }) }) { _ in }
        XCTAssertEqual(sent.first?.headers["Authorization"], "Bearer fictional-token-123")

        try manager.saveServerAddresses(home, ["home": "https://other.example.com"], expected: ["home": address])
        var refused: Result<[ExtensionItem], Error>?
        manager.runItems(home, query: "", fetch: { _, _, _ in XCTFail("the old address is no longer reachable") }) { refused = $0 }
        guard case .failure = try XCTUnwrap(refused) else { return XCTFail("a plan for the old address must be refused") }

        try manager.uninstall(home, remove: { try FileManager.default.removeItem(at: $0) })
        XCTAssertEqual(ExtensionServerAddresses.addresses(for: "fixture.home", at: config), [:])
    }

    func testTheLocalAddressIsUsedOnlyOnAHomeNetworkWithTheToken() throws {
        let plan = #"{"fetch":[{"url":"http://homeassistant.local:8123/api/template","method":"POST","json":{"template":"{{ 1 }}"}}]}"#
        let (root, _, manager, requests) = try fixture([plan, #"{"items":[{"title":"Kitchen"}]}"#, plan])
        defer { try? FileManager.default.removeItem(at: root) }
        try manager.setEnabled(try XCTUnwrap(manager.extensions.first), true)
        let home = try XCTUnwrap(manager.extensions.first)
        try manager.saveSecrets(home, ["token": "fictional-token-123"])
        try manager.saveServerAddresses(home, ["home": address], expected: [:])
        try manager.saveLocalServers(home, ["home": ExtensionLocalServer(address: "http://homeassistant.local:8123", networks: ["Fictional Home"])], expected: [:])
        manager.currentNetwork = { "Fictional Home" }
        var sent: [ExtensionRequest] = [], allowed: [String] = [], outcome: Result<[ExtensionItem], Error>?
        manager.runItems(home, query: "", fetch: { batch, hosts, reply in
            sent += batch; allowed = hosts; reply(batch.map { .init(url: $0.url.absoluteString, status: 200, body: "[]") })
        }) { outcome = $0 }
        XCTAssertEqual(try XCTUnwrap(outcome).get().map(\.title), ["Kitchen"])
        XCTAssertTrue(requests()[0].contains(#""servers":{"home":"http:\/\/homeassistant.local:8123"}"#), requests()[0])
        XCTAssertEqual(sent.first?.url.absoluteString, "http://homeassistant.local:8123/api/template")
        XCTAssertEqual(sent.first?.headers["Authorization"], "Bearer fictional-token-123")
        XCTAssertEqual(allowed, ["cdn.example.com", "http://homeassistant.local:8123"])

        manager.currentNetwork = { "Fictional Cafe" }
        var refused: Result<[ExtensionItem], Error>?
        manager.runItems(home, query: "", fetch: { _, _, _ in XCTFail("away from home, the local plan is refused") }) { refused = $0 }
        guard case .failure = try XCTUnwrap(refused) else { return XCTFail("a plan for the local address must be refused away from home") }
        XCTAssertTrue(requests().last?.contains(#""servers":{"home":"https:\/\/ha.example.com:8123"}"#) == true, "away, the module gets the remote address")
    }

    func testALocalAddressAloneWorksAtHomeAndExplainsAway() throws {
        let (root, _, manager, _) = try fixture([#"{"fetch":["http://192.168.1.10:8123/api/config"]}"#, #"{"items":[]}"#])
        defer { try? FileManager.default.removeItem(at: root) }
        try manager.setEnabled(try XCTUnwrap(manager.extensions.first), true)
        let home = try XCTUnwrap(manager.extensions.first)
        try manager.saveSecrets(home, ["token": "fictional-token-123"])
        try manager.saveLocalServers(home, ["home": ExtensionLocalServer(address: "http://192.168.1.10:8123", networks: ["Fictional Home"])], expected: [:])
        XCTAssertTrue(manager.missingServers(home).isEmpty, "a local address counts as set up")
        XCTAssertTrue(manager.isReady(home))
        var away: Result<[ExtensionItem], Error>?
        manager.runItems(home, query: "", fetch: { _, _, _ in XCTFail("must not fetch away from home") }) { away = $0 }
        guard case .failure(let error) = try XCTUnwrap(away) else { return XCTFail("away with no remote address must explain") }
        XCTAssertTrue(error.localizedDescription.contains("home network"), error.localizedDescription)
        manager.currentNetwork = { "Fictional Home" }
        var sent: [ExtensionRequest] = []
        manager.runItems(home, query: "", fetch: { batch, _, reply in sent += batch; reply(batch.map { .init(url: $0.url.absoluteString, status: 200, body: "{}") }) }) { _ in }
        XCTAssertEqual(sent.first?.url.host, "192.168.1.10")
    }
}
