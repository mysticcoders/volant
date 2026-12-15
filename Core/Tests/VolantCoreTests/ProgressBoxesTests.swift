import XCTest

@testable import VolantCore

/// Progress drawn as boxes: the limits Volant keeps, where each box sits in a grid laid out by rows or
/// by columns, rows and widget figures that carry them, and how box figures page.
final class ProgressBoxesTests: XCTestCase {
    func testSanitizingKeepsDrawableGridsAndClampsFilled() {
        XCTAssertEqual(ProgressBoxes(total: 31, filled: 40, columns: 7, leading: 2).sanitized(), ProgressBoxes(total: 31, filled: 31, columns: 7, leading: 2))
        XCTAssertEqual(ProgressBoxes(total: 7, filled: -3).sanitized()?.filled, 0)
        XCTAssertNil(ProgressBoxes(total: 0, filled: 0).sanitized())
        XCTAssertNil(ProgressBoxes(total: 401, filled: 0).sanitized())
        XCTAssertNil(ProgressBoxes(total: 31, filled: 1, columns: 7, rows: 5).sanitized(), "columns or rows, not both")
        XCTAssertNil(ProgressBoxes(total: 31, filled: 1, columns: 61).sanitized())
        XCTAssertNil(ProgressBoxes(total: 31, filled: 1, columns: 7, leading: 7).sanitized(), "fewer leading places than a row holds")
        XCTAssertNil(ProgressBoxes(total: 365, filled: 1, rows: 7, leading: -1).sanitized())
        XCTAssertEqual(ProgressBoxes(total: 7, filled: 2, leading: 0).sanitized()?.leading, nil)
    }

    func testGridsLayOutByColumnsByRowsOrInOneLine() {
        let month = ProgressBoxes(total: 31, filled: 14, columns: 7, leading: 2)
        XCTAssertTrue(month.grid == (7, 5))
        XCTAssertTrue(month.position(0) == (2, 0), "the 1st sits after two leading places")
        XCTAssertTrue(month.position(30) == (4, 4))
        let year = ProgressBoxes(total: 365, filled: 348, rows: 7, leading: 4)
        XCTAssertTrue(year.grid == (53, 7))
        XCTAssertTrue(year.position(0) == (0, 4), "January 1 falls on the fifth row of the first week")
        XCTAssertTrue(year.position(3) == (1, 0))
        let hours = ProgressBoxes(total: 24, filled: 22)
        XCTAssertTrue(hours.grid == (24, 1))
        XCTAssertTrue(hours.position(23) == (23, 0))
    }

    func testRowsAndFiguresKeepOnlyDrawableBoxes() throws {
        let row = ExtensionItem(title: "December", boxes: ProgressBoxes(total: 31, filled: 14, columns: 7, leading: 2)).sanitized()
        XCTAssertEqual(row?.boxes?.grid.columns, 7)
        XCTAssertNil(ExtensionItem(title: "Bad", boxes: ProgressBoxes(total: 500, filled: 1)).sanitized()?.boxes)
        var manifest = ExtensionManifest(id: "community.fictional.progress", name: "Fictional Progress", version: "1", module: "progress.wasm",
                                         capabilities: [], sha256: String(repeating: "a", count: 64), output: "items")
        manifest.widgets = [ExtensionWidget(name: "year", title: "Year in Boxes", template: "boxes")]
        XCTAssertNoThrow(try manifest.validate())
        XCTAssertTrue(manifest.declaredWidgets[0].drawsBoxes)
        guard case .stats(let checked) = try WidgetLimits.checked(.stats([WidgetStat(id: "a", title: "A", value: "1", boxes: ProgressBoxes(total: 500, filled: 1))])).get()
        else { return XCTFail("expected figures") }
        XCTAssertNil(checked[0].boxes, "limits drop boxes Volant can't draw")
    }

    func testBoxFiguresGetMoreRoomThanRings() {
        let figures = (1...4).map { WidgetStat(id: "f\($0)", title: "F\($0)", value: "\($0)", boxes: ProgressBoxes(total: 7, filled: $0)) }
        var card = WidgetCard(id: "extension:fixture/boxes", title: "Boxes", symbol: "square.grid.3x3", width: .half, content: .stats(figures))
        XCTAssertEqual(card.pageCount, 4, "one grid a page at half width")
        card.width = .full
        XCTAssertEqual(card.pageCount, 2)
        XCTAssertEqual(card.stats(page: 1).map(\.id), ["f4"])
        let rings = WidgetCard(id: "rings", title: "Rings", symbol: "circle", width: .half, content: .stats(figures.map { var ring = $0; ring.boxes = nil; return ring }))
        XCTAssertEqual(rings.pageCount, 2, "rings still fit three to a half-width page")
    }
}
