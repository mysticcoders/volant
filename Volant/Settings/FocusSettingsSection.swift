import AppKit
import SwiftUI
import VolantCore

/// Settings › Focus: how long Snooze lets a blocked app or site through. The block list
/// itself is edited where sessions start, in the launcher's Focus form.
struct FocusSettingsSection: View {
    let config: Preferences
    let configURL: URL
    let apply: (() throws -> Void) -> Void

    var body: some View {
        Section {
            Stepper(value: Binding(get: { config.focus.snoozeMinutes }, set: save), in: FocusPreferences.snoozeRange) {
                Text("Snooze for \(config.focus.snoozeMinutes, specifier: "%lld") minutes", comment: "Focus setting: how long Snooze allows a blocked app or website")
                Text("How long Snooze lets a blocked app or website through. Three minutes is usually enough.", comment: "Focus setting description")
            }
            .accessibilityIdentifier("settings-focus-snooze")
            .settingAnchor(.snooze)
        } footer: {
            SettingsFooter(String(localized: "Type focus in the launcher to start a session. Blocked apps are hidden, never quit.", comment: "Settings › Focus footer; focus is a typed command and stays in English"),
                           learnMore: VolantDocs.focusAndBreaks)
        }
    }

    /// Saves the snooze length against the settings this view shows, so a stale copy is refused.
    private func save(_ minutes: Int) {
        guard minutes != config.focus.snoozeMinutes else { return }
        var updated = config.focus
        updated.snoozeMinutes = minutes
        apply { try Preferences.updateFocus(updated, expected: config.focus, at: configURL) }
    }
}

/// Settings › Focus: what a session started from the last setup blocks, read from config.json and
/// never changed here. Open in Launcher shows the launcher's Focus form with this setup; a changed
/// setup is remembered when the owner starts a session from it, and Escape leaves it as it was.
struct FocusSetupSummarySection: View {
    let setup: FocusSetup
    let edit: (() -> Void)?

    var body: some View {
        Section {
            LabeledContent {
                VStack(alignment: .trailing, spacing: 8) {
                    Text(summary).foregroundStyle(.secondary).multilineTextAlignment(.trailing).lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    if let edit {
                        Button(String(localized: "Open in Launcher", comment: "Settings › Focus button that opens the launcher's Focus form with the last setup, where a session starts"), action: edit)
                            .fixedSize()
                    }
                }
            } label: {
                Text("Blocks", comment: "Settings › Focus: what a Focus session started from the last setup blocks")
            }
            .settingAnchor(.focusBlocks)
        }
    }

    /// The setup's categories, then its own apps by name and its own website rules, as one list.
    private var summary: String {
        let items = setup.categories.map { String(localized: $0.title) } + setup.apps.map(Self.appName) + setup.websites
        guard !items.isEmpty else { return String(localized: "Nothing yet", comment: "Settings › Focus: the last setup blocks no apps or websites") }
        return items.formatted(.list(type: .and))
    }

    /// An app's name from its bundle identifier, or the identifier when the app isn't installed.
    private static func appName(_ bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}
