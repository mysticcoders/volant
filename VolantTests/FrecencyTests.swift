import SQLite3
import XCTest
import VolantCore
@testable import Volant

final class FrecencyTests: XCTestCase {
    func testStoreRecordsAndPinsQueryChoice() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("volant-usage-\(UUID().uuidString).sqlite")
        let store = UsageStore(url: url)
        store.record(key: "app:/Applications/Safari.app", query: "sa")
        store.record(key: "app:/Applications/Safari.app", query: "sa")
        store.record(key: "app:/Applications/Slack.app", query: "sl")
        XCTAssertGreaterThan(store.score("app:/Applications/Safari.app"), store.score("app:/Applications/Slack.app"))
        XCTAssertEqual(store.choice(forQuery: "SA "), "app:/Applications/Safari.app")
        XCTAssertEqual(store.top(prefix: "app:", limit: 5).first, "app:/Applications/Safari.app")
        try? FileManager.default.removeItem(at: url)
    }

    func testOneMistakenPickKeepsAFavoriteAcrossARelaunch() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("volant-usage-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = UsageStore(url: url)
        for _ in 0..<4 { store.record(key: "app:safari", query: "sa") }
        store.record(key: "app:sandbox", query: "sa")
        XCTAssertEqual(store.choice(forQuery: "sa"), "app:safari")
        store.drain()
        let reopened = UsageStore(url: url)
        XCTAssertEqual(reopened.choice(forQuery: "sa"), "app:safari")
        reopened.record(key: "app:sandbox", query: "sa")
        XCTAssertEqual(reopened.choice(forQuery: "sa"), "app:sandbox", "a second pick in a row wins")
        XCTAssertTrue(reopened.resetRanking(for: "app:sandbox"))
        XCTAssertEqual(reopened.choice(forQuery: "sa"), "app:safari")
        XCTAssertEqual(UsageStore(url: url).choice(forQuery: "sa"), "app:safari", "a reset is saved")
    }

    func testChoicesFromAnOlderVersionCarryOver() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("volant-usage-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
        let old = "CREATE TABLE query_choice (query TEXT PRIMARY KEY, key TEXT NOT NULL, last REAL NOT NULL); INSERT INTO query_choice VALUES ('sa', 'app:safari', 1000), ('no', 'core:notes', 2000)"
        XCTAssertEqual(sqlite3_exec(db, old, nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)
        for _ in 0..<2 {
            let store = UsageStore(url: url)
            XCTAssertEqual(store.choice(forQuery: "sa"), "app:safari")
            XCTAssertEqual(store.choice(forQuery: "no"), "core:notes")
        }
    }
}

/// Settings › Your Volant reads per-day counts beside the ranking, and clearing them keeps the ranking.
final class UsageActivityTests: XCTestCase {
    func testRecordCountsTodayAndSnapshotReadsIt() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("volant-usage-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = UsageStore(url: url)
        store.record(key: "app:/Applications/Fictional.app", query: "fi")
        store.record(key: "core:notes", query: "")
        store.record(key: "core:notes", query: "no")
        store.drain()
        let snapshot = UsageStore.snapshot(url: url)
        XCTAssertEqual(snapshot.daily, [UsageStats.dayKey(Date()): 3])
        XCTAssertEqual(Set(snapshot.records.map(\.key)), ["app:/Applications/Fictional.app", "core:notes"])
        XCTAssertTrue(UsageStore.clearActivity(url: url))
        let cleared = UsageStore.snapshot(url: url)
        XCTAssertTrue(cleared.daily.isEmpty)
        XCTAssertEqual(cleared.records.count, 2)
        XCTAssertGreaterThan(store.score("core:notes"), 0)
    }

    func testMissingStoreReadsAsEmpty() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("volant-missing-\(UUID().uuidString).sqlite")
        let snapshot = UsageStore.snapshot(url: url)
        XCTAssertTrue(snapshot.daily.isEmpty)
        XCTAssertTrue(snapshot.records.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
}
