import Foundation
import VolantCore

/// Where notes live: the Notes folder in Volant's iCloud Drive container when iCloud is available,
/// otherwise the local Documents folder. The container is public, so the same folder shows up as
/// iCloud Drive > Volant > Notes in Finder on the Mac and in the Files app.
enum NotesLocation {
    struct Resolved {
        let directory: URL
        let isICloud: Bool
    }

    /// Resolves the container off the main thread, as Apple requires, and moves any notes left in
    /// the local folder into iCloud. A note whose name already exists in iCloud stays local.
    static func resolve() async -> Resolved {
        await Task.detached(priority: .userInitiated) {
            let local = NotesStore.defaultDirectory
            guard let container = FileManager.default.url(forUbiquityContainerIdentifier: NoteWriter.containerID) else {
                return Resolved(directory: local, isICloud: false)
            }
            let cloud = NoteWriter.cloudNotesFolder(in: container)
            try? FileManager.default.createDirectory(at: cloud, withIntermediateDirectories: true)
            NoteWriter.moveNotes(from: local, to: cloud, ubiquitous: true)
            return Resolved(directory: cloud, isICloud: true)
        }.value
    }
}
