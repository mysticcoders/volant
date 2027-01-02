import SwiftUI
import Carbon.HIToolbox
import VolantCore

/// Patches one global binding without discarding edits elsewhere in configuration.
enum GlobalShortcutStore {
    /// Every built-in global binding by configuration key, so duplicate checks here and in app
    /// shortcuts cannot drift apart.
    static func bindings(_ config: Preferences) -> [String: String] {
        ["summonHotKey": config.summonHotKey, "notesHotKey": config.notesHotKey,
         "emojiHotKey": config.emojiHotKey, "talkHotKey": config.talkHotKey,
         "lockScreenHotKey": config.lockScreenHotKey, "sleepDisplaysHotKey": config.sleepDisplaysHotKey,
         "focusHotKey": config.focusHotKey, "pasteQueueHotKey": config.pasteQueueHotKey, "fileShelfHotKey": config.fileShelfHotKey,
         "streamConnectionHotKey": config.streamConnectionHotKey]
    }

    static func save(key: String, value: String, expectedValue: String, at url: URL,
                     available: (KeyCombo) -> Bool) throws {
        let data = try Data(contentsOf: url)
        let config = try JSONDecoder().decode(Preferences.self, from: data)
        let bindings = bindings(config)
        guard bindings.keys.contains(key) else { throw BindingFailure(message: String(localized: "Unknown global shortcut.")) }
        let current = bindings[key] ?? ""
        guard current == expectedValue else { throw BindingFailure(message: String(localized: "This shortcut changed in the configuration file. Reload Configuration before saving again.")) }
        if !value.isEmpty {
        guard let combo = KeyCombo(parsing: value), combo.carbonModifiers & UInt32(cmdKey | controlKey | optionKey) != 0 else {
            throw BindingFailure(message: String(localized: "Include Command, Control or Option with a key."))
        }
        let others = bindings.filter { $0.key != key }.map(\.value)
        guard !(others + config.appHotKeys.map(\.hotKey)).contains(where: { KeyCombo(parsing: $0) == combo }) else {
            throw BindingFailure(message: String(localized: "That shortcut is already assigned in Volant."))
        }
        guard combo == KeyCombo(parsing: current) || available(combo) else {
            throw BindingFailure(message: String(localized: "macOS or another app is using that shortcut. Choose another combination."))
        }
        }
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw CocoaError(.fileReadCorruptFile) }
        object[key] = value
        let updated = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        _ = try JSONDecoder().decode(Preferences.self, from: updated)
        try updated.write(to: url, options: .atomic)
    }
}

struct GlobalShortcutRow: View {
    let title: String
    let key: String
    let value: String
    let configURL: URL
    let onChange: () -> Void
    var body: some View {
        LabeledContent(title) {
            ShortcutControl(title: title, value: value) { replacement in
                try GlobalShortcutStore.save(key: key, value: replacement, expectedValue: value, at: configURL,
                                             available: { HotKeyCenter.shared.isAvailable($0) })
                onChange()
            }.frame(width: 160)
        }
    }
}
