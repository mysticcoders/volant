import AppKit
import SwiftUI
import VolantCore

/// The File Shelf window: a small floating panel that holds files between apps. It never activates
/// Volant, so the app being dragged from or to stays in front, and it stays open until closed.
final class FileShelfPanel: NSPanel {
    static let size = NSSize(width: 280, height: 340)
    let store: FileShelfStore

    init(store: FileShelfStore) {
        self.store = store
        super.init(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.titled, .closable, .resizable, .nonactivatingPanel, .utilityWindow], backing: .buffered, defer: false)
        title = CoreCommand.fileShelf.title
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        minSize = NSSize(width: 220, height: 200)
        contentView = NSHostingView(rootView: ThemedRoot { FileShelfView(store: store) })
        if !setFrameUsingName("VolantFileShelf") { center() }
        setFrameAutosaveName("VolantFileShelf")
    }

    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { close() }

    /// Shows or hides the shelf. During a drag it opens beside the pointer and leaves the keyboard alone,
    /// so the drag carries on and can be dropped straight onto it.
    func toggle(dragging: Bool = NSEvent.pressedMouseButtons & 1 != 0, pointer: NSPoint = NSEvent.mouseLocation) {
        if isVisible && !dragging { close(); return }
        store.refresh()
        guard dragging else { makeKeyAndOrderFront(nil); return }
        if !frame.contains(pointer), let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main {
            setFrameOrigin(Self.origin(beside: pointer, size: frame.size, in: screen.visibleFrame))
        }
        orderFrontRegardless()
    }

    /// A little right of the pointer, or left of it near the screen's right edge, always fully on screen.
    static func origin(beside pointer: NSPoint, size: NSSize, in area: NSRect) -> NSPoint {
        let gap: CGFloat = 24
        let right = pointer.x + gap
        let x = right + size.width <= area.maxX ? right : pointer.x - gap - size.width
        return NSPoint(x: min(max(area.minX, x), max(area.minX, area.maxX - size.width)),
                       y: min(max(area.minY, pointer.y - size.height / 2), max(area.minY, area.maxY - size.height)))
    }
}

struct FileShelfView: View {
    @ObservedObject var store: FileShelfStore
    @Environment(\.volantTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            FileShelfTable(store: store)
                .overlay { if store.entries.isEmpty { empty.allowsHitTesting(false) } }
            if !store.entries.isEmpty || store.problem != nil {
                Divider()
                HStack {
                    if let problem = store.problem { Text(verbatim: problem).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2) }
                    Spacer(minLength: 4)
                    if !store.entries.isEmpty {
                        Button(String(localized: "Clear Shelf", comment: "File Shelf button: takes every file off the shelf; the files themselves stay")) { store.clear() }
                            .buttonStyle(.borderless)
                            .controlSize(.small)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
        }
        .background(theme.windowBackground)
    }

    private var empty: some View {
        VStack(spacing: 6) {
            Image(systemName: "tray.and.arrow.down").font(.system(size: 26)).foregroundStyle(.secondary).padding(.bottom, 4)
            Text("Drop files here", comment: "File Shelf: title while it is empty").font(.system(size: 13, weight: .medium))
            Text("They stay where they are. Drag them out when you need them.", comment: "File Shelf: what dropping files on it does")
                .font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(24)
    }
}
