import Foundation
import Combine
import VolantCore

/// The iPhone's notes: VolantCore's `NotesFileStore`, published to SwiftUI, with this app's words for
/// failures. The folder is the iCloud container's Notes folder (see `NotesLocation`) or the local
/// Documents folder, and files are named and written by `NoteWriter`, as the share extension and
/// Shortcuts do.
final class NotesStore: NotesFileStore, ObservableObject {
    static let unreadableMessage = String(localized: "This note couldn’t be read as UTF-8 Markdown. Check the file’s access and encoding, then retry.")
    let objectWillChange = ObservableObjectPublisher()

    /// Documents/Notes, which the Files app shows under On My iPhone > Volant.
    static var defaultDirectory: URL {
        URL.documentsDirectory.appendingPathComponent("Notes", isDirectory: true)
    }

    /// `searchReader` reads files for background search only.
    init(directory: URL? = nil, searchReader: @escaping (URL) -> String? = { try? String(contentsOf: $0, encoding: .utf8) }) {
        super.init(directory: directory ?? Self.defaultDirectory, messages: Self.messages, searchReader: searchReader)
    }

    override func stateWillChange() { objectWillChange.send() }

    override func newFileName() -> String { NoteWriter.fileName() }

    override func writeFile(_ text: String, to url: URL) throws { try NoteWriter.write(text, to: url) }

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
        if heading.isEmpty { return downloading ? String(localized: "Downloading…") : String(localized: "Untitled", comment: "Title of a note with no heading") }
        return heading
    }

    var preview: String { readError ?? (downloading && excerpt.isEmpty ? String(localized: "From iCloud") : excerpt) }
}
