import Foundation

/// A widget's width in units of the launcher's 12-unit widget row. The owner picks it; a widget never does.
public enum WidgetWidth: Int, Codable, CaseIterable, Comparable, Sendable {
    case quarter = 3
    case third = 4
    case half = 6
    case twoThirds = 8
    case threeQuarters = 9
    case full = 12

    public static func < (lhs: WidgetWidth, rhs: WidgetWidth) -> Bool { lhs.rawValue < rhs.rawValue }

    /// The most list rows a card shows on one page. Cards have no header, so every width has room for
    /// four rows; a narrow card shortens each row's text rather than dropping rows. Items past a page
    /// go to the next one, so producers still order items by importance.
    public var visibleItems: Int { 4 }

    /// The most figures a stats card of this width shows on one page. A figure is a ring beside a value
    /// and its title, so a quarter-width card has room for one.
    public var visibleFigures: Int {
        switch self {
        case .quarter: 1
        case .third: 2
        case .half: 3
        case .twoThirds, .threeQuarters: 4
        case .full: 6
        }
    }

    /// The most figures drawn as boxes a card of this width shows on one page: a grid wants the room.
    public var visibleBoxFigures: Int {
        switch self {
        case .quarter, .third, .half: 1
        case .twoThirds, .threeQuarters: 2
        case .full: 3
        }
    }
}

/// A widget's color: one of the system's named colors, which adapt to light and dark, or an exact
/// sRGB color such as a calendar's own. Cards use it for their icon, a faint wash, timers and rings.
public enum WidgetColor: Hashable, Sendable {
    case red, orange, yellow, green, mint, teal, cyan, blue, indigo, purple, pink, gray
    /// Components from 0 to 1.
    case rgb(Double, Double, Double)
}

/// One line in a list widget: a meeting, a note, a server.
public struct WidgetListItem: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var subtitle: String?
    /// An SF Symbol name for built-in widgets. Extension widgets never name symbols or files.
    public var symbol: String?
    /// Short trailing text such as "in 12 min" or ":3000".
    public var accessory: String?
    /// Whether the item can be opened, so it takes a number shortcut when its card is selected.
    public var opens: Bool
    /// The symbol's color, such as a meeting's calendar color; nil uses the card's.
    public var color: WidgetColor?
    /// Whether the item sits under the one before it, such as a waiting terminal under its Rex session.
    public var indented: Bool

    public init(id: String, title: String, subtitle: String? = nil, symbol: String? = nil, accessory: String? = nil, opens: Bool = true,
                color: WidgetColor? = nil, indented: Bool = false) {
        self.color = color
        self.indented = indented
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.accessory = accessory
        self.opens = opens
    }
}

/// One figure in a stats widget, optionally drawn as a ring when it has a fraction.
public struct WidgetStat: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var value: String
    /// 0...1 for a ring; nil draws the value alone.
    public var fraction: Double?
    /// The reading is old, such as the last value before a failed refresh.
    public var isStale: Bool
    /// Boxes drawn in place of a ring, such as the days of the year (see `ProgressBoxes`).
    public var boxes: ProgressBoxes?

    public init(id: String, title: String, value: String, fraction: Double? = nil, isStale: Bool = false, boxes: ProgressBoxes? = nil) {
        self.boxes = boxes
        self.id = id
        self.title = title
        self.value = value
        self.fraction = fraction
        self.isStale = isStale
    }
}

/// A countdown or a stopwatch. The view ticks it every second, so producers update it only when its state changes.
public struct WidgetTimer: Equatable, Sendable {
    public var title: String
    public var subtitle: String?
    /// The end of a countdown.
    public var endsAt: Date?
    /// The start of a stopwatch, used when `endsAt` is nil.
    public var startedAt: Date?
    /// The countdown's full length, which draws a progress bar.
    public var duration: TimeInterval?
    /// When the timer was paused; the display holds at that instant.
    public var pausedAt: Date?

    public init(title: String, subtitle: String? = nil, endsAt: Date? = nil, startedAt: Date? = nil, duration: TimeInterval? = nil, pausedAt: Date? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.endsAt = endsAt
        self.startedAt = startedAt
        self.duration = duration
        self.pausedAt = pausedAt
    }

    /// Seconds left on a countdown, or seconds elapsed on a stopwatch, at `now`, never negative.
    public func seconds(at now: Date) -> TimeInterval {
        let instant = pausedAt.map { min($0, now) } ?? now
        if let endsAt { return max(0, endsAt.timeIntervalSince(instant)) }
        if let startedAt { return max(0, instant.timeIntervalSince(startedAt)) }
        return 0
    }

    /// How much of a countdown has passed, 0...1, or nil when it has no duration.
    public func progress(at now: Date) -> Double? {
        guard let duration, duration > 0, endsAt != nil else { return nil }
        return min(1, max(0, 1 - seconds(at: now) / duration))
    }
}

/// A forecast summary. Only built-in widgets use it, since WeatherKit's attribution rules travel with it.
public struct WidgetForecast: Equatable, Sendable {
    public var place: String
    public var temperature: String
    public var condition: String?
    public var symbol: String?
    public var range: String?
    /// Hourly temperatures for a sparkline, oldest first.
    public var hourly: [Double]
    /// The Apple Weather marks and data-sources link WeatherKit's terms require wherever its data shows.
    public var markLight: Data?
    public var markDark: Data?
    public var legalURL: String?

    public init(place: String, temperature: String, condition: String? = nil, symbol: String? = nil, range: String? = nil, hourly: [Double] = [],
                markLight: Data? = nil, markDark: Data? = nil, legalURL: String? = nil) {
        self.place = place
        self.temperature = temperature
        self.condition = condition
        self.symbol = symbol
        self.range = range
        self.hourly = hourly
        self.markLight = markLight
        self.markDark = markDark
        self.legalURL = legalURL
    }
}

/// What a card shows. Every template is data; no producer draws its own view.
public enum WidgetContent: Equatable, Sendable {
    case list([WidgetListItem])
    case stats([WidgetStat])
    case timer(WidgetTimer)
    case forecast(WidgetForecast)
    /// One line of state with no items, such as "No meetings today".
    case status(title: String, subtitle: String?)
}

/// One card in the widget row, ready to draw.
public struct WidgetCard: Equatable, Sendable, Identifiable {
    /// The placement's identity, such as `calendar` or `extension:<id>/<widget>`.
    public var id: String
    public var title: String
    /// An SF Symbol for built-in widgets; extension widgets show their manifest icon instead.
    public var symbol: String
    public var width: WidgetWidth
    public var content: WidgetContent
    /// Shown when the content has no items and the card is not loading.
    public var emptyTitle: String?
    public var emptySubtitle: String?
    /// Still waiting for the first content since the launcher was summoned.
    public var isLoading: Bool
    /// The widget's color; nil keeps the card neutral and uses the theme's accent.
    public var color: WidgetColor?

    public init(id: String, title: String, symbol: String, width: WidgetWidth, content: WidgetContent,
                emptyTitle: String? = nil, emptySubtitle: String? = nil, isLoading: Bool = false, color: WidgetColor? = nil) {
        self.color = color
        self.id = id
        self.title = title
        self.symbol = symbol
        self.width = width
        self.content = content
        self.emptyTitle = emptyTitle
        self.emptySubtitle = emptySubtitle
        self.isLoading = isLoading
    }

    /// Whether the content has nothing to show.
    public var isEmpty: Bool {
        switch content {
        case .list(let items): items.isEmpty
        case .stats(let stats): stats.isEmpty
        case .timer, .forecast, .status: false
        }
    }

    /// The most pages a card's items spread across; items past the last page are dropped.
    public static let maximumPages = 4

    /// How many items or figures the content holds.
    private var itemCount: Int {
        switch content {
        case .list(let items): items.count
        case .stats(let stats): stats.count
        case .timer, .forecast, .status: 0
        }
    }

    /// How many pages the content needs at this width, at least one and at most `maximumPages`.
    public var pageCount: Int {
        if case .list = content { return max(1, listPages.count) }
        let perPage = figuresPerPage
        return min(Self.maximumPages, max(1, (itemCount + perPage - 1) / perPage))
    }

    /// The list split into pages of at most `width.visibleItems`, breaking before an indented item only
    /// when its group can't move whole to the next page, so a waiting terminal stays with its session.
    private var listPages: [[WidgetListItem]] {
        guard case .list(let items) = content else { return [] }
        let perPage = width.visibleItems
        var pages: [[WidgetListItem]] = []
        var current: [WidgetListItem] = []
        for item in items {
            if current.count == perPage {
                if item.indented, let start = current.lastIndex(where: { !$0.indented }), start > 0 {
                    pages.append(Array(current[..<start]))
                    current = Array(current[start...])
                    if current.count == perPage { pages.append(current); current = [] }
                } else {
                    pages.append(current)
                    current = []
                }
            }
            current.append(item)
        }
        if !current.isEmpty { pages.append(current) }
        return Array(pages.prefix(Self.maximumPages))
    }

    /// A page number kept within the card's pages.
    public func clampedPage(_ page: Int) -> Int { min(max(0, page), pageCount - 1) }

    /// The list items on one page, in order.
    public func listItems(page: Int) -> [WidgetListItem] {
        let pages = listPages
        guard !pages.isEmpty else { return [] }
        return pages[clampedPage(page)]
    }

    /// Figures to a page: fewer when they're drawn as boxes, which need more room than rings.
    private var figuresPerPage: Int {
        if case .stats(let stats) = content, stats.contains(where: { $0.boxes != nil }) { return width.visibleBoxFigures }
        return width.visibleFigures
    }

    /// The figures on one page, in order.
    public func stats(page: Int) -> [WidgetStat] {
        guard case .stats(let stats) = content else { return [] }
        let start = clampedPage(page) * figuresPerPage
        return Array(stats.dropFirst(start).prefix(figuresPerPage))
    }

    /// The items on the first page.
    public var visibleListItems: [WidgetListItem] { listItems(page: 0) }

    /// The ⌘1–⌘9 shortcut for each item on a page that opens, by position on that page. Items that
    /// don't open keep their place but get no number, so the numbers match what the owner sees.
    public func numberShortcuts(page: Int) -> [String: Int] {
        var shortcuts: [String: Int] = [:]
        for (index, item) in listItems(page: page).enumerated() where item.opens && index < 9 {
            shortcuts[item.id] = index + 1
        }
        return shortcuts
    }

    /// The shortcuts on the first page.
    public var numberShortcuts: [String: Int] { numberShortcuts(page: 0) }
}
