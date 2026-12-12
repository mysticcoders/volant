import Foundation

/// The widgets Volant draws itself. An extension widget's id starts with `extension:` and arrives in phase 3.
public enum WidgetKind: String, CaseIterable, Sendable {
    case calendar
    case weather
    case focus
    case notes
    case servers
    case worktrees
    case aiChat = "ai-chat"
    case herdr
    case rex

    /// The width a newly added widget of this kind asks for.
    public var preferredWidth: WidgetWidth {
        switch self {
        case .calendar: .half
        case .weather, .focus: .quarter
        case .notes, .servers, .worktrees, .aiChat, .herdr, .rex: .third
        }
    }

    /// The widget's color on its card and in Manage Widgets.
    public var color: WidgetColor {
        switch self {
        case .calendar: .red
        case .weather: .blue
        case .focus: .teal
        case .notes: .yellow
        case .servers: .indigo
        case .worktrees: .orange
        case .aiChat: .pink
        case .herdr: .purple
        case .rex: .mint
        }
    }

    /// The SF Symbol on the card's header and in Manage Widgets.
    public var symbol: String {
        switch self {
        case .calendar: "calendar"
        case .weather: "cloud.sun"
        case .focus: "scope"
        case .notes: "note.text"
        case .servers: "server.rack"
        case .worktrees: "arrow.triangle.branch"
        case .aiChat: "bubble.left.and.bubble.right"
        case .herdr: "terminal"
        case .rex: "rectangle.split.2x2"
        }
    }
}

/// One widget in the row: which one and how wide.
public struct WidgetPlacement: Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var width: WidgetWidth

    public init(id: String, width: WidgetWidth) {
        self.id = id
        self.width = width
    }
}

/// The widget row's settings, kept per Mac and never synced: a widget that needs Calendar or Location
/// access on one Mac would sit broken on another.
public struct WidgetPreferences: Codable, Equatable, Sendable {
    /// The row, in order. Decoding drops entries with an unknown width and any that would push the row
    /// past 12 units or four widgets, so a hand-edited file can never overflow it.
    public var placements: [WidgetPlacement]
    /// The Weather widget's place; empty uses the owner's location once they allow it.
    public var weatherPlace: String
    /// The owner dismissed the launcher's Get Started with Widgets row on this Mac.
    public var introDismissed: Bool

    public init(placements: [WidgetPlacement] = [], weatherPlace: String = "", introDismissed: Bool = false) {
        self.placements = placements
        self.weatherPlace = weatherPlace
        self.introDismissed = introDismissed
    }

    private enum CodingKeys: String, CodingKey { case placements, weatherPlace, introDismissed }

    /// Whether the launcher offers its Get Started with Widgets row: only before any widget is added,
    /// until the owner dismisses it.
    public var offersIntro: Bool { placements.isEmpty && !introDismissed }

    private struct RawPlacement: Decodable {
        var id: String?
        var width: Int?
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let raw = (try? c.decodeIfPresent([RawPlacement].self, forKey: .placements)) ?? []
        var kept: [WidgetPlacement] = []
        for entry in raw {
            guard let id = entry.id, !id.isEmpty, !kept.contains(where: { $0.id == id }),
                  let width = entry.width.flatMap(WidgetWidth.init(rawValue:)),
                  WidgetLayout.fits(kept.map(\.width) + [width]) else { continue }
            kept.append(WidgetPlacement(id: id, width: width))
        }
        placements = kept
        let place = (try? c.decodeIfPresent(String.self, forKey: .weatherPlace)) ?? ""
        weatherPlace = String(place.prefix(WeatherQuery.maximumPlaceLength))
        introDismissed = (try? c.decodeIfPresent(Bool.self, forKey: .introDismissed)) ?? false
    }

    /// Whether the row already has this widget.
    public func contains(_ id: String) -> Bool { placements.contains { $0.id == id } }

    /// The row with a widget added at the end at its preferred width or the largest that fits, or
    /// nil when it is already there or the row is full.
    public func adding(_ kind: WidgetKind) -> WidgetPreferences? {
        guard !contains(kind.rawValue),
              let width = WidgetLayout.widthForNewWidget(preferring: kind.preferredWidth, after: placements.map(\.width)) else { return nil }
        var copy = self
        copy.placements.append(WidgetPlacement(id: kind.rawValue, width: width))
        return copy
    }

    /// The row with an extension widget added at the end at a third of the row or the largest width that
    /// fits, or nil when it is already there or the row is full.
    public func adding(placementID id: String) -> WidgetPreferences? {
        guard !contains(id), ExtensionWidget.parse(placementID: id) != nil,
              let width = WidgetLayout.widthForNewWidget(preferring: .third, after: placements.map(\.width)) else { return nil }
        var copy = self
        copy.placements.append(WidgetPlacement(id: id, width: width))
        return copy
    }

    /// The row without the widget.
    public func removing(_ id: String) -> WidgetPreferences {
        var copy = self
        copy.placements.removeAll { $0.id == id }
        return copy
    }

    /// The row with one widget moved by `offset` places, or nil when it can't move that way.
    public func moving(_ id: String, by offset: Int) -> WidgetPreferences? {
        guard let index = placements.firstIndex(where: { $0.id == id }), placements.indices.contains(index + offset), offset != 0 else { return nil }
        var copy = self
        copy.placements.swapAt(index, index + offset)
        return copy
    }

    /// The row with one widget at a new width, or nil when that width would overflow the row.
    public func resizing(_ id: String, to width: WidgetWidth) -> WidgetPreferences? {
        guard let index = placements.firstIndex(where: { $0.id == id }),
              WidgetLayout.allowedWidths(at: index, in: placements.map(\.width)).contains(width) else { return nil }
        var copy = self
        copy.placements[index].width = width
        return copy
    }
}
