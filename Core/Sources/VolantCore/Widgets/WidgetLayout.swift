import Foundation

/// The widget row's rules: one row of 12 units, at most four widgets, never wrapping, so the
/// results below keep a fixed amount of room.
public enum WidgetLayout {
    public static let units = 12
    public static let maximumWidgets = 4

    /// Whether these widths, in order, fit in one row.
    public static func fits(_ widths: [WidgetWidth]) -> Bool {
        widths.count <= maximumWidgets && widths.reduce(0) { $0 + $1.rawValue } <= units
    }

    /// Units left in a row holding these widths.
    public static func remaining(_ widths: [WidgetWidth]) -> Int {
        max(0, units - widths.reduce(0) { $0 + $1.rawValue })
    }

    /// The widths the widget at `index` may take without pushing the row past 12 units, smallest first.
    /// Manage Widgets offers only these, so a resize can never overflow the row.
    public static func allowedWidths(at index: Int, in widths: [WidgetWidth]) -> [WidgetWidth] {
        guard widths.indices.contains(index) else { return [] }
        let others = widths.enumerated().filter { $0.offset != index }.reduce(0) { $0 + $1.element.rawValue }
        return WidgetWidth.allCases.filter { others + $0.rawValue <= units }
    }

    /// The width a newly added widget gets: its preferred width when that fits, else the largest that
    /// does, or nil when the row is full.
    public static func widthForNewWidget(preferring preferred: WidgetWidth, after widths: [WidgetWidth]) -> WidgetWidth? {
        guard widths.count < maximumWidgets else { return nil }
        let left = remaining(widths)
        if preferred.rawValue <= left { return preferred }
        return WidgetWidth.allCases.filter { $0.rawValue <= left }.max()
    }
}

/// Limits for template data that comes from outside Volant's own code, such as an extension widget.
/// Built-in widgets are held to the same limits so both draw alike.
public enum WidgetLimits {
    public static let maximumItems = 12
    public static let maximumTitleLength = 80
    public static let maximumSubtitleLength = 120
    public static let maximumAccessoryLength = 24
    public static let maximumIdentifierLength = 128

    public enum Problem: Error, Equatable, Sendable {
        /// An item that opens has no identity, so a number shortcut could open the wrong one later.
        case missingIdentifier(index: Int)
        case duplicateIdentifier(String)
        case identifierTooLong(index: Int)
    }

    /// Content trimmed to the limits: items past 12 dropped, text shortened, fractions clamped to 0...1
    /// and non-finite fractions treated as no reading. Identity problems are refused rather than repaired,
    /// since guessing an identity could make a shortcut open the wrong item.
    public static func checked(_ content: WidgetContent) -> Result<WidgetContent, Problem> {
        switch content {
        case .list(let items):
            let kept = Array(items.prefix(maximumItems))
            if let problem = identityProblem(kept.map(\.id), opens: kept.map(\.opens)) { return .failure(problem) }
            return .success(.list(kept.map { item in
                var item = item
                item.title = shortened(item.title, maximumTitleLength)
                item.subtitle = item.subtitle.map { shortened($0, maximumSubtitleLength) }
                item.accessory = item.accessory.map { shortened($0, maximumAccessoryLength) }
                return item
            }))
        case .stats(let stats):
            let kept = Array(stats.prefix(maximumItems))
            if let problem = identityProblem(kept.map(\.id), opens: kept.map { _ in false }) { return .failure(problem) }
            return .success(.stats(kept.map { stat in
                var stat = stat
                stat.title = shortened(stat.title, maximumTitleLength)
                stat.value = shortened(stat.value, maximumAccessoryLength)
                stat.fraction = stat.fraction.flatMap { $0.isFinite ? min(1, max(0, $0)) : nil }
                stat.boxes = stat.boxes?.sanitized()
                return stat
            }))
        case .timer(var timer):
            timer.title = shortened(timer.title, maximumTitleLength)
            timer.subtitle = timer.subtitle.map { shortened($0, maximumSubtitleLength) }
            if let duration = timer.duration, !(duration.isFinite && duration > 0) { timer.duration = nil }
            return .success(.timer(timer))
        case .forecast, .status:
            return .success(content)
        }
    }

    /// The first identity problem among items, checking every identity for length and duplicates and
    /// requiring one on each item that opens.
    private static func identityProblem(_ ids: [String], opens: [Bool]) -> Problem? {
        var seen = Set<String>()
        for (index, id) in ids.enumerated() {
            if id.isEmpty {
                if opens[index] { return .missingIdentifier(index: index) }
                continue
            }
            if id.utf16.count > maximumIdentifierLength { return .identifierTooLong(index: index) }
            if !seen.insert(id).inserted { return .duplicateIdentifier(id) }
        }
        return nil
    }

    /// Text cut to at most `limit` characters, ending in an ellipsis when cut.
    static func shortened(_ text: String, _ limit: Int) -> String {
        text.count <= limit ? text : String(text.prefix(limit - 1)) + "…"
    }
}
