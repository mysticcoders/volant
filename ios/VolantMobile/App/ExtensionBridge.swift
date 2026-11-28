import Foundation
import Combine
import WidgetKit
import VolantCore

/// Keeps the widgets and Shortcuts in step with the app: writes the notes snapshot to the App Group
/// a moment after the list or pins change, reloads widget timelines when it changed, and moves
/// notes the share extension left in the inbox into the notes folder.
@MainActor
final class ExtensionBridge {
    private let model: NotesModel
    private var changes: AnyCancellable?
    /// The snapshot last handed to `writer`, so an unchanged list costs no file work.
    private var last: NotesSnapshot?
    private let writer = DispatchQueue(label: "com.mysticcoders.volant.snapshot", qos: .utility)

    init(model: NotesModel) {
        self.model = model
        changes = model.objectWillChange
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.publishNow(datesMatter: false) }
        publishNow(datesMatter: false)
    }

    /// Publishes the list as it is now, dates included, as the app leaves the foreground.
    func publishNow(datesMatter: Bool = true) {
        publish(model.store.notes, pinned: model.pinned, datesMatter: datesMatter)
    }

    /// Titles and dates for every readable note, previews for the most recent few. Typing changes a
    /// note's date at every pause, so while the app is in use a snapshot that differs only in dates
    /// is not written; `publishNow` brings the dates up to date. The file is written, and widget
    /// timelines reloaded, off the main thread.
    private func publish(_ notes: [Note], pinned: Set<String>, datesMatter: Bool = false) {
        let ready = notes.filter { $0.readError == nil && !$0.downloading }.sorted { $0.modified > $1.modified }
        let items = ready.map { NotesSnapshot.Item(id: $0.id, title: $0.title, preview: NoteRow.plain($0.preview), modified: $0.modified, pinned: pinned.contains($0.id)) }
        let recent = Array((items.filter(\.pinned) + items.filter { !$0.pinned }).prefix(NotesSnapshot.recentLimit))
        let snapshot = NotesSnapshot(recent: recent, all: items.map { .init(id: $0.id, title: $0.title, preview: "", modified: $0.modified, pinned: $0.pinned) })
        guard snapshot != last else { return }
        if !datesMatter, let last, snapshot.sameContent(as: last) { return }
        last = snapshot
        writer.async {
            if AppGroup.write(snapshot, to: AppGroup.snapshotFile, onlyIfChanged: true) { WidgetCenter.shared.reloadAllTimelines() }
        }
    }

    /// Moves inbox notes into the notes folder, handing them to iCloud when that is where notes live.
    /// A note whose name is already taken stays in the inbox for the next try.
    func importInbox() {
        guard let inbox = AppGroup.inbox else { return }
        let folder = model.store.directory, toICloud = model.location.isICloud, store = model.store
        Task.detached(priority: .utility) {
            if NoteWriter.moveNotes(from: inbox, to: folder, ubiquitous: toICloud) > 0 { await MainActor.run { store.reloadInBackground() } }
        }
    }
}

extension AppRouter {
    /// Follows a `volant://` link from a widget, control, Shortcut or the share extension. The
    /// keyboard's dictate link is handled at the app root, which exists before the notes folder
    /// is resolved.
    func handle(_ link: DeepLink, model: NotesModel) {
        guard link != .dictate else { return }
        showingSettings = false
        switch link {
        case .newNote:
            newNote(in: model)
        case .note(let id):
            if !model.store.notes.contains(where: { $0.id == id }) { model.store.reload() }
            if model.store.notes.contains(where: { $0.id == id }) { open(noteID: id, in: model) } else { tab = .notes }
        case .search:
            tab = .search
        case .tool(let name):
            guard let tool = Tool(rawValue: name) else { return }
            if tool == .notes { tab = .notes; return }
            tab = .home
            toolPath = [tool]
        case .dictate:
            break
        }
    }
}
