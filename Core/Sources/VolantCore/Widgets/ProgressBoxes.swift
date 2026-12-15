import Foundation

/// Progress drawn as boxes, one per unit: the days of a year laid out by week, a month as a calendar,
/// the hours of a day. Boxes before `filled` are done, the box at `filled` is the current one, and the
/// rest are still to come. An extension row or a stats widget figure may carry them; Volant draws them in
/// place of a bar or ring.
public struct ProgressBoxes: Codable, Hashable, Sendable {
    public static let maximumTotal = 400
    public static let maximumLine = 60

    public var total: Int
    /// How many boxes are done.
    public var filled: Int
    /// Boxes per row, filled left to right and then down, such as 7 for a month as a calendar.
    public var columns: Int?
    /// Boxes per column, filled top to bottom and then across, such as 7 for a year in week columns.
    public var rows: Int?
    /// Empty places before the first box, such as the weekdays before the 1st of a month.
    public var leading: Int?

    public init(total: Int, filled: Int, columns: Int? = nil, rows: Int? = nil, leading: Int? = nil) {
        self.total = total
        self.filled = filled
        self.columns = columns
        self.rows = rows
        self.leading = leading
    }

    /// The boxes within Volant's limits: at most 400 boxes, at most 60 to a row or column, `columns` or
    /// `rows` but not both, fewer leading places than a line holds, and `filled` clamped to the boxes.
    /// Nil when they can't be drawn as declared. With neither `columns` nor `rows` the boxes form one line.
    public func sanitized() -> ProgressBoxes? {
        guard (1...Self.maximumTotal).contains(total), columns == nil || rows == nil,
              columns.map({ (1...Self.maximumLine).contains($0) }) ?? true, rows.map({ (1...Self.maximumLine).contains($0) }) ?? true else { return nil }
        let leading = leading ?? 0
        guard (0..<(rows ?? columns ?? total)).contains(leading) else { return nil }
        return ProgressBoxes(total: total, filled: min(max(0, filled), total), columns: columns, rows: rows, leading: leading == 0 ? nil : leading)
    }

    /// The grid's size in places, leading places included.
    public var grid: (columns: Int, rows: Int) {
        let places = (leading ?? 0) + total
        if let rows { return ((places + rows - 1) / rows, rows) }
        if let columns { return (columns, (places + columns - 1) / columns) }
        return (places, 1)
    }

    /// Where box `index` (from 0, leading places not counted) sits in the grid.
    public func position(_ index: Int) -> (column: Int, row: Int) {
        let place = (leading ?? 0) + index
        if let rows { return (place / rows, place % rows) }
        if let columns { return (place % columns, place / columns) }
        return (place, 0)
    }
}
