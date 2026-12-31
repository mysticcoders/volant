import Foundation
import Testing
@testable import VolantCore

@Suite struct WidgetLayoutTests {
    @Test func rowFitsUpToTwelveUnitsAndFourWidgets() {
        #expect(WidgetLayout.fits([.half, .quarter, .quarter]))
        #expect(WidgetLayout.fits([.quarter, .quarter, .quarter, .quarter]))
        #expect(!WidgetLayout.fits([.half, .half, .quarter]))
        #expect(!WidgetLayout.fits([.quarter, .quarter, .quarter, .quarter, .quarter]))
        #expect(WidgetLayout.fits([]))
    }

    @Test func resizeOffersOnlyWidthsThatKeepTheRowInOnePiece() {
        let row: [WidgetWidth] = [.half, .quarter, .quarter]
        #expect(WidgetLayout.allowedWidths(at: 0, in: row) == [.quarter, .third, .half])
        #expect(WidgetLayout.allowedWidths(at: 1, in: row) == [.quarter])
        #expect(WidgetLayout.allowedWidths(at: 0, in: [.third]) == WidgetWidth.allCases)
        #expect(WidgetLayout.allowedWidths(at: 3, in: row).isEmpty)
    }

    @Test func newWidgetTakesItsPreferredWidthOrTheLargestThatFits() {
        #expect(WidgetLayout.widthForNewWidget(preferring: .half, after: []) == .half)
        #expect(WidgetLayout.widthForNewWidget(preferring: .half, after: [.twoThirds]) == .third)
        #expect(WidgetLayout.widthForNewWidget(preferring: .quarter, after: [.full]) == nil)
        #expect(WidgetLayout.widthForNewWidget(preferring: .quarter, after: [.quarter, .quarter, .quarter]) == .quarter)
        #expect(WidgetLayout.widthForNewWidget(preferring: .quarter, after: [.quarter, .quarter, .quarter, .quarter]) == nil)
    }

    @Test func numberShortcutsFollowVisiblePositionAndSkipItemsThatDoNotOpen() {
        let items = (1...5).map { WidgetListItem(id: "i\($0)", title: "Item \($0)", opens: $0 != 2) }
        let card = WidgetCard(id: "notes", title: "Notes", symbol: "note.text", width: .half, content: .list(items))
        #expect(card.visibleListItems.map(\.id) == ["i1", "i2", "i3", "i4"])
        #expect(card.numberShortcuts == ["i1": 1, "i3": 3, "i4": 4])
    }

    @Test func limitsTrimItemsTextAndFractions() throws {
        let items = (0..<20).map { WidgetListItem(id: "i\($0)", title: String(repeating: "a", count: 200)) }
        guard case .list(let kept) = try WidgetLimits.checked(.list(items)).get() else { Issue.record("not a list"); return }
        #expect(kept.count == WidgetLimits.maximumItems)
        #expect(kept[0].title.count == WidgetLimits.maximumTitleLength)
        #expect(kept[0].title.hasSuffix("…"))

        let stats = [WidgetStat(id: "a", title: "A", value: "1", fraction: 3), WidgetStat(id: "b", title: "B", value: "2", fraction: .nan),
                     WidgetStat(id: "c", title: "C", value: "3", fraction: -1)]
        guard case .stats(let clamped) = try WidgetLimits.checked(.stats(stats)).get() else { Issue.record("not stats"); return }
        #expect(clamped.map(\.fraction) == [1, nil, 0])
    }

    @Test func limitsRefuseMissingOrDuplicateIdentities() {
        let missing = [WidgetListItem(id: "", title: "Opens")]
        #expect(throws: WidgetLimits.Problem.missingIdentifier(index: 0)) { try WidgetLimits.checked(.list(missing)).get() }
        let display = [WidgetListItem(id: "", title: "Display only", opens: false)]
        #expect(throws: Never.self) { try WidgetLimits.checked(.list(display)).get() }
        let duplicate = [WidgetListItem(id: "x", title: "One"), WidgetListItem(id: "x", title: "Two")]
        #expect(throws: WidgetLimits.Problem.duplicateIdentifier("x")) { try WidgetLimits.checked(.list(duplicate)).get() }
        let long = [WidgetListItem(id: String(repeating: "x", count: 200), title: "Long")]
        #expect(throws: WidgetLimits.Problem.identifierTooLong(index: 0)) { try WidgetLimits.checked(.list(long)).get() }
    }

    @Test func timerCountsDownHoldsWhenPausedAndNeverGoesNegative() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let timer = WidgetTimer(title: "Focus", endsAt: start.addingTimeInterval(1500), duration: 1500)
        #expect(timer.seconds(at: start) == 1500)
        #expect(timer.progress(at: start.addingTimeInterval(750)) == 0.5)
        #expect(timer.seconds(at: start.addingTimeInterval(2000)) == 0)
        var paused = timer
        paused.pausedAt = start.addingTimeInterval(300)
        #expect(paused.seconds(at: start.addingTimeInterval(900)) == 1200)
        let stopwatch = WidgetTimer(title: "Break", startedAt: start)
        #expect(stopwatch.seconds(at: start.addingTimeInterval(61)) == 61)
        #expect(stopwatch.progress(at: start) == nil)
    }

    @Test func itemsSpreadAcrossAtMostFourPagesWithShortcutsPerPage() {
        let items = (1...20).map { WidgetListItem(id: "i\($0)", title: "Item \($0)") }
        let card = WidgetCard(id: "rex", title: "Rex", symbol: "rectangle", width: .quarter, content: .list(items))
        #expect(card.pageCount == 4, "four rows a page at every width, at most four pages")
        #expect(card.listItems(page: 1).map(\.id) == ["i5", "i6", "i7", "i8"])
        #expect(card.listItems(page: 9).map(\.id) == ["i13", "i14", "i15", "i16"])
        #expect(card.numberShortcuts(page: 2) == ["i9": 1, "i10": 2, "i11": 3, "i12": 4])
        let short = WidgetCard(id: "notes", title: "Notes", symbol: "note", width: .half, content: .list(Array(items.prefix(2))))
        #expect(short.pageCount == 1)
        let empty = WidgetCard(id: "focus", title: "Focus", symbol: "scope", width: .quarter, content: .status(title: "Idle", subtitle: nil))
        #expect(empty.pageCount == 1)
        let stats = WidgetCard(id: "worktrees", title: "Worktrees", symbol: "branch", width: .third,
                               content: .stats([WidgetStat(id: "a", title: "A", value: "1"), WidgetStat(id: "b", title: "B", value: "2"), WidgetStat(id: "c", title: "C", value: "3")]))
        #expect(stats.pageCount == 2)
        #expect(stats.stats(page: 1).map(\.id) == ["c"])
        var narrow = stats
        narrow.width = .quarter
        #expect(narrow.pageCount == 3, "a quarter-width card has room for one ring and its figure")
        #expect(narrow.stats(page: 1).map(\.id) == ["b"])
    }

    @Test func pageBreaksKeepIndentedItemsWithTheirGroup() {
        let items = [WidgetListItem(id: "a", title: "A"), WidgetListItem(id: "b", title: "B"), WidgetListItem(id: "b1", title: "B1", indented: true),
                     WidgetListItem(id: "c", title: "C"), WidgetListItem(id: "c1", title: "C1", indented: true), WidgetListItem(id: "c2", title: "C2", indented: true),
                     WidgetListItem(id: "c3", title: "C3", indented: true)]
        let card = WidgetCard(id: "rex", title: "Rex", symbol: "rectangle", width: .third, content: .list(items))
        #expect((0..<card.pageCount).map { card.listItems(page: $0).map(\.id) } == [["a", "b", "b1"], ["c", "c1", "c2", "c3"]])
        let long = items + [WidgetListItem(id: "c4", title: "C4", indented: true), WidgetListItem(id: "d", title: "D")]
        let split = WidgetCard(id: "rex", title: "Rex", symbol: "rectangle", width: .third, content: .list(long))
        #expect((0..<split.pageCount).map { split.listItems(page: $0).map(\.id) } == [["a", "b", "b1"], ["c", "c1", "c2", "c3"], ["c4", "d"]],
                "a group longer than a page breaks where it must")
    }
}
