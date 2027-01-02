import SwiftUI
import VolantCore

/// Only everyday actions belong here; app termination and uninstall are deliberately separate work.
enum LauncherItemAction: String, CaseIterable, Identifiable {
    case open, reveal, openInTerminal, contents, favorite, copyPath, copyName, copyBundleID, copyURL, copyPort, copyPID, copyBranch, configure, resetRanking, removeWorktree, pruneWorktrees, editEntry, deleteEntry, queueClip, moveUp, moveDown, removeQueued
    var id: String { rawValue }
    var title: String {
        switch self {
        case .open: return String(localized: "Open", comment: "Actions menu item")
        case .reveal: return String(localized: "Reveal in Finder", comment: "Actions menu item")
        case .openInTerminal: return String(localized: "Open in Terminal", comment: "Actions menu item")
        case .contents: return String(localized: "Show Package Contents", comment: "Actions menu item")
        case .favorite: return String(localized: "Add to Favorites", comment: "Actions menu item")
        case .copyPath: return String(localized: "Copy Path", comment: "Actions menu item")
        case .copyName: return String(localized: "Copy Name", comment: "Actions menu item")
        case .copyBundleID: return String(localized: "Copy Bundle Identifier", comment: "Actions menu item")
        case .copyURL: return String(localized: "Copy URL", comment: "Actions menu item")
        case .copyPort: return String(localized: "Copy Port", comment: "Actions menu item")
        case .copyPID: return String(localized: "Copy Process ID", comment: "Actions menu item")
        case .copyBranch: return String(localized: "Copy Branch Name", comment: "Actions menu item")
        case .configure: return String(localized: "Edit Shortcut & Alias…", comment: "Actions menu item")
        case .resetRanking: return String(localized: "Reset Ranking", comment: "Actions menu item")
        case .removeWorktree: return String(localized: "Remove Worktree…", comment: "Actions menu item: asks before deleting a git worktree's folder")
        case .pruneWorktrees: return String(localized: "Prune Stale Worktrees", comment: "Actions menu item: runs git worktree prune for this repository")
        case .editEntry: return String(localized: "Edit…")
        case .deleteEntry: return String(localized: "Delete…", comment: "Actions menu item: asks before deleting a snippet or quicklink")
        case .queueClip: return String(localized: "Add to Paste Queue", comment: "Actions menu item and footer label for Command-Return on a clipboard item")
        case .moveUp: return String(localized: "Move Up", comment: "Actions menu item: moves an item earlier in the Paste Queue")
        case .moveDown: return String(localized: "Move Down", comment: "Actions menu item: moves an item later in the Paste Queue")
        case .removeQueued: return String(localized: "Remove from Queue", comment: "Actions menu item and footer label for Command-Return on a Paste Queue item; clipboard history keeps it")
        }
    }
    var symbol: String {
        switch self {
        case .open: return "arrow.up.forward.app"
        case .reveal, .contents: return "folder"
        case .openInTerminal: return "terminal"
        case .favorite: return "star"
        case .copyPath, .copyName, .copyBundleID, .copyURL, .copyPort, .copyPID, .copyBranch: return "doc.on.clipboard"
        case .configure: return "gearshape"
        case .resetRanking: return "arrow.counterclockwise"
        case .removeWorktree: return "trash"
        case .pruneWorktrees: return "scissors"
        case .editEntry: return "pencil"
        case .deleteEntry: return "trash"
        case .queueClip: return "text.badge.plus"
        case .moveUp: return "arrow.up"
        case .moveDown: return "arrow.down"
        case .removeQueued: return "minus.circle"
        }
    }
    var group: Int {
        switch self {
        case .open, .reveal, .openInTerminal, .contents: return 0
        case .favorite, .queueClip, .moveUp, .moveDown: return 1
        case .copyPath, .copyName, .copyBundleID, .copyURL, .copyPort, .copyPID, .copyBranch: return 2
        case .configure, .resetRanking, .removeWorktree, .pruneWorktrees, .editEntry, .deleteEntry, .removeQueued: return 3
        }
    }
}

/// One entry in the Actions menu: a built-in action, an action a list extension's row offers, or that
/// row's copy, titled by the extension.
enum LauncherMenuEntry: Hashable, Identifiable {
    case item(LauncherItemAction)
    case custom(ExtensionItemAction)
    case copy(String)
    var id: String {
        switch self {
        case .item(let action): return action.rawValue
        case .custom(let action): return "extension-" + action.id
        case .copy: return "extension-copy"
        }
    }
    var symbol: String {
        switch self {
        case .item(let action): return action.symbol
        case .custom: return "puzzlepiece.extension"
        case .copy: return "doc.on.clipboard"
        }
    }
    var group: Int {
        switch self {
        case .item(let action): return action.group
        case .custom: return 1
        case .copy: return 2
        }
    }
}

extension ResultRow {
    var actionURL: URL? {
        switch self {
        case .app(let app): return app.url
        case .file(let file): return file.url
        case .server(let server): return server.url
        case .worktree(let item, _, _): return URL(fileURLWithPath: item.path, isDirectory: true)
        default: return nil
        }
    }
    var supportsActions: Bool {
        if case .extensionItem(let item, _) = self { return !(item.actions ?? []).isEmpty || item.url != nil || item.secondaryURL != nil || item.copy != nil }
        if case .snippet = self { return true }
        if case .quicklink = self { return true }
        if case .clip = self { return true }
        if case .queuedClip = self { return true }
        return actionURL != nil
    }
    var actionTitle: String {
        switch self {
        case .app(let app): return app.name
        case .file(let file): return file.name
        case .server(let server): return "localhost:\(server.port)"
        case .worktree(let item, _, _): return item.name
        case .extensionItem(let item, _): return item.title
        case .snippet(let snippet): return snippet.name
        case .quicklink(let link, _): return link.name
        case .clip(let clip), .queuedClip(let clip, _): return String(clip.text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80)).replacingOccurrences(of: "\n", with: " ")
        default: return ""
        }
    }
    /// What the Actions menu lists for this row: built-in actions, then an extension row's own. A row's
    /// copy follows its links, unless Return already performs it, in which case the first entry is the copy.
    var menuEntries: [LauncherMenuEntry] {
        if case .extensionItem(let item, _) = self {
            let links: [LauncherMenuEntry] = (item.secondaryURL == nil ? [] : [.item(.reveal)]) + (item.url == nil ? [] : [.item(.copyPath)])
            let copy: [LauncherMenuEntry] = item.copy.map { item.returnCopies ? [] : [.copy($0.displayTitle)] } ?? []
            return [.item(.open)] + links + copy + (item.actions ?? []).map { .custom($0) }
        }
        return itemActions.map { .item($0) }
    }
    /// The menu entry Command-Return runs, the same action Command-Return runs from the results.
    var commandReturnEntry: LauncherMenuEntry {
        if case .server = self { return .item(.copyURL) }
        if case .worktree = self { return .item(.copyPath) }
        if case .clip = self { return .item(.queueClip) }
        if case .queuedClip = self { return .item(.removeQueued) }
        return .item(.reveal)
    }
    var itemActions: [LauncherItemAction] {
        switch self {
        case .app: return [.open, .reveal, .contents, .favorite, .copyPath, .copyName, .copyBundleID, .configure, .resetRanking]
        case .file: return [.open, .reveal, .copyPath, .copyName, .resetRanking]
        case .server(let server): return [.open] + (server.executable == nil ? [] : [.reveal]) + [.copyURL, .copyPort, .copyPID]
        case .worktree(let item, _, _):
            if item.stale { return [.copyPath, .pruneWorktrees] }
            return [.reveal, .openInTerminal, .copyPath] + (item.branch == nil ? [] : [.copyBranch]) + (item.locked ? [] : [.removeWorktree])
        case .snippet, .quicklink: return [.open, .editEntry, .deleteEntry]
        case .clip: return [.open, .queueClip]
        case .queuedClip: return [.open, .moveUp, .moveDown, .removeQueued]
        default: return []
        }
    }
}

struct LauncherActionsView: View {
    @ObservedObject var model: LauncherModel
    let target: ResultRow
    let close: () -> Void
    @State private var query = ""
    @State private var selected: LauncherMenuEntry = .item(.open)
    @FocusState private var focused: Bool
    @Environment(\.volantTheme) private var theme

    private func title(_ entry: LauncherMenuEntry) -> String {
        if case .copy(let copy) = entry { return copy }
        guard case .item(let action) = entry else { if case .custom(let custom) = entry { return custom.title }; return "" }
        if action == .open { return target.primaryAction }
        if case .extensionItem = target {
            if action == .reveal { return target.secondaryAction ?? action.title }
            if action == .copyPath { return String(localized: "Copy Link", comment: "Actions menu item for a link in an extension row") }
        }
        if action == .editEntry, case .snippet = target { return String(localized: "Edit Snippet…", comment: "Actions menu item") }
        if action == .editEntry, case .quicklink = target { return String(localized: "Edit Quicklink…", comment: "Actions menu item") }
        if action == .deleteEntry, case .snippet = target { return String(localized: "Delete Snippet…", comment: "Actions menu item: asks first") }
        if action == .deleteEntry, case .quicklink = target { return String(localized: "Delete Quicklink…", comment: "Actions menu item: asks first") }
        if action == .favorite, case .app(let app) = target, model.config.favoriteApps.contains(app.id) { return String(localized: "Remove from Favorites", comment: "Actions menu item") }
        return action.title
    }
    /// An extension row's built-in entries are about links, not files, so they get link symbols.
    private func symbol(_ entry: LauncherMenuEntry) -> String {
        guard case .extensionItem = target, case .item(let action) = entry else { return entry.symbol }
        switch action {
        case .open: return "arrow.up.right.square"
        case .reveal: return "bubble.left.and.bubble.right"
        case .copyPath: return "link"
        default: return entry.symbol
        }
    }
    private var actions: [LauncherMenuEntry] {
        target.menuEntries.filter { query.isEmpty || title($0).localizedCaseInsensitiveContains(query) }
    }
    private func move(_ delta: Int) {
        guard !actions.isEmpty else { return }
        guard let current = actions.firstIndex(of: selected) else { selected = actions[0]; return }
        selected = actions[max(0, min(actions.count - 1, current + delta))]
    }
    private func activate() {
        guard actions.contains(selected) else { return }
        model.performMenuEntry(selected, target: target)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(target.actionTitle).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                .lineLimit(1).padding(12)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 2) {
                        if actions.isEmpty { Text("No matching actions").foregroundStyle(.secondary).padding(16) }
                        ForEach(actions) { action in
                            if let index = actions.firstIndex(of: action), index > 0, actions[index - 1].group != action.group {
                                Divider().padding(.vertical, 5)
                            }
                            Button { model.performMenuEntry(action, target: target) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: symbol(action)).frame(width: 20)
                                    Text(title(action)).lineLimit(1)
                                    Spacer(minLength: 4)
                                    if action == .item(.open) { KeyCap("↩") }
                                    if action == target.commandReturnEntry { KeyCap("⌘"); KeyCap("↩") }
                                }.font(.system(size: 13)).padding(.horizontal, 10).padding(.vertical, 9)
                                    .contentShape(Rectangle())
                                    .background(selected == action ? theme.selection : AnyShapeStyle(Color.clear), in: RoundedRectangle(cornerRadius: 7))
                            }.buttonStyle(.plain).focusable(false).id(action)
                                .accessibilityIdentifier("launcher-action-" + action.id)
                        }
                    }.padding(.horizontal, 8)
                }.frame(maxHeight: min(285, LauncherPanel.size.height - 150))
                .onChange(of: selected) { _, value in proxy.scrollTo(value) }
                .onChange(of: query) { _, _ in selected = actions.first ?? .item(.open); proxy.scrollTo(selected) }
            }
            Divider().padding(.top, 8)
            TextField("Search for actions…", text: $query)
                .textFieldStyle(.plain).focused($focused).padding(12)
                .accessibilityIdentifier("launcher-action-search")
        }
        .frame(width: 330)
        .background(theme.raisedSurface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(theme.separator(0.15)))
        .shadow(color: .black.opacity(0.2), radius: 14, y: 4)
        .onAppear { focused = true }
        .onKeyPress(.downArrow) { move(1); return .handled }
        .onKeyPress(.upArrow) { move(-1); return .handled }
        .onKeyPress(.return, phases: .down) { press in
            if press.modifiers.contains(.command) { model.performMenuEntry(target.commandReturnEntry, target: target) } else { activate() }
            return .handled
        }
        .onKeyPress(.escape) { close(); return .handled }
    }
}
