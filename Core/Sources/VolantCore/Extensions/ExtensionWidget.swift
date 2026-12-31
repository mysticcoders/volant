import Foundation

/// A widget a list extension offers for the launcher's widget row (docs/launcher-widgets.md). The widget
/// is the extension's own list for `query`, drawn by Volant as a list card, or as figures when its
/// `template` is `stats`: the same module, hosts, approvals and limits as running it in the launcher, so
/// declaring one asks for no new access and is presentation only, outside the approval fingerprint.
public struct ExtensionWidget: Codable, Hashable, Sendable {
    public static let maximumPerExtension = 2
    public static let maximumTitleLength = 40
    public static let maximumQueryLength = 100
    /// Widgets refresh no more often than this, however short a manifest asks for.
    public static let minimumIntervalMinutes = 5
    public static let defaultIntervalMinutes = 15

    /// Lowercase letters, digits and `-`, unique within the extension; the placement id is
    /// `extension:<extension id>/<name>`.
    public var name: String
    public var title: String
    /// The query the list runs with; empty for the extension's default list.
    public var query: String?
    /// Minutes between refreshes while the launcher is shown, at least `minimumIntervalMinutes`.
    public var intervalMinutes: Int?
    /// One of the named widget colors, such as `green`; anything else leaves the card neutral.
    public var color: String?
    /// How Volant draws the rows: `list` (the default), `stats`, each row a figure with a ring for its
    /// `progress`, or `boxes`, each row with `boxes` a figure drawn as its grid. Presentation only, like
    /// the rest of the widget.
    public var template: String?

    public init(name: String, title: String, query: String? = nil, intervalMinutes: Int? = nil, color: String? = nil, template: String? = nil) {
        self.template = template
        self.name = name
        self.title = title
        self.query = query
        self.intervalMinutes = intervalMinutes
        self.color = color
    }

    public var runQuery: String { query ?? "" }
    /// Whether the rows are drawn as figures rather than a list.
    public var drawsStats: Bool { template == "stats" }
    /// Whether the rows are drawn as grids of boxes.
    public var drawsBoxes: Bool { template == "boxes" }
    public var refreshMinutes: Int { max(Self.minimumIntervalMinutes, intervalMinutes ?? Self.defaultIntervalMinutes) }

    /// The named color, or nil for one Volant doesn't know.
    public var widgetColor: WidgetColor? {
        switch color {
        case "red": .red
        case "orange": .orange
        case "yellow": .yellow
        case "green": .green
        case "mint": .mint
        case "teal": .teal
        case "cyan": .cyan
        case "blue": .blue
        case "indigo": .indigo
        case "purple": .purple
        case "pink": .pink
        case "gray": .gray
        default: nil
        }
    }

    var isValid: Bool {
        (1...32).contains(name.count) && name.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == "-") } &&
            (1...Self.maximumTitleLength).contains(title.trimmingCharacters(in: .whitespaces).count) &&
            (query?.count ?? 0) <= Self.maximumQueryLength && (intervalMinutes.map { (1...1440).contains($0) } ?? true) &&
            [nil, "list", "stats", "boxes"].contains(template)
    }

    /// The widget row's placement id for this widget of `extensionID`.
    public func placementID(extensionID: String) -> String { "extension:\(extensionID)/\(name)" }

    /// The extension id and widget name in a placement id, or nil for a built-in widget.
    public static func parse(placementID: String) -> (extensionID: String, name: String)? {
        guard placementID.hasPrefix("extension:") else { return nil }
        let rest = placementID.dropFirst("extension:".count)
        guard let slash = rest.lastIndex(of: "/") else { return nil }
        let extensionID = String(rest[..<slash]), name = String(rest[rest.index(after: slash)...])
        guard !extensionID.isEmpty, !name.isEmpty else { return nil }
        return (extensionID, name)
    }
}

/// How a list row reads at a glance, drawn as a colored dot in widgets and the launcher: an extension
/// says what a row means, never which color to paint.
public enum ExtensionItemTone: String, Codable, CaseIterable, Sendable {
    case positive, warning, critical, info

    public var widgetColor: WidgetColor {
        switch self {
        case .positive: .green
        case .warning: .orange
        case .critical: .red
        case .info: .blue
        }
    }
}
