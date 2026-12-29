import XCTest
import VolantCore
@testable import Volant

/// The row chosen last time for a query leads the results, whatever kind of row it is.
final class LearnedRankingTests: XCTestCase {
    private let app = ResultRow.app(AppEntry(id: "/Applications/Lockdown.app", name: "Lockdown", url: URL(fileURLWithPath: "/Applications/Lockdown.app"), lastUsed: nil))
    private var sections: [ResultSection] {
        [ResultSection(title: "Applications", rows: [app]),
         ResultSection(title: "System", rows: [.systemAction(.sleep), .systemAction(.lockScreen)]),
         ResultSection(title: "System Settings", rows: [.systemSettings(SystemSettingsDestination.search("lock screen")[0])])]
    }

    func testAChosenActionLeadsItsSectionAndTheResults() {
        let promoted = LauncherModel.promoting("system-action:lockScreen", in: sections)
        XCTAssertEqual(promoted.map(\.title), ["System", "Applications", "System Settings"])
        XCTAssertEqual(promoted[0].rows.map(\.id), ["system-action:lockScreen", "system-action:sleep"])
    }

    func testNoChoiceOrAMissingRowLeavesResultsAlone() {
        XCTAssertEqual(LauncherModel.promoting(nil, in: sections), sections)
        XCTAssertEqual(LauncherModel.promoting("core:gone", in: sections), sections)
    }

    /// The first row for `query` when the given results have been used that much.
    private func leader(_ query: String, uses: [String: Double], in sections: [ResultSection]? = nil) -> String? {
        LauncherModel.leadingWithFavorite(sections ?? self.sections, query: query) { 25 * min(uses[$0] ?? 0, 4) }.first?.rows.first?.id
    }

    func testAWellUsedActionLeadsAppsForAQueryNeverChosenBefore() {
        XCTAssertEqual(leader("lock", uses: [:]), app.id)
        XCTAssertEqual(leader("lock", uses: ["system-action:lockScreen": 4]), "system-action:lockScreen")
        XCTAssertEqual(leader("lock", uses: ["system-action:lockScreen": 2, app.id: 3]), app.id, "the more used result keeps its place")
    }

    func testUseNeverLiftsAResultWhoseTitleDoesNotMatch() {
        XCTAssertEqual(leader("lock", uses: ["system-action:sleep": 4]), app.id)
    }

    func testHabitNeverPutsShutDownFirst() {
        let shutters = [ResultSection(title: "Applications", rows: [.app(AppEntry(id: "/Applications/Shutter.app", name: "Shutter", url: URL(fileURLWithPath: "/Applications/Shutter.app"), lastUsed: nil))]),
                        ResultSection(title: "System", rows: [.systemAction(.shutDown)])]
        XCTAssertEqual(leader("shut", uses: ["system-action:shutDown": 4], in: shutters), "app:/Applications/Shutter.app")
    }
}
