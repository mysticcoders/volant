import CryptoKit
import Foundation
import VolantCore
@testable import Volant

/// Holds file searches until a step answers them. Cancelling is ignored on purpose, so replies for
/// abandoned searches still arrive and the launcher has to refuse them itself.
private final class HeldFileSearch: FileSearch {
    var asked: (String, @escaping (SearchResult) -> Void) -> Void = { _, _ in }

    init() { super.init(home: .unavailable) }

    override func search(_ term: String, completion: @escaping (SearchResult) -> Void) { asked(term, completion) }
    override func cancel() {}
}

/// The launcher driven one step at a time, with everything outside it replaced: apps, files, contacts and
/// clipboard items are fictional, and launches, copies and app commands are recorded, never performed.
/// Steps call the model the way `LauncherView` and `LauncherPanel` do; the key events themselves, and
/// SwiftUI's focus, are outside it. Nothing waits on the run loop, so a trace always plays the same way.
@MainActor
final class LauncherSimulation {
    /// Ordinary typing over apps, commands, files, contacts and sums, with late replies and choices.
    static let searchAlphabet = "aannoottll" + "11+" + "bbc" + "dddu" + "rrr" + "ek" + "ffgpqq" + ".." + "SL"
    /// Entering and leaving the Contacts, Files and Clipboard scopes around the same typing.
    static let scopeAlphabet = "CCFFPP" + "tttabb" + "rrrr" + "eee" + "ddu" + "k" + "ffgpqq" + ".."

    /// Queuing clipboard items, reordering the Paste Queue and copying from it, between other searches.
    static let queueAlphabet = "VVVQQQQ" + "wwwwww" + "MNN" + "dddu" + "rr" + "x" + "ek" + "tb" + "."

    /// A file or contact search waiting for its answer, and the search it belongs to.
    private struct Request {
        let search: Int
        let answer: () -> Void
    }

    private static let apps = ["Nota", "Notal", "Atlan", "Talon", "Lantana", "Total Notation"].map {
        AppEntry(id: "/Applications/\($0).app", name: $0, url: URL(fileURLWithPath: "/Applications/\($0).app"), lastUsed: nil)
    }
    /// Two contacts whose names start with whatever was typed, so contacts take part in every search.
    private static func contacts(_ term: String) -> [ContactEntry] {
        ["Fictional", "Example"].map { surname in
            let name = "\(term.capitalized) \(surname)"
            return ContactEntry(id: name, name: name, organization: "Example Co",
                                fields: [ContactField(id: name + "-email", kind: .email, label: "work", value: "\(term).\(surname)@example.com".lowercased())])
        }
    }

    private let root: URL
    private let clipboard: ClipboardStore
    private let notes: NotesStore
    private let usage: UsageStore
    private var model: LauncherModel!
    private var files: [Request] = []
    private var people: [Request] = []
    private var effects: [String] = []
    private var dismissals = 0
    /// The clipboard items that should be queued, in order.
    private var queued: [Int64] = []
    /// Counts searches, so a held request knows whether the launcher has moved on.
    private var search = 0

    /// `clipboard` and `notes` are only read, so one pair serves every trace; what was chosen is fresh.
    init(root: URL, clipboard: ClipboardStore, notes: NotesStore) {
        self.root = root
        self.clipboard = clipboard
        self.notes = notes
        usage = UsageStore(url: root.appendingPathComponent("usage-\(UUID().uuidString).sqlite"))
        model = makeModel { [weak self] request in self?.files.append(request) } person: { [weak self] request in self?.people.append(request) }
    }

    /// Four fictional clipboard items that the typing step `t` matches.
    static func fixtures(in root: URL) -> (clipboard: ClipboardStore, notes: NotesStore) {
        let clipboard = ClipboardStore(retention: 10, storageURL: root.appendingPathComponent("clips.sqlite"), encryptionKey: SymmetricKey(size: .bits256))
        clipboard.record("fictional total")
        clipboard.record("fictional address")
        clipboard.record("tentative date")
        clipboard.record("tan fictional invoice")
        return (clipboard, NotesStore(directory: root.appendingPathComponent("Notes")))
    }

    /// Plays a trace from a clean launcher and returns the first rule it breaks.
    static func run(_ trace: String, root: URL, clipboard: ClipboardStore, notes: NotesStore) -> SimulationFailure? {
        let simulation = LauncherSimulation(root: root, clipboard: clipboard, notes: notes)
        for (index, step) in trace.enumerated() {
            if let failure = simulation.perform(step) ?? simulation.brokenRule() {
                return SimulationFailure(rule: failure.rule, detail: "step \(index + 1) (\(step)), query “\(simulation.model.query)”: \(failure.detail)")
            }
        }
        return nil
    }

    /// A launcher just summoned, whose searches are handed over unanswered.
    private func makeModel(file: @escaping (Request) -> Void, person: @escaping (Request) -> Void) -> LauncherModel {
        let held = HeldFileSearch()
        held.asked = { [weak self] term, completion in
            let found = ["\(term)-plan.txt", "\(term)-notes.txt"].map {
                FileEntry(id: "/fictional/\($0)", name: $0, url: URL(fileURLWithPath: "/fictional/\($0)"), kind: "Plain Text")
            }
            file(Request(search: self?.search ?? 0) { completion(.success(found)) })
        }
        let model = LauncherModel(index: AppIndex(entries: Self.apps, launch: { [weak self] in self?.effects.append("launch \($0.id)") }),
                                  clipboard: clipboard, notes: notes, config: Preferences(), usage: usage, files: held) { [weak self] in
            self?.effects.append("command \($0)")
        }
        model.extensions = ExtensionManager(configURL: root.appendingPathComponent("config.json"), roots: [],
                                            directory: root.appendingPathComponent("Extensions"), dataDirectory: root.appendingPathComponent("ExtensionData"))
        model.appleShortcuts.loadOverride = { $0([], nil) }
        model.searchContacts = { [weak self] term, _, completion in
            let found = Self.contacts(term)
            person(Request(search: self?.search ?? 0) { completion(found) })
        }
        model.copyText = { [weak self] in self?.effects.append("copy \($0)") }
        model.openURL = { [weak self] in self?.effects.append("open \($0)") }
        model.dismiss = { [weak self] in self?.dismissals += 1 }
        model.isPresented = true
        model.reset()
        return model
    }

    /// Performs one step, or nothing when it does not apply, and returns a rule that step itself broke.
    private func perform(_ step: Character) -> SimulationFailure? {
        switch step {
        case "C": return type("clipboard")
        case "F": return type("files")
        case "P": return type("people")
        case "S": return type("sleep")
        case "L": return type("lock screen")
        case "V": return type("clip")
        case "Q": return type("queue")
        case "w": return pressCommandReturn()
        case "M": return moveQueued(-1)
        case "N": return moveQueued(1)
        case "x": return copyNext()
        case "b": return deleteBackward()
        case "c": return type("")
        case "d": move(1); return nil
        case "u": move(-1); return nil
        case "k": model.toggleActions(); return nil
        case "e": escape(); return nil
        case "r": return pressReturn()
        case "f": return answer(&files, newest: false)
        case "g": return answer(&files, newest: true)
        case "p": return answer(&people, newest: false)
        case "q": return answer(&people, newest: true)
        case ".": return settle()
        default: return type(model.query + String(step))
        }
    }

    /// Runs an edit that may start a new search, which makes every held request an old one.
    private func edit(_ change: () -> Void) {
        let before = (model.query, model.scope)
        search += 1
        change()
        if before.0 == model.query && before.1 == model.scope { search -= 1 }
    }

    private func type(_ text: String) -> SimulationFailure? {
        guard text != model.query else { return nil }
        edit { model.query = text }
        guard model.selection == 0 else { return SimulationFailure(rule: "a new query selects its first result", detail: "selected row \(model.selection)") }
        return nil
    }

    /// Delete: on an empty field inside a scope it leaves the scope, as in `LauncherPanel`.
    private func deleteBackward() -> SimulationFailure? {
        if model.query.isEmpty { edit { model.exitScope() }; return nil }
        return type(String(model.query.dropLast()))
    }

    private func move(_ delta: Int) {
        guard model.actionTarget == nil else { return }
        model.moveSelection(delta)
    }

    /// Escape, in the order `LauncherView` tries for the states a trace can reach.
    private func escape() {
        if model.actionTarget != nil { model.actionTarget = nil; return }
        var left = false
        edit { left = model.backOutOfScope() }
        if !left { reopen() }
    }

    /// Closes the launcher and summons it again.
    private func reopen() {
        search += 1
        model.reset()
    }

    /// Return on the selected row. Rows whose action would reach the real Mac, such as a System Settings
    /// pane, are skipped. The rest must do exactly what their own row says, once.
    private func pressReturn() -> SimulationFailure? {
        guard model.actionTarget == nil, let row = model.selectedRow else { return nil }
        let expected: String
        var closes = true
        switch row {
        case .app(let app): expected = "launch \(app.id)"
        case .clip(let clip): expected = "copy \(clip.text)"
        case .queuedClip(let clip, _): expected = "copy \(clip.text)"; queued.removeAll { $0 == clip.id }
        case .pasteQueue(let action) where action.format != nil:
            expected = "copy \(action.format?.combine(model.pasteQueue.items.map(\.text)) ?? "")"
            queued = []
        case .contact(let contact): expected = "copy \(contact.primaryField?.value ?? "")"
        case .calculation(let answer, _): expected = "copy \(answer.copyText)"
        case .systemAction(let action): expected = "command \(LauncherAction.systemAction(action))"; closes = false
        case .core(let command) where SearchScope(command: command) != nil: return enterScope(SearchScope(command: command))
        default: return nil
        }
        effects = []
        dismissals = 0
        model.activateSelection()
        guard effects == [expected], dismissals == (closes ? 1 : 0) else {
            return SimulationFailure(rule: "Return runs the selected row once", detail: "expected \(expected), saw \(effects) and \(dismissals) dismissals")
        }
        reopen()
        return nil
    }

    /// Command-Return, for the rows it queues or takes off the queue; other rows would reach the real Mac.
    private func pressCommandReturn() -> SimulationFailure? {
        guard model.actionTarget == nil else { return nil }
        switch model.selectedRow {
        case .clip(let clip)?: if !queued.contains(clip.id) { queued.append(clip.id) }
        case .queuedClip(let clip, _)?: queued.removeAll { $0 == clip.id }
        default: return nil
        }
        model.activateSecondary()
        return nil
    }

    private func moveQueued(_ offset: Int) -> SimulationFailure? {
        guard case .queuedClip(let clip, _)? = model.selectedRow, let row = model.selectedRow, let index = queued.firstIndex(of: clip.id) else { return nil }
        if queued.indices.contains(index + offset) { queued.swapAt(index, index + offset) }
        model.performAction(offset < 0 ? .moveUp : .moveDown, target: row)
        guard model.selectedRow?.id == row.id else { return SimulationFailure(rule: "a moved item stays selected", detail: "\(row.id) became \(model.selectedRow?.id ?? "nothing")") }
        return nil
    }

    private func copyNext() -> SimulationFailure? {
        effects = []
        let result = model.copyNextFromPasteQueue()
        guard result.copied == !queued.isEmpty, effects.count == (queued.isEmpty ? 0 : 1) else {
            return SimulationFailure(rule: "Copy Next copies one item when any are queued", detail: "\(queued.count) queued, copied \(effects.count)")
        }
        queued = Array(queued.dropFirst())
        return nil
    }

    private func enterScope(_ scope: SearchScope?) -> SimulationFailure? {
        edit { model.activateSelection() }
        guard model.searchScope == scope, model.query.isEmpty else {
            return SimulationFailure(rule: "Return on a scope's command enters it", detail: "inside \(String(describing: model.searchScope))")
        }
        return nil
    }

    /// Delivers one held reply. An old one must change nothing; a current one must keep the selection.
    private func answer(_ requests: inout [Request], newest: Bool) -> SimulationFailure? {
        guard !requests.isEmpty else { return nil }
        let request = newest ? requests.removeLast() : requests.removeFirst()
        let rows = model.rows.map(\.id), selected = model.selectedRow?.id, target = model.actionTarget?.id
        request.answer()
        let now = model.rows.map(\.id)
        if let target, now.contains(target), model.actionTarget?.id != target {
            return SimulationFailure(rule: "a late reply leaves open Actions alone", detail: "Actions closed on \(target)")
        }
        if request.search != search, now != rows || model.selectedRow?.id != selected {
            return SimulationFailure(rule: "an old reply changes nothing", detail: "\(rows) became \(now)")
        }
        if let selected, now.contains(selected), model.selectedRow?.id != selected {
            return SimulationFailure(rule: "a late reply keeps the selection", detail: "\(selected) became \(model.selectedRow?.id ?? "nothing")")
        }
        return nil
    }

    /// Answers everything, then checks the rows match a new launcher asked the same thing at once, so
    /// nothing earlier in the trace leaks into them. A sum's briefly held answer is the exception.
    private func settle() -> SimulationFailure? {
        while !files.isEmpty { if let failure = answer(&files, newest: false) { return failure } }
        while !people.isEmpty { if let failure = answer(&people, newest: false) { return failure } }
        guard model.heldCalculation == nil, !model.showingPasteQueue else { return nil }
        var waiting: [Request] = []
        let fresh = makeModel { waiting.append($0) } person: { waiting.append($0) }
        if let scope = model.searchScope { fresh.enterSearchScope(scope, input: model.query) } else { fresh.query = model.query }
        waiting.forEach { $0.answer() }
        guard fresh.rows.map(\.id) == model.rows.map(\.id) else {
            return SimulationFailure(rule: "results depend only on the query", detail: "\(model.rows.map(\.id)) but a new launcher shows \(fresh.rows.map(\.id))")
        }
        return nil
    }

    /// The rules that hold after every step.
    private func brokenRule() -> SimulationFailure? {
        let rows = model.rows.map(\.id)
        if rows.isEmpty ? model.selection != 0 : !rows.indices.contains(model.selection) {
            return SimulationFailure(rule: "the selection is a visible row", detail: "row \(model.selection) of \(rows.count)")
        }
        if Set(rows).count != rows.count { return SimulationFailure(rule: "each result appears once", detail: "\(rows)") }
        let waiting = model.pasteQueue.items.map(\.id)
        let listed = model.rows.compactMap { row -> Int64? in if case .queuedClip(let clip, _) = row { return clip.id }; return nil }
        if waiting != queued || listed != (model.showingPasteQueue ? queued : []) {
            return SimulationFailure(rule: "the Paste Queue keeps its order", detail: "expected \(queued), holds \(waiting), lists \(listed)")
        }
        if let target = model.actionTarget, target.id != model.selectedRow?.id {
            return SimulationFailure(rule: "open Actions belong to the selected row", detail: "\(target.id), with \(model.selectedRow?.id ?? "nothing") selected")
        }
        if model.scope == nil, !model.showingClipboard, let chosen = usage.choice(forQuery: model.query), rows.contains(chosen), rows.first != chosen {
            return SimulationFailure(rule: "the learned choice comes first", detail: "\(chosen) in \(rows)")
        }
        return nil
    }
}
