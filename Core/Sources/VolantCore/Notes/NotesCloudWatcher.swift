import Foundation

/// Watches an iCloud notes folder with a metadata query and calls `onChange` on the main thread when another
/// device adds, changes or removes a note. Notes that are not on this device yet arrive as placeholders, so
/// the watcher asks for each one to download. Create and release it on the main thread.
public final class NotesCloudWatcher {
    private let query = NSMetadataQuery()
    private let folder: String
    private let onChange: () -> Void
    private var observers: [NSObjectProtocol] = []

    public init(folder: URL, onChange: @escaping () -> Void) {
        self.folder = folder.standardizedFileURL.path
        self.onChange = onChange
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K LIKE '*.md'", NSMetadataItemFSNameKey)
        for name in [NSNotification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: query, queue: .main) { [weak self] _ in self?.refresh() })
        }
        query.start()
    }

    deinit {
        query.stop()
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    /// Requests download of every note in the folder that is not current, then reports the change.
    private func refresh() {
        query.disableUpdates()
        defer { query.enableUpdates() }
        for case let item as NSMetadataItem in query.results {
            guard let url = item.value(forAttribute: NSMetadataItemURLKey) as? URL,
                  url.deletingLastPathComponent().standardizedFileURL.path == folder,
                  item.value(forAttribute: NSMetadataUbiquitousItemDownloadingStatusKey) as? String != NSMetadataUbiquitousItemDownloadingStatusCurrent
            else { continue }
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        }
        onChange()
    }
}
