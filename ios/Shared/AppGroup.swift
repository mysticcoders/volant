import Foundation

/// What the app, its widgets and its share extension exchange through the App Group container:
/// a snapshot of the notes list for widgets and Shortcuts, and an inbox for notes saved while
/// iCloud could not be reached.
enum AppGroup {
    static let id = "group.com.mysticcoders.volant"

    /// The settings the app and its extensions share, as one suite.
    static let defaults = UserDefaults(suiteName: id)
    static let snapshotFile = "notes-snapshot.json"

    static var container: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) }
    static var inbox: URL? { container?.appendingPathComponent("Inbox", isDirectory: true) }

    /// A file in the container, by name.
    static func url(_ name: String) -> URL? { container?.appendingPathComponent(name) }

    /// The JSON file's value, or nil when the file is missing, unreadable or of another shape.
    static func read<T: Decodable>(_ type: T.Type = T.self, from name: String) -> T? {
        guard let url = url(name), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    /// Writes the value as a JSON file, readable once the device has been unlocked after a restart.
    /// With `onlyIfChanged`, a value equal to the stored one is not written again. Returns whether
    /// the file was written.
    @discardableResult
    static func write<T: Codable & Equatable>(_ value: T, to name: String, onlyIfChanged: Bool = false) -> Bool {
        guard let url = url(name) else { return false }
        if onlyIfChanged, read(T.self, from: name) == value { return false }
        guard let data = try? JSONEncoder().encode(value) else { return false }
        return (try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
    }

    /// The last snapshot the app wrote, or an empty one before the app has run.
    static func readSnapshot() -> NotesSnapshot { read(from: snapshotFile) ?? .empty }
}

/// The notes list as widgets and Shortcuts see it: titles and dates for every note, with previews
/// only for the few shown in widgets. Note text itself never goes into the App Group.
struct NotesSnapshot: Codable, Equatable {
    struct Item: Codable, Equatable, Hashable, Identifiable {
        let id: String
        let title: String
        let preview: String
        let modified: Date
        let pinned: Bool
    }

    var recent: [Item]
    var all: [Item]

    static let empty = NotesSnapshot(recent: [], all: [])
    static let recentLimit = 8

    /// Whether both snapshots list the same notes in the same order with the same titles, previews
    /// and pins, whatever their dates.
    func sameContent(as other: NotesSnapshot) -> Bool {
        func content(_ items: [Item]) -> [[String]] { items.map { [$0.id, $0.title, $0.preview, $0.pinned ? "pinned" : ""] } }
        return content(recent) == content(other.recent) && content(all) == content(other.all)
    }
}

/// Writes a new note from outside the app. The note goes straight into the iCloud notes folder
/// when this process can reach it, so it appears on the Mac at once; otherwise it waits in the
/// App Group inbox until the app next opens and moves it into the notes folder.
enum NoteWriter {
    static let containerID = "iCloud.com.mysticcoders.volant"

    /// A name in the notes store's scheme: the day for people, a random suffix for uniqueness.
    static func fileName(now: Date = Date()) -> String {
        "\(now.formatted(.iso8601.year().month().day()))-\(UUID().uuidString.prefix(8)).md"
    }

    /// Markdown for a title and body: the title as a heading when there is one.
    static func markdown(title: String, body: String) -> String {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty { return body + "\n" }
        return body.isEmpty ? "# \(title)\n" : "# \(title)\n\n\(body)\n"
    }

    /// The notes folder inside the iCloud container, which Files and Finder show as Volant > Notes.
    static func cloudNotesFolder(in container: URL) -> URL {
        container.appendingPathComponent("Documents/Notes", isDirectory: true)
    }

    /// Saves the text as a new note and returns its file name. Call off the main thread: finding the
    /// iCloud container can block.
    static func save(_ text: String) throws -> (id: String, inICloud: Bool) {
        let name = fileName()
        if let container = FileManager.default.url(forUbiquityContainerIdentifier: containerID) {
            let folder = cloudNotesFolder(in: container)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try write(text, to: folder.appendingPathComponent(name))
            return (name, true)
        }
        guard let inbox = AppGroup.inbox else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        try text.write(to: inbox.appendingPathComponent(name), atomically: true, encoding: .utf8)
        return (name, false)
    }

    /// Writes a note through a file coordinator, so iCloud never uploads or replaces a half-written one.
    static func write(_ text: String, to url: URL) throws {
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { target in
            do { try text.write(to: target, atomically: true, encoding: .utf8) } catch { writeError = error }
        }
        if let error = writeError ?? coordinationError { throw error }
    }

    /// Moves every Markdown note in `source` into `folder`, handing each to iCloud with
    /// `setUbiquitous` when `ubiquitous`, which moves the file and starts its upload. A note whose
    /// name is already taken stays where it is for the next try. Returns how many moved.
    @discardableResult
    static func moveNotes(from source: URL, to folder: URL, ubiquitous: Bool) -> Int {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: source, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return 0 }
        var moved = 0
        for url in urls where url.pathExtension == "md" {
            let target = folder.appendingPathComponent(url.lastPathComponent)
            guard !fm.fileExists(atPath: target.path) else { continue }
            do {
                if ubiquitous { try fm.setUbiquitous(true, itemAt: url, destinationURL: target) } else { try fm.moveItem(at: url, to: target) }
                moved += 1
            } catch {
                continue
            }
        }
        return moved
    }
}

/// Places in the app that widgets, controls and Shortcuts can open, as `volant://` links.
enum DeepLink: Equatable {
    case newNote
    case note(String)
    case search
    case tool(String)
    /// Opened by the Volant keyboard to listen for its latest request.
    case dictate

    static let scheme = "volant"

    var url: URL {
        switch self {
        case .newNote: URL(string: "volant://new")!
        case .note(let id): URL(string: "volant://note/\(id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id)")!
        case .search: URL(string: "volant://search")!
        case .tool(let name): URL(string: "volant://tool/\(name)")!
        case .dictate: URL(string: "volant://dictate")!
        }
    }

    init?(_ url: URL) {
        guard url.scheme == Self.scheme else { return nil }
        let value = url.pathComponents.dropFirst().first
        switch url.host() {
        case "new": self = .newNote
        case "search": self = .search
        case "dictate": self = .dictate
        case "note": guard let value else { return nil }; self = .note(value)
        case "tool": guard let value else { return nil }; self = .tool(value)
        default: return nil
        }
    }
}

/// Hands a deep link from an App Intent running in the app's process to the app's views. A link
/// posted before the views exist, on a cold launch, waits in `pending` until they read it.
@MainActor
enum DeepLinkCenter {
    static let notification = Notification.Name("VolantDeepLink")
    static var pending: DeepLink?

    static func post(_ link: DeepLink) {
        pending = link
        NotificationCenter.default.post(name: notification, object: nil)
    }

    static func take() -> DeepLink? {
        defer { pending = nil }
        return pending
    }
}
