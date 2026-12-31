import Foundation

/// A file's modification date and byte size when it was last read, used to reuse unchanged notes.
public struct NoteStamp: Hashable, Sendable {
    public let modified: Date
    public let size: Int

    public init(modified: Date, size: Int) {
        self.modified = modified
        self.size = size
    }
}

/// One Markdown file. Listed notes keep only their title, preview and stamp; `text` is resident
/// only for the open note and unsaved edits, and is nil for unreadable files and for iCloud notes
/// that are not on this device yet, which are listed as downloading and never read until they arrive.
public struct Note: Identifiable, Hashable, Sendable {
    public static let previewLimit = 200
    public let id: String
    public var url: URL
    public private(set) var text: String?
    public var modified: Date
    /// Why the file could not be read, in the app's words; nil for a readable note.
    public var readError: String?
    public var stamp: NoteStamp?
    public var downloading = false
    /// The first non-empty line without heading markers, or empty. Each app words the title of a note without one.
    public private(set) var heading = ""
    /// The second non-empty line, capped for one-line rows.
    public private(set) var excerpt = ""

    public init(id: String, url: URL, text: String?, modified: Date, readError: String? = nil, stamp: NoteStamp? = nil) {
        self.id = id
        self.url = url
        self.modified = modified
        self.readError = readError
        self.stamp = stamp
        if let text { load(text) }
    }

    /// Makes the full text resident and refreshes the title and preview derived from it.
    public mutating func load(_ text: String) {
        self.text = text
        (heading, excerpt) = Self.summary(of: text)
    }

    /// Releases the full text while keeping the title and preview for listing.
    public mutating func unload() {
        text = nil
    }

    /// Whether the stored title or preview contains the term. Both are cut from lines of the text, so this is a
    /// provisional full-text match shown at once; the background scan confirms it.
    public func summaryContains(_ term: String) -> Bool {
        readError == nil && (heading.localizedCaseInsensitiveContains(term) || excerpt.localizedCaseInsensitiveContains(term))
    }

    /// Title from the first non-empty line without heading markers (empty when there is none), preview from the
    /// second. Scans only as far as those two lines; the preview is capped because rows show one line.
    public static func summary(of text: String) -> (heading: String, excerpt: String) {
        var lines: [String] = []
        var rest = text[...]
        while lines.count < 2, !rest.isEmpty {
            let end = rest.firstIndex(of: "\n") ?? rest.endIndex
            let line = rest[..<end].trimmingCharacters(in: .whitespaces)
            if !line.isEmpty { lines.append(line) }
            rest = end == rest.endIndex ? rest[end...] : rest[rest.index(after: end)...]
        }
        let cleaned = (lines.first ?? "").drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
        return (String(cleaned.prefix(80)), lines.count > 1 ? String(lines[1].prefix(previewLimit)) : "")
    }
}

/// Cancellation handle for one background notes search; a cancelled search never delivers results.
public final class NotesSearchTask {
    private let lock = NSLock()
    private var cancelled = false

    public func cancel() { lock.withLock { cancelled = true } }

    public var isCancelled: Bool { lock.withLock { cancelled } }
}

/// Plain Markdown files in a folder, one per note, shared by Volant for Mac and for iPhone. Writes go through
/// one serial queue; reload never discards an edit that has not reached disk yet. Only the open note and dirty
/// notes keep their full text in memory; reload reuses notes whose modification date and size are unchanged.
/// Search answers at once from what is resident and reads other files on a background queue, one at a time.
///
/// VolantCore has no Combine, so the store publishes nothing itself: it calls `stateWillChange` before each
/// change to what views show, and each app's subclass forwards that to its `ObservableObject` publisher. The
/// words shown for failures come from the app as `Messages`, so they stay in the app's own string catalog.
/// State is read and changed on the main thread, apart from building a store, which may happen on any one thread.
open class NotesFileStore {
    /// The words the store shows for failures, supplied by the app.
    public struct Messages {
        public var unreadableNote: String
        public var unreadableFolder: String
        public var unreadableCount: (Int) -> String
        public var couldNotCreate: (String) -> String
        public var couldNotSave: (String) -> String
        public var couldNotTrash: (String) -> String

        public init(unreadableNote: String, unreadableFolder: String, unreadableCount: @escaping (Int) -> String,
                    couldNotCreate: @escaping (String) -> String, couldNotSave: @escaping (String) -> String,
                    couldNotTrash: @escaping (String) -> String) {
            self.unreadableNote = unreadableNote
            self.unreadableFolder = unreadableFolder
            self.unreadableCount = unreadableCount
            self.couldNotCreate = couldNotCreate
            self.couldNotSave = couldNotSave
            self.couldNotTrash = couldNotTrash
        }
    }

    public private(set) var notes: [Note] = [] { willSet { stateWillChange() } didSet { generation += 1 } }
    /// Changes whenever the list changes, so a background search started on an older list is redone.
    public private(set) var generation = 0
    public var lastError: String? = nil { willSet { stateWillChange() } }
    public private(set) var saveErrors: [String: String] = [:] { willSet { stateWillChange() } }
    public private(set) var loadError: String? { willSet { stateWillChange() } }
    public var loadMessage: String? {
        if let loadError { return loadError }
        let count = notes.filter { $0.readError != nil }.count
        return count == 0 ? nil : messages.unreadableCount(count)
    }
    public private(set) var directory: URL { willSet { stateWillChange() } }
    public let messages: Messages
    private let io = DispatchQueue(label: "com.mysticcoders.volant.notes", qos: .utility)
    private var pendingSave: [String: DispatchWorkItem] = [:]
    public private(set) var dirtyText: [String: String] = [:] { willSet { stateWillChange() } }
    public private(set) var openID: String?
    /// Counts the changes a folder read in progress cannot merge: a note created, deleted or opened, or a reload.
    private var structure = 0
    private var reloading = false
    private var reloadAgain = false
    private let searchQueue = DispatchQueue(label: "com.mysticcoders.volant.notes.search", qos: .userInitiated)
    private let searchReader: (URL) -> String?
    private var scanned: [String: [String: (stamp: NoteStamp, matched: Bool)]] = [:]
    private var scannedTerms: [String] = []
    private static let rememberedTerms = 4
    private static let stampKeys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
    private static let listingKeys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .ubiquitousItemDownloadingStatusKey]
    private static let placeholderSuffix = ".icloud"

    /// `searchReader` reads files for background search only; tests inject a slow or gated reader.
    public init(directory: URL, messages: Messages, searchReader: @escaping (URL) -> String? = { try? String(contentsOf: $0, encoding: .utf8) }) {
        self.searchReader = searchReader
        self.directory = directory
        self.messages = messages
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
        reload()
    }

    /// Called on the main thread before a change to anything a view shows. Subclasses forward it to their publisher.
    open func stateWillChange() {}

    /// A name for a new note: the day for people, a random suffix for uniqueness.
    open func newFileName() -> String {
        "\(Date().formatted(.iso8601.year().month().day()))-\(UUID().uuidString.prefix(8)).md"
    }

    /// Writes a note through a file coordinator, so iCloud never uploads or replaces a half-written one.
    open func writeFile(_ text: String, to url: URL) throws {
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { target in
            do { try text.write(to: target, atomically: true, encoding: .utf8) } catch { writeError = error }
        }
        if let error = writeError ?? coordinationError { throw error }
    }

    /// Where a trashed note goes on iPhone and iPad, which have no system Trash for app files: a hidden folder
    /// beside the notes, which reload skips and the Files app can show.
    public var trashDirectory: URL { directory.appendingPathComponent(".Trash", isDirectory: true) }

    /// Moves a note's file out of the folder: to the system Trash on the Mac, to `trashDirectory` elsewhere.
    open func trashFile(at url: URL) throws {
        let fm = FileManager.default
        #if os(macOS)
        try fm.trashItem(at: url, resultingItemURL: nil)
        #else
        try fm.createDirectory(at: trashDirectory, withIntermediateDirectories: true)
        var target = trashDirectory.appendingPathComponent(url.lastPathComponent)
        if fm.fileExists(atPath: target.path) {
            target = trashDirectory.appendingPathComponent("\(UUID().uuidString.prefix(8))-\(url.lastPathComponent)")
        }
        try fm.moveItem(at: url, to: target)
        #endif
    }

    /// Re-reads the folder before returning, for callers that need the list at once. Notes with unsaved edits keep
    /// their in-memory text; the disk copy never wins over a pending edit. Clean notes whose modification date and
    /// size match the last read are reused without reading the file; unreadable notes are always read again so Retry
    /// can restore them. Routine refreshes use `reloadInBackground`, which keeps this work off the main thread.
    public func reload() {
        structure += 1
        let request = reloadRequest()
        apply(Self.list(request), dirtyAtRead: request.dirty)
    }

    /// Re-reads the folder on the store's file queue and applies the result on the main thread, with `reload`'s
    /// guarantees. The read shares the queue with saves, so it never sees a half-written note. A note created,
    /// deleted or opened while the folder was being read makes that read stale, and it is done again; so is a
    /// request that arrives while one is running. Edits typed meanwhile are merged when the result is applied.
    public func reloadInBackground() {
        guard !reloading else { reloadAgain = true; return }
        reloading = true
        let request = reloadRequest(), structure = structure
        io.async { [weak self] in
            let listed = Self.list(request)
            Task { @MainActor in
                guard let self else { return }
                self.reloading = false
                if self.structure != structure || self.reloadAgain {
                    self.reloadAgain = false
                    self.reloadInBackground()
                    return
                }
                self.apply(listed, dirtyAtRead: request.dirty)
            }
        }
    }

    /// What reading the folder needs from the store, taken on the main thread.
    private struct ReloadRequest {
        let directory: URL
        let previous: [String: Note]
        let dirty: Set<String>
        let openID: String?
        let unreadable: String
    }

    private func reloadRequest() -> ReloadRequest {
        ReloadRequest(directory: directory, previous: Dictionary(notes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
                      dirty: Set(dirtyText.keys), openID: openID, unreadable: messages.unreadableNote)
    }

    /// Lists the folder and reads the notes that changed, touching no store state, so it can run on any queue.
    /// Returns nil when the folder cannot be listed. A note with unsaved edits is listed without being read;
    /// `apply` gives it its in-memory text.
    private static func list(_ request: ReloadRequest) -> [Note]? {
        let unreadable = request.unreadable
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: request.directory, includingPropertiesForKeys: listingKeys, options: []) else { return nil }
        let previous = request.previous
        var seen = Set<String>()
        return urls
            .compactMap { Self.listing(of: $0, in: request.directory) }
            .filter { seen.insert($0.url.lastPathComponent).inserted }
            .map { listed -> Note in
                let url = listed.url
                let id = url.lastPathComponent
                if request.dirty.contains(id) {
                    return Note(id: id, url: url, text: nil, modified: previous[id]?.modified ?? .distantPast)
                }
                if listed.pending {
                    try? fm.startDownloadingUbiquitousItem(at: url)
                    if var known = previous[id], known.readError == nil {
                        known.downloading = true
                        known.unload()
                        return known
                    }
                    var note = Note(id: id, url: url, text: nil, modified: listed.modified ?? previous[id]?.modified ?? .distantPast)
                    note.downloading = true
                    return note
                }
                let stamp = Self.stamp(of: url)
                if var known = previous[id], known.readError == nil, let stamp, known.stamp == stamp {
                    known.url = url
                    known.downloading = false
                    if id != request.openID { known.unload() }
                    return known
                }
                guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                    return Note(id: id, url: url, text: nil, modified: previous[id]?.modified ?? .distantPast, readError: unreadable)
                }
                var note = Note(id: id, url: url, text: text, modified: stamp?.modified ?? .distantPast, stamp: stamp)
                if id != request.openID { note.unload() }
                return note
            }
    }

    /// Makes a folder read the list, on the main thread. A note with unsaved edits now takes its in-memory text,
    /// whatever the disk holds; one whose edits were saved while the folder was being read keeps the note already
    /// in memory, since the read skipped its file; and a note with unsaved edits that is missing from the folder
    /// stays listed.
    private func apply(_ listed: [Note]?, dirtyAtRead: Set<String>) {
        guard let listed else {
            loadError = messages.unreadableFolder
            return
        }
        loadError = nil
        let current = Dictionary(notes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var fresh = listed.map { note -> Note in
            if let dirty = dirtyText[note.id] { return Note(id: note.id, url: note.url, text: dirty, modified: Date()) }
            if dirtyAtRead.contains(note.id) { return current[note.id] ?? note }
            return note
        }
        let known = Set(fresh.map(\.id))
        for note in notes where dirtyText[note.id] != nil && !known.contains(note.id) { fresh.append(note) }
        notes = fresh.sorted { $0.modified > $1.modified }
    }

    /// The note a directory entry stands for: a Markdown file, or an iCloud placeholder (`.name.md.icloud`) for a
    /// note not downloaded yet. `pending` marks notes whose contents are not on this device, so reading them would
    /// block until iCloud delivers them. Other hidden files, such as the .Trash folder, are not notes.
    private static func listing(of url: URL, in directory: URL) -> (url: URL, pending: Bool, modified: Date?)? {
        let name = url.lastPathComponent
        let values = try? url.resourceValues(forKeys: Set(listingKeys))
        if name.hasPrefix("."), name.hasSuffix(".md" + placeholderSuffix) {
            let real = String(name.dropFirst().dropLast(placeholderSuffix.count))
            return (directory.appendingPathComponent(real), true, values?.contentModificationDate)
        }
        guard !name.hasPrefix("."), url.pathExtension == "md" else { return nil }
        let status = values?.ubiquitousItemDownloadingStatus
        return (url, status != nil && status != .current, values?.contentModificationDate)
    }

    /// Reads a file's modification date and size; taken before reading so a later change is never masked.
    private static func stamp(of url: URL) -> NoteStamp? {
        guard let values = try? url.resourceValues(forKeys: stampKeys),
              let modified = values.contentModificationDate, let size = values.fileSize else { return nil }
        return NoteStamp(modified: modified, size: size)
    }

    /// Makes one note's full text resident for editing and releases the previously open clean note. A file that can
    /// no longer be read becomes the read-only placeholder instead of an empty editor.
    public func open(_ id: String?) {
        openID = id
        structure += 1
        var updated = notes
        var changed = false
        for index in updated.indices where updated[index].text != nil && updated[index].id != id && dirtyText[updated[index].id] == nil {
            updated[index].unload()
            changed = true
        }
        if let id, let index = updated.firstIndex(where: { $0.id == id }), updated[index].readError == nil, !updated[index].downloading, updated[index].text == nil {
            var url = updated[index].url
            url.removeAllCachedResourceValues()
            let stamp = Self.stamp(of: url)
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                updated[index].load(text)
                updated[index].stamp = stamp
            } else {
                updated[index].readError = messages.unreadableNote
            }
            changed = true
        }
        if changed { notes = updated }
    }

    /// Full Markdown for a note: resident text when loaded, otherwise read from disk without retaining it.
    public func text(of id: String) -> String? {
        guard let note = notes.first(where: { $0.id == id }), note.readError == nil, !note.downloading || dirtyText[id] != nil else { return nil }
        return dirtyText[id] ?? note.text ?? searchReader(note.url)
    }

    /// Filenames are unique by construction: a date prefix for humans, a UUID suffix for safety.
    @discardableResult
    public func create(initialText: String = "") -> Note {
        var url = directory.appendingPathComponent(newFileName())
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent(newFileName())
        }
        do {
            try initialText.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            dirtyText[url.lastPathComponent] = initialText
            saveErrors[url.lastPathComponent] = messages.couldNotCreate(error.localizedDescription)
        }
        let note = Note(id: url.lastPathComponent, url: url, text: initialText, modified: Date())
        structure += 1
        notes.insert(note, at: 0)
        return note
    }

    public func update(_ id: String, text: String) {
        guard let i = notes.firstIndex(where: { $0.id == id }), notes[i].readError == nil, !notes[i].downloading else { return }
        var note = notes[i]
        note.load(text)
        note.modified = Date()
        note.stamp = nil
        notes[i] = note
        dirtyText[id] = text
        let url = note.url
        pendingSave[id]?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let error = self.write(text, to: url)
            DispatchQueue.main.async { self.didWrite(text, id: id, error: error) }
        }
        pendingSave[id] = work
        io.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    /// Writes through a file coordinator so iCloud never uploads or replaces a half-written note.
    private func write(_ text: String, to url: URL) -> String? {
        do {
            try writeFile(text, to: url)
            return nil
        } catch {
            return messages.couldNotSave(error.localizedDescription)
        }
    }

    /// Clears dirty state once the latest text reached disk; a saved note that is not open releases its text.
    private func didWrite(_ text: String, id: String, error: String?) {
        guard dirtyText[id] == text, let i = notes.firstIndex(where: { $0.id == id }) else { return }
        if let error { saveErrors[id] = error; return }
        dirtyText[id] = nil
        saveErrors[id] = nil
        if id != openID { notes[i].unload() }
    }

    /// Retries every dirty note, including failed creation, and completes state updates before returning.
    public func flush() {
        pendingSave.values.forEach { $0.cancel() }
        pendingSave.removeAll()
        io.sync {}
        for (id, text) in dirtyText {
            guard let url = notes.first(where: { $0.id == id })?.url else { continue }
            let error = io.sync { write(text, to: url) }
            didWrite(text, id: id, error: error)
        }
    }

    /// Points the store at another folder and lists it, after writing out pending edits. Returns false, changing
    /// nothing, while any edit cannot be saved.
    @discardableResult
    open func relocate(to folder: URL) -> Bool {
        guard folder.standardizedFileURL != directory.standardizedFileURL else { return true }
        flush()
        guard dirtyText.isEmpty else { return false }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        scanned.removeAll()
        scannedTerms.removeAll()
        notes = []
        directory = folder
        reload()
        open(openID)
        return true
    }

    public func delete(_ id: String) {
        guard let i = notes.firstIndex(where: { $0.id == id }), notes[i].readError == nil else { return }
        // Drain writes before trashing so a queued save cannot recreate the deleted file.
        flush()
        guard dirtyText[id] == nil else { return }
        let url = notes[i].url
        do {
            try trashFile(at: url)
            structure += 1
            notes.remove(at: i)
            lastError = nil
        } catch {
            lastError = messages.couldNotTrash(error.localizedDescription)
        }
    }

    /// Notes matching the term, in list order, up to the limit, without reading any file. Resident text, unreadable
    /// filenames and remembered scan results are exact; other notes match provisionally by title or preview until
    /// `searchFiles` reads them.
    public func search(_ term: String, limit: Int = 8) -> [Note] {
        let t = term.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return Array(notes.prefix(limit)) }
        var found: [Note] = []
        for note in notes {
            guard found.count < limit else { break }
            if knownMatch(note, t) ?? note.summaryContains(t) { found.append(note) }
        }
        return found
    }

    /// Completes `search` by reading the files whose match is unknown on a background queue, in list order, until
    /// `limit` matches are certain. Delivers the final list on the main queue only if the returned task was not
    /// cancelled; if the list changed meanwhile, the search is redone against the new list. Returns nil, and delivers
    /// nothing, when no file needs reading, since `search` is already final.
    @discardableResult
    public func searchFiles(_ term: String, limit: Int = 8, completion: @escaping ([Note]) -> Void) -> NotesSearchTask? {
        let t = term.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, notes.contains(where: { knownMatch($0, t) == nil }) else { return nil }
        let task = NotesSearchTask()
        scan(t, limit: limit, task: task, completion: completion)
        return task
    }

    /// Reads the undecided files for one search off the main queue and delivers the exact list if still wanted.
    private func scan(_ t: String, limit: Int, task: NotesSearchTask, completion: @escaping ([Note]) -> Void) {
        let plan = notes.map { note -> (id: String, url: URL, stamp: NoteStamp?, known: Bool?) in
            (note.id, note.url, note.stamp, knownMatch(note, t))
        }
        guard plan.contains(where: { $0.known == nil }) else { completion(search(t, limit: limit)); return }
        let generation = generation, read = searchReader
        searchQueue.async { [weak self] in
            var results: [String: (stamp: NoteStamp?, matched: Bool)] = [:]
            var matches = 0
            for entry in plan {
                if matches >= limit || task.isCancelled { break }
                if let known = entry.known {
                    if known { matches += 1 }
                    continue
                }
                let matched = autoreleasepool { read(entry.url)?.localizedCaseInsensitiveContains(t) ?? false }
                results[entry.id] = (entry.stamp, matched)
                if matched { matches += 1 }
            }
            DispatchQueue.main.async {
                guard let self, !task.isCancelled else { return }
                guard self.generation == generation else {
                    self.scan(t, limit: limit, task: task, completion: completion)
                    return
                }
                self.remember(results, for: t)
                var found: [Note] = []
                for note in self.notes {
                    guard found.count < limit else { break }
                    if self.knownMatch(note, t) ?? results[note.id]?.matched ?? false { found.append(note) }
                }
                completion(found)
            }
        }
    }

    /// An exact match decided without reading a file, or nil when the file must be read.
    private func knownMatch(_ note: Note, _ term: String) -> Bool? {
        if note.readError != nil { return note.id.localizedCaseInsensitiveContains(term) }
        if note.downloading { return note.summaryContains(term) }
        if let text = note.text { return text.localizedCaseInsensitiveContains(term) }
        if let stamp = note.stamp, let cached = scanned[term]?[note.id], cached.stamp == stamp { return cached.matched }
        return nil
    }

    /// Keeps scan results per file for the few most recent terms while each file's stamp is unchanged, so repeated
    /// renders of one query do not reread the notebook. Only booleans are kept, never text.
    private func remember(_ results: [String: (stamp: NoteStamp?, matched: Bool)], for term: String) {
        scannedTerms.removeAll { $0 == term }
        scannedTerms.append(term)
        while scannedTerms.count > Self.rememberedTerms { scanned[scannedTerms.removeFirst()] = nil }
        for (id, result) in results {
            if let stamp = result.stamp { scanned[term, default: [:]][id] = (stamp, result.matched) }
        }
    }
}
