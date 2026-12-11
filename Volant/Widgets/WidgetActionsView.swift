import SwiftUI
import VolantCore

/// One entry in a selected widget's Actions menu (⌘K).
enum WidgetMenuAction: Hashable, Identifiable {
    /// The card's Return action.
    case open
    /// Copies something an item carries, such as a meeting's join link or a server's address.
    case copy(itemID: String, item: String, text: String, link: Bool)
    case moveLeft, moveRight
    case resize(WidgetWidth, larger: Bool)
    case configure
    case remove

    var id: String {
        switch self {
        case .open: "open"
        case .copy(let itemID, _, _, _): "copy-" + itemID
        case .moveLeft: "move-left"
        case .moveRight: "move-right"
        case .resize(_, let larger): larger ? "larger" : "smaller"
        case .configure: "configure"
        case .remove: "remove"
        }
    }

    var title: String {
        switch self {
        case .open: String(localized: "Open Widget", comment: "Launcher footer while a widget card is selected")
        case .copy(_, _, _, let link):
            link ? String(localized: "Copy Join Link", comment: "Widget Actions: copy a meeting's join link")
                 : String(localized: "Copy URL", comment: "Actions menu item")
        case .moveLeft: String(localized: "Move Left", comment: "Settings › Widgets: move a widget one place left in the row")
        case .moveRight: String(localized: "Move Right", comment: "Settings › Widgets: move a widget one place right in the row")
        case .resize(_, let larger):
            larger ? String(localized: "Make Larger", comment: "Widget Actions: give the widget the next wider size that fits")
                   : String(localized: "Make Smaller", comment: "Widget Actions: give the widget the next narrower size")
        case .configure: String(localized: "Configure Widgets…", comment: "Widget Actions: opens Settings › Widgets")
        case .remove: String(localized: "Remove Widget", comment: "Settings › Widgets: take a widget out of the row")
        }
    }

    /// The item an entry acts on, shown beside its title.
    var detail: String? {
        if case .copy(_, let item, _, _) = self { return item }
        return nil
    }

    var symbol: String {
        switch self {
        case .open: "arrow.up.forward.app"
        case .copy(_, _, _, let link): link ? "link" : "doc.on.clipboard"
        case .moveLeft: "arrow.left"
        case .moveRight: "arrow.right"
        case .resize(_, let larger): larger ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left"
        case .configure: "gearshape"
        case .remove: "minus.circle"
        }
    }

    var group: Int {
        switch self {
        case .open: 0
        case .copy: 1
        case .moveLeft, .moveRight, .resize: 2
        case .configure, .remove: 3
        }
    }
}

/// A selected widget's Actions menu, inside the panel like the results' Actions: searchable, with
/// arrow keys, Return and Escape. Each entry is rebuilt from the card as it stands when chosen.
struct WidgetActionsView: View {
    @ObservedObject var model: LauncherModel
    let card: WidgetCard
    let close: () -> Void
    @State private var query = ""
    @State private var selected: WidgetMenuAction = .open
    @FocusState private var focused: Bool
    @Environment(\.volantTheme) private var theme

    private var actions: [WidgetMenuAction] {
        model.widgetMenu(for: card.id).filter {
            query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || ($0.detail?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    private func move(_ delta: Int) {
        guard !actions.isEmpty else { return }
        guard let current = actions.firstIndex(of: selected) else { selected = actions[0]; return }
        selected = actions[max(0, min(actions.count - 1, current + delta))]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                WidgetIcon(symbol: card.symbol, color: card.color?.color)
                Text(verbatim: card.title).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(12)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 2) {
                        if actions.isEmpty { Text("No matching actions").foregroundStyle(.secondary).padding(16) }
                        ForEach(actions) { action in
                            if let index = actions.firstIndex(of: action), index > 0, actions[index - 1].group != action.group {
                                Divider().padding(.vertical, 5)
                            }
                            Button { model.performWidgetAction(action, cardID: card.id) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: action.symbol).frame(width: 20)
                                    Text(action.title).lineLimit(1)
                                    if let detail = action.detail {
                                        Text(verbatim: detail).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer(minLength: 4)
                                    if action == .open { KeyCap("↩") }
                                }
                                .font(.system(size: 13)).padding(.horizontal, 10).padding(.vertical, 9)
                                .contentShape(Rectangle())
                                .background(selected == action ? theme.selection : AnyShapeStyle(Color.clear), in: RoundedRectangle(cornerRadius: 7))
                            }
                            .buttonStyle(.plain).focusable(false).id(action)
                            .accessibilityIdentifier("launcher-widget-action-" + action.id)
                        }
                    }
                    .padding(.horizontal, 8)
                }
                .frame(maxHeight: min(285, LauncherPanel.size.height - 150))
                .onChange(of: selected) { _, value in proxy.scrollTo(value) }
                .onChange(of: query) { _, _ in selected = actions.first ?? .open; proxy.scrollTo(selected) }
            }
            Divider().padding(.top, 8)
            TextField("Search for actions…", text: $query)
                .textFieldStyle(.plain).focused($focused).padding(12)
                .accessibilityIdentifier("launcher-widget-action-search")
        }
        .frame(width: 330)
        .background(theme.raisedSurface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(theme.separator(0.15)))
        .shadow(color: .black.opacity(0.2), radius: 14, y: 4)
        .onAppear { focused = true }
        .onKeyPress(.downArrow) { move(1); return .handled }
        .onKeyPress(.upArrow) { move(-1); return .handled }
        .onKeyPress(.return, phases: .down) { _ in
            if actions.contains(selected) { model.performWidgetAction(selected, cardID: card.id) }
            return .handled
        }
        .onKeyPress(.escape) { close(); return .handled }
    }
}
