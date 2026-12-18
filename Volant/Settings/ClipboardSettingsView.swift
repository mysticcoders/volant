import SwiftUI
import VolantCore

/// Settings › Clipboard: how many copied items history keeps, what it never records, and Clear.
/// The length is `clipboardRetention`, which iCloud settings sync carries, patched against the value
/// shown so a stale copy is refused. Clear empties the running app's store after confirming.
struct ClipboardSettingsView: View {
    let config: Preferences
    let configURL: URL
    let apply: (() throws -> Void) -> Void
    /// Empties clipboard history; nil in fixtures, which then show no Clear button.
    let clear: (() -> Void)?
    @State private var confirmingClear = false
    @State private var cleared = false

    /// Lengths to choose from around the default of 500, plus a value set in config.json by hand.
    private var choices: [Int] {
        let presets = [50, 100, 250, 500, 1000]
        let current = max(Preferences.minimumClipboardRetention, config.clipboardRetention)
        return presets.contains(current) ? presets : (presets + [current]).sorted()
    }

    var body: some View {
        Form {
            Section {
                Picker(selection: Binding(get: { max(Preferences.minimumClipboardRetention, config.clipboardRetention) }, set: save)) {
                    ForEach(choices, id: \.self) { count in
                        Text("\(count, specifier: "%lld") items", comment: "Settings › Clipboard: a clipboard history length choice; the value is a number of copied items").tag(count)
                    }
                } label: {
                    Text("Keep", comment: "Settings › Clipboard: how many copied items clipboard history keeps")
                    Text("Older items are removed as you copy new ones.", comment: "Settings › Clipboard: description of the history length")
                }
                .accessibilityIdentifier("settings-clipboard-retention")
                .settingAnchor(.keepClipboard)
                if let clear {
                    LabeledContent {
                        Button(String(localized: "Clear Clipboard History…", comment: "Settings › Clipboard button that deletes every saved clipboard item after confirming")) {
                            confirmingClear = true
                        }
                        .accessibilityIdentifier("settings-clipboard-clear")
                        .confirmationDialog(String(localized: "Clear clipboard history?", comment: "Confirmation title before deleting all clipboard history"), isPresented: $confirmingClear) {
                            Button(String(localized: "Clear History", comment: "Confirms deleting all clipboard history"), role: .destructive) {
                                clear()
                                cleared = true
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("Every saved item is deleted from this Mac. This can’t be undone.", comment: "Confirmation message before deleting all clipboard history")
                        }
                    } label: {
                        Text("History", comment: "Settings › Clipboard row holding the Clear Clipboard History button")
                        if cleared { Text("Cleared", comment: "Settings › Clipboard: shown after clipboard history was cleared") }
                    }
                    .settingAnchor(.clearClipboard)
                }
            } footer: {
                SettingsFooter(String(localized: "Type clip in the launcher to search what you copied. Passwords and other items apps mark as private are never saved.",
                                      comment: "Settings › Clipboard footer; clip is a typed command and stays in English"), learnMore: VolantDocs.clipboard)
            }
            Section {
                LabeledContent(String(localized: "Encryption", comment: "Settings › Clipboard row about how history is stored")) {
                    Text("On, with a key in this Mac’s Keychain", comment: "Settings › Clipboard: clipboard history encryption state").foregroundStyle(.secondary)
                }
            } footer: {
                SettingsFooter(String(localized: "History stays on this Mac. It isn’t synced with iCloud or included in backups, because its key never leaves the Keychain.",
                                      comment: "Settings › Clipboard storage footer"))
            }
        }
        .formStyle(.settings)
    }

    /// Saves a new length against the one shown, so a value iCloud or config.json changed meanwhile wins.
    private func save(_ retention: Int) {
        guard retention != config.clipboardRetention else { return }
        apply { try Preferences.updateClipboardRetention(retention, expected: config.clipboardRetention, at: configURL) }
    }
}
