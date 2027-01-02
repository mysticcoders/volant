import AppKit
import VolantCore

/// What the Paste Queue does as a whole, listed under its items.
enum PasteQueueAction: String, CaseIterable, Hashable {
    case copyLines, copyList, clear

    var title: String {
        switch self {
        case .copyLines: return String(localized: "Copy All as Lines", comment: "Paste Queue row: copies every queued text, one per line")
        case .copyList: return String(localized: "Copy All as List", comment: "Paste Queue row: copies every queued text as a Markdown list")
        case .clear: return String(localized: "Clear Paste Queue", comment: "Paste Queue row: removes every queued item; clipboard history keeps them")
        }
    }

    var symbol: String {
        switch self {
        case .copyLines: return "text.alignleft"
        case .copyList: return "list.bullet"
        case .clear: return "xmark.circle"
        }
    }

    /// How the texts are joined, or nil for an action that copies nothing.
    var format: PasteQueueFormat? {
        switch self {
        case .copyLines: return .lines
        case .copyList: return .list
        case .clear: return nil
        }
    }
}

/// The Paste Queue: clipboard items set aside to paste in order. Command-Return adds one from clipboard
/// history, `queue` lists them, and copying one, from its row or with the Copy Next shortcut, takes it
/// off. The items are decrypted copies held in memory only, and go when history is cleared or Volant quits.
extension LauncherModel {
    var showingPasteQueue: Bool {
        scope == nil && LauncherRouting.pasteQueuePhrases.contains(query.trimmingCharacters(in: .whitespaces).lowercased())
    }

    /// Lists the queue, keeping the selected row by identity, or the same position once its row has gone.
    func refreshPasteQueueResults() {
        guard showingPasteQueue else { return }
        let selected = selectedRow?.id, position = selection
        let clips = pasteQueue.items.enumerated().map { ResultRow.queuedClip($0.element, position: $0.offset + 1) }
        let actions = PasteQueueAction.allCases.filter { $0.format == nil || clips.count > 1 }.map(ResultRow.pasteQueue)
        sections = clips.isEmpty ? [] : [ResultSection(title: CoreCommand.pasteQueue.title, rows: clips, showsKinds: false),
                                         ResultSection(title: String(localized: "Actions", comment: "Launcher section title for what can be done with the whole Paste Queue"), rows: actions, showsKinds: false)]
        notice = clips.isEmpty ? String(localized: "Nothing queued. In clipboard history, press ⌘↩ to add an item.", comment: "Launcher notice when the Paste Queue is empty") : nil
        selection = selected.flatMap { id in rows.firstIndex { $0.id == id } } ?? min(position, max(0, rows.count - 1))
    }

    /// Adds a clipboard item and says how many are waiting; the launcher stays open to add more.
    func addToPasteQueue(_ clip: ClipEntry) {
        switch pasteQueue.add(clip) {
        case .added: actionFeedback = String(localized: "Added. Items in Paste Queue: \(pasteQueue.items.count)", comment: "Footer feedback after adding a clipboard item to the Paste Queue; the value is how many items it holds")
        case .duplicate: actionFeedback = String(localized: "Already in Paste Queue.", comment: "Footer feedback: the clipboard item was queued before")
        case .full: actionFeedback = String(localized: "Paste Queue is full.", comment: "Footer feedback: no more clipboard items can be queued")
        }
    }

    func removeFromPasteQueue(_ clip: ClipEntry) {
        pasteQueue.take(clip.id)
        refreshPasteQueueResults()
    }

    func moveInPasteQueue(_ clip: ClipEntry, by offset: Int) {
        pasteQueue.move(clip.id, by: offset)
        refreshPasteQueueResults()
    }

    /// Empties the queue, for its own row and when clipboard history is cleared.
    func clearPasteQueue() {
        pasteQueue.clear()
        refreshPasteQueueResults()
    }

    /// Puts an item on the clipboard, as choosing it in clipboard history does.
    func copyClip(_ clip: ClipEntry) {
        if clip.kind == .image, let data = clip.imageData { copyImage(data) } else { copyText(clip.text) }
    }

    /// Copies every queued text together and empties the queue. Images can't be joined with text, so a
    /// queue holding one is left alone. True when the launcher should close.
    func performPasteQueue(_ action: PasteQueueAction) -> Bool {
        guard let format = action.format else { clearPasteQueue(); return false }
        guard pasteQueue.items.allSatisfy({ $0.kind == .text }) else {
            actionFeedback = String(localized: "Images can’t be combined. Copy them one at a time.", comment: "Footer feedback: the Paste Queue holds an image, so its items can't be copied together")
            return false
        }
        copyText(format.combine(pasteQueue.items.map(\.text)))
        clearPasteQueue()
        return true
    }

    /// The Copy Next shortcut: puts the next item on the clipboard, ready for the owner's own ⌘V, and
    /// returns what to show. Nothing is pasted for them, so this needs no Accessibility access.
    func copyNextFromPasteQueue() -> (message: String, copied: Bool) {
        guard let clip = pasteQueue.takeFirst() else {
            return (String(localized: "Paste Queue is empty.", comment: "Shown briefly when the Copy Next shortcut finds nothing queued"), false)
        }
        copyClip(clip)
        refreshPasteQueueResults()
        let ready = String(localized: "Press ⌘V to paste. Items left: \(pasteQueue.items.count)", comment: "Shown briefly after the Copy Next shortcut puts the next Paste Queue item on the clipboard; the value is how many are still queued")
        return (ready, true)
    }
}
