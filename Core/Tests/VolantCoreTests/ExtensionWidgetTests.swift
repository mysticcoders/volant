import Foundation
import Testing
@testable import VolantCore

@Suite struct ExtensionWidgetTests {
    private func manifest(widgets: [ExtensionWidget]?, output: String? = "items") -> ExtensionManifest {
        ExtensionManifest(id: "community.fixture.status", name: "Fixture Status", version: "1.0.0", module: "status.wasm", capabilities: [],
                          sha256: String(repeating: "a", count: 64), hosts: ["status.example.com"], output: output, widgets: widgets)
    }

    @Test func listExtensionsMayDeclareUpToTwoValidWidgets() throws {
        try manifest(widgets: [ExtensionWidget(name: "services", title: "Service Status", intervalMinutes: 10, color: "green")]).validate()
        #expect(throws: ExtensionValidationError.self) { try manifest(widgets: [ExtensionWidget(name: "x", title: "X")], output: "text").validate() }
        #expect(throws: ExtensionValidationError.self) { try manifest(widgets: []).validate() }
        #expect(throws: ExtensionValidationError.self) { try manifest(widgets: [ExtensionWidget(name: "Bad Name", title: "X")]).validate() }
        #expect(throws: ExtensionValidationError.self) {
            try manifest(widgets: [ExtensionWidget(name: "a", title: "A"), ExtensionWidget(name: "a", title: "B")]).validate()
        }
        #expect(throws: ExtensionValidationError.self) {
            try manifest(widgets: (1...3).map { ExtensionWidget(name: "w\($0)", title: "W") }).validate()
        }
    }

    @Test func refreshNeverRunsFasterThanFiveMinutesAndColorsAreNamedOnly() {
        #expect(ExtensionWidget(name: "a", title: "A", intervalMinutes: 1).refreshMinutes == 5)
        #expect(ExtensionWidget(name: "a", title: "A").refreshMinutes == ExtensionWidget.defaultIntervalMinutes)
        #expect(ExtensionWidget(name: "a", title: "A", color: "green").widgetColor == .green)
        #expect(ExtensionWidget(name: "a", title: "A", color: "#ff0000").widgetColor == nil)
    }

    @Test func placementIDsRoundTripAndBuiltInsAreNotExtensions() {
        let id = ExtensionWidget(name: "services", title: "S").placementID(extensionID: "community.volant.status")
        #expect(id == "extension:community.volant.status/services")
        #expect(ExtensionWidget.parse(placementID: id)?.extensionID == "community.volant.status")
        #expect(ExtensionWidget.parse(placementID: id)?.name == "services")
        #expect(ExtensionWidget.parse(placementID: "calendar") == nil)
        #expect(ExtensionWidget.parse(placementID: "extension:/x") == nil)
    }

    @Test func rowsKeepKnownTonesOnly() throws {
        let reply = try ExtensionNetwork.reply(from: #"{"items":[{"title":"Up","tone":"positive"},{"title":"Odd","tone":"purple"}]}"#)
        #expect(reply.items?.map(\.tone) == ["positive", nil])
    }
}
