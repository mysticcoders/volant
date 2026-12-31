import Foundation
import Combine
import VolantCore

/// The Mac's notes: VolantCore's `NotesFileStore`, published to SwiftUI, with the Mac's words for failures.
/// The folder is the local one in Application Support, or Volant's iCloud Drive folder while notes sync is on.
final class NotesStore: NotesFileStore, ObservableObject {
    static let unreadableMessage = String(localized: "This note couldn’t be read as UTF-8 Markdown. Check the file’s access and encoding, then retry.")
    let objectWillChange = ObservableObjectPublisher()
    /// Sends the new folder after notes sync moves the store.
    let directoryChanged = PassthroughSubject<URL, Never>()

    /// `searchReader` reads files for background search only; tests inject a slow or gated reader.
    init(directory: URL? = nil, searchReader: @escaping (URL) -> String? = { try? String(contentsOf: $0, encoding: .utf8) }) {
        super.init(directory: directory ?? NotesLocation.local, messages: Self.messages, searchReader: searchReader)
    }

    override func stateWillChange() { objectWillChange.send() }

    /// Switches to another notes folder after every edit has reached disk. Returns false, and stays put,
    /// while any save is failing, so an unsaved edit is never left behind in the old folder.
    @discardableResult
    override func relocate(to folder: URL) -> Bool {
        let before = directory
        let moved = super.relocate(to: folder)
        if directory != before { directoryChanged.send(directory) }
        return moved
    }

    private static var messages: Messages {
        Messages(
            unreadableNote: unreadableMessage,
            unreadableFolder: String(localized: "The notes folder couldn’t be read. Existing notes and unsaved edits have been kept. Check folder access, then retry."),
            unreadableCount: { count in String(localized: "\(count) unreadable notes. Files and pins have been kept.", comment: "Notes load status; needs a plural variant for one note") },
            couldNotCreate: { reason in String(localized: "Could not create note: \(reason)") },
            couldNotSave: { reason in String(localized: "Could not save note: \(reason)") },
            couldNotTrash: { reason in String(localized: "Could not move note to Trash: \(reason)") })
    }
}

extension Note {
    var title: String {
        if readError != nil { return url.lastPathComponent }
        if heading.isEmpty {
            return downloading ? String(localized: "Downloading…", comment: "Title of an iCloud note not yet on this Mac")
                               : String(localized: "Untitled", comment: "Title of a note with no heading")
        }
        return heading
    }

    var preview: String {
        readError ?? (downloading && excerpt.isEmpty ? String(localized: "From iCloud", comment: "Preview of an iCloud note not yet on this Mac") : excerpt)
    }
}
