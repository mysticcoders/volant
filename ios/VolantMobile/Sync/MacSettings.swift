import Foundation
import Combine
import UIKit
import VolantCore

/// Snippets and quicklinks shared with the Mac through the iCloud key-value store its settings sync
/// uses (`settings.snippets`, `settings.quicklinks`, each a SettingsSync envelope). Edits here are
/// written back as a newer envelope, which a Mac with sync on adopts like a change from another Mac.
/// Entries are edited as raw JSON objects, so fields this app does not know survive the round trip.
@MainActor
final class MacSettings: ObservableObject {
    enum State: Equatable { case loading, unavailable, empty, ready }

    @Published private(set) var snippets: [Snippet] = []
    @Published private(set) var quicklinks: [Quicklink] = []
    @Published private(set) var updated: Date?
    @Published private(set) var state: State = .loading
    @Published private(set) var vocabularyCount = 0
    private let store = NSUbiquitousKeyValueStore.default
    private var rawSnippets: [[String: Any]] = []
    private var rawLinks: [[String: Any]] = []
    private var observer: NSObjectProtocol?

    init() {
        if let path = UserDefaults.standard.string(forKey: "fixtureMacSettings") {
            loadFixture(URL(fileURLWithPath: path))
            return
        }
        observer = NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                                          object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.load() }
        }
        store.synchronize()
        load()
    }

    /// Reads both keys. An account without iCloud reads as unavailable; a store the Mac never wrote reads as empty.
    func load() {
        guard FileManager.default.ubiquityIdentityToken != nil else { state = .unavailable; return }
        let snippetEntry = Self.entry(Self.snippetsKey, in: store)
        let linkEntry = Self.entry(Self.quicklinksKey, in: store)
        snippets = Self.read(Self.snippetsKey, in: store) ?? []
        quicklinks = Self.read(Self.quicklinksKey, in: store) ?? []
        rawSnippets = snippetEntry.flatMap { try? JSONSerialization.jsonObject(with: $0.value) as? [[String: Any]] } ?? snippets.map(Self.object)
        rawLinks = linkEntry.flatMap { try? JSONSerialization.jsonObject(with: $0.value) as? [[String: Any]] } ?? quicklinks.map(Self.object)
        if rawSnippets.count != snippets.count { rawSnippets = snippets.map(Self.object) }
        if rawLinks.count != quicklinks.count { rawLinks = quicklinks.map(Self.object) }
        updated = [snippetEntry?.modified, linkEntry?.modified].compactMap { $0 }.max()
        state = snippetEntry == nil && linkEntry == nil ? .empty : .ready
        let vocabulary = Self.dictationVocabulary(in: store)
        vocabularyCount = vocabulary.count
        KeyboardDictationSettings.writeVocabulary(vocabulary)
        KeyboardSnippet.writeAll(snippets.map { KeyboardSnippet(name: $0.name, body: $0.body) })
    }

    static let snippetsKey = "snippets"
    static let quicklinksKey = "quicklinks"

    /// The settings sync envelope the Mac stored for one setting (`settings.<key>`), or nil when it never wrote one.
    nonisolated static func entry(_ key: String, in store: NSUbiquitousKeyValueStore = .default) -> SettingsSync.Entry? {
        SettingsSync.Entry(propertyList: store.object(forKey: "settings." + key))
    }

    /// One synced setting decoded from its envelope, for the app's views and for intents that run
    /// without them. `synchronizing` asks iCloud for the latest values first, for a process that
    /// has only just started.
    nonisolated static func read<T: Decodable>(_ key: String, in store: NSUbiquitousKeyValueStore = .default, synchronizing: Bool = false) -> T? {
        if synchronizing { store.synchronize() }
        return entry(key, in: store).flatMap { try? JSONDecoder().decode(T.self, from: $0.value) }
    }

    /// The dictation vocabulary the Mac shares through settings sync (`settings.dictationVocabulary`),
    /// read only, so phone dictation writes the owner's words the way the Mac does.
    static func dictationVocabulary(in store: NSUbiquitousKeyValueStore = .default) -> [DictationVocabularyEntry] {
        DictationVocabulary.normalized(read("dictationVocabulary", in: store) ?? [])
    }

    /// Fictional snippets and quicklinks from a JSON file, for simulator screenshots (`-fixtureMacSettings <path>`).
    /// The iCloud store is never read or written in this mode.
    private func loadFixture(_ url: URL) {
        struct Fixture: Decodable { let snippets: [Snippet]; let quicklinks: [Quicklink] }
        guard let data = try? Data(contentsOf: url), let fixture = try? JSONDecoder().decode(Fixture.self, from: data) else { return }
        snippets = fixture.snippets
        quicklinks = fixture.quicklinks
        rawSnippets = snippets.map(Self.object)
        rawLinks = quicklinks.map(Self.object)
        updated = Date().addingTimeInterval(-300)
        state = .ready
    }

    /// Whether edits can be sent: iCloud is signed in and the store has been read.
    var canEdit: Bool { state == .ready || state == .empty }

    /// Adds a snippet, or replaces `original`. The original is found again in the list as it is now,
    /// never by a remembered position, since a sync from the Mac can reorder the list between drawing
    /// a row and acting on it. An original that is gone is added as new, so the edit is not lost.
    func save(_ snippet: Snippet, replacing original: Snippet?) {
        var list = rawSnippets
        let index = original.flatMap { snippets.firstIndex(of: $0) }
        var object = index.map { list[$0] } ?? [:]
        object["name"] = snippet.name
        object["keyword"] = snippet.keyword
        object["body"] = snippet.body
        if let index { list[index] = object } else { list.append(object) }
        write(Self.snippetsKey, list)
    }

    /// Deletes the snippet, or does nothing when it is no longer in the list.
    func delete(_ snippet: Snippet) {
        guard let index = snippets.firstIndex(of: snippet) else { return }
        var list = rawSnippets
        list.remove(at: index)
        write(Self.snippetsKey, list)
    }

    /// Adds a quicklink, or replaces `original`, found again by value as for snippets.
    func save(_ link: Quicklink, replacing original: Quicklink?) {
        var list = rawLinks
        let index = original.flatMap { quicklinks.firstIndex(of: $0) }
        var object = index.map { list[$0] } ?? [:]
        object["name"] = link.name
        object["url"] = link.url
        if let index { list[index] = object } else { list.append(object) }
        write(Self.quicklinksKey, list)
    }

    /// Deletes the quicklink, or does nothing when it is no longer in the list.
    func delete(_ link: Quicklink) {
        guard let index = quicklinks.firstIndex(of: link) else { return }
        var list = rawLinks
        list.remove(at: index)
        write(Self.quicklinksKey, list)
    }

    /// Stores the list as a canonical, newer envelope, then reads it back. A list that would not
    /// decode as the Mac expects is never sent.
    private func write(_ key: String, _ list: [[String: Any]]) {
        guard let value = try? SettingsSync.canonical(list),
              (key == Self.snippetsKey ? (try? JSONDecoder().decode([Snippet].self, from: value)) != nil
                                 : (try? JSONDecoder().decode([Quicklink].self, from: value)) != nil) else { return }
        store.set(SettingsSync.Entry(value: value, modified: Date()).propertyList, forKey: "settings." + key)
        store.synchronize()
        load()
    }

    private static func object(_ snippet: Snippet) -> [String: Any] {
        ["name": snippet.name, "keyword": snippet.keyword, "body": snippet.body]
    }

    private static func object(_ link: Quicklink) -> [String: Any] {
        ["name": link.name, "url": link.url]
    }

    /// Asks iCloud for the latest values, for pull to refresh.
    func refresh() {
        store.synchronize()
        load()
    }
}
