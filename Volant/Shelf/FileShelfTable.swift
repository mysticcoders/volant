import AppKit
import QuickLookUI
import SwiftUI
import VolantCore

/// The shelf's list. AppKit's table, because it drags several rows at once, drops anywhere, and works
/// with Quick Look and VoiceOver.
struct FileShelfTable: NSViewRepresentable {
    @ObservedObject var store: FileShelfStore

    func makeCoordinator() -> FileShelfController { FileShelfController(store: store) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.documentView = context.coordinator.table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        return scroll
    }

    func updateNSView(_ view: NSScrollView, context: Context) { context.coordinator.show(store.entries) }
}

/// What files may become when dragged out. Copy or alias only: Finder moves a file dragged within one
/// disk whenever it is allowed to, and the shelf promises the originals stay put.
enum FileShelfDrag {
    static let out: NSDragOperation = [.copy, .link]

    /// How to accept a drop, from what its source allows. Never a move.
    static func accepting(_ allowed: NSDragOperation) -> NSDragOperation {
        [.copy, .link, .generic].first { allowed.contains($0) } ?? []
    }
}

/// The table itself: its keys, its menu and its Quick Look panel go to the controller.
final class FileShelfTableView: NSTableView {
    weak var controller: FileShelfController?

    override func keyDown(with event: NSEvent) {
        guard event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { super.keyDown(with: event); return }
        switch event.keyCode {
        case 49: controller?.togglePreview()
        case 51, 117: controller?.removeSelected(nil)
        case 36, 76: controller?.openSelected(nil)
        default: super.keyDown(with: event)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let row = row(at: convert(event.locationInWindow, from: nil))
        guard row >= 0 else { return nil }
        if !selectedRowIndexes.contains(row) { selectRowIndexes([row], byExtendingSelection: false) }
        return controller?.menu()
    }

    override func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { FileShelfDrag.out }
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = controller }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = nil }
}

final class FileShelfController: NSObject, NSTableViewDataSource, NSTableViewDelegate, QLPreviewPanelDataSource, NSMenuItemValidation {
    let table = FileShelfTableView()
    private let store: FileShelfStore
    private(set) var entries: [FileShelfStore.Entry] = []

    init(store: FileShelfStore) {
        self.store = store
        super.init()
        table.controller = self
        table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("file")))
        table.headerView = nil
        table.rowHeight = 40
        table.style = .inset
        table.backgroundColor = .clear
        table.allowsMultipleSelection = true
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(openSelected)
        table.registerForDraggedTypes([.fileURL])
        table.setAccessibilityLabel(CoreCommand.fileShelf.title)
    }

    /// Shows the entries, keeping the selected files selected wherever they are now.
    func show(_ new: [FileShelfStore.Entry]) {
        guard new != entries else { return }
        let selected = Set(selectedEntries.map(\.id))
        entries = new
        table.reloadData()
        table.selectRowIndexes(IndexSet(new.indices.filter { selected.contains(new[$0].id) }), byExtendingSelection: false)
        if QLPreviewPanel.sharedPreviewPanelExists(), QLPreviewPanel.shared().dataSource === self { QLPreviewPanel.shared().reloadData() }
    }

    private var selectedEntries: [FileShelfStore.Entry] { table.selectedRowIndexes.filter(entries.indices.contains).map { entries[$0] } }
    private var selectedURLs: [URL] { selectedEntries.compactMap(\.url) }

    func numberOfRows(in tableView: NSTableView) -> Int { entries.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        NSHostingView(rootView: ThemedRoot { FileShelfRow(entry: self.entries[row]) })
    }

    /// A missing file has nothing to drag.
    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? { entries[row].url.map { $0 as NSURL } }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation: NSTableView.DropOperation) -> NSDragOperation {
        guard (info.draggingSource as? NSTableView) !== tableView else { return [] }
        tableView.setDropRow(-1, dropOperation: .on)
        return FileShelfDrag.accepting(info.draggingSourceOperationMask)
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
        let urls = Self.files(on: info.draggingPasteboard)
        store.add(urls)
        return !urls.isEmpty
    }

    /// The dropped files. Reading them here is also what gives the sandboxed app access to them.
    static func files(on pasteboard: NSPasteboard) -> [URL] {
        pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    func menu() -> NSMenu {
        let menu = NSMenu()
        for (title, action) in [(String(localized: "Open", comment: "Actions menu item"), #selector(openSelected)),
                                (String(localized: "Quick Look", comment: "File Shelf menu item: previews the selected files"), #selector(previewSelected)),
                                (String(localized: "Reveal in Finder", comment: "Actions menu item"), #selector(revealSelected)),
                                (String(localized: "Remove from Shelf", comment: "File Shelf menu item: takes the selected files off the shelf; the files themselves stay"), #selector(removeSelected))] {
            if action == #selector(removeSelected) { menu.addItem(.separator()) }
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
        return menu
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool { item.action == #selector(removeSelected) ? !selectedEntries.isEmpty : !selectedURLs.isEmpty }

    @objc func openSelected(_ sender: Any?) { selectedURLs.forEach { NSWorkspace.shared.open($0) } }
    @objc func revealSelected(_ sender: Any?) { NSWorkspace.shared.activateFileViewerSelecting(selectedURLs) }
    @objc func removeSelected(_ sender: Any?) { store.remove(Set(selectedEntries.map(\.id))) }
    @objc func previewSelected(_ sender: Any?) { if !selectedURLs.isEmpty { QLPreviewPanel.shared().makeKeyAndOrderFront(nil) } }

    func togglePreview() {
        if QLPreviewPanel.sharedPreviewPanelExists(), QLPreviewPanel.shared().isVisible { QLPreviewPanel.shared().orderOut(nil) } else { previewSelected(nil) }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        if QLPreviewPanel.sharedPreviewPanelExists(), QLPreviewPanel.shared().isVisible { QLPreviewPanel.shared().reloadData() }
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { selectedURLs.count }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        selectedURLs.indices.contains(index) ? selectedURLs[index] as NSURL : nil
    }
}

/// One file: its icon, its name, and the folder it is in or that it is missing.
struct FileShelfRow: View {
    let entry: FileShelfStore.Entry

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let url = entry.url { Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable() } else { Image(systemName: "questionmark.folder").resizable().scaledToFit().padding(4).foregroundStyle(.secondary) }
            }
            .frame(width: 28, height: 28)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: entry.item.name).strikethrough(entry.url == nil).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
                if entry.url == nil {
                    Text("Missing", comment: "File Shelf: under a file that can't be found").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                } else {
                    Text(verbatim: entry.item.folderName).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .help(Text(verbatim: entry.item.path))
        .accessibilityElement(children: .combine)
    }
}
