import SwiftUI
import VolantCore

/// Settings › Search: where the launcher's file and menu results come from. Files has the optional
/// fsearch integration; the switch only changes where file results come from, and Volant never
/// installs or starts fsearch. The status line asks the running daemon, through the agent helper,
/// when the section appears or the switch changes. Menu Items is the opt-in Search Menu Items.
struct SearchSettingsView: View {
    let config: Preferences
    @ObservedObject var access: MenuItemsAccess
    let apply: (() throws -> Void) -> Void
    let configURL: URL
    var client = FSearchClient.shared
    @State private var status: String?

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { config.fileSearchUsesFSearch }, set: { value in
                    apply { try Preferences.updateBoolean("fileSearchUsesFSearch", value: value, at: configURL) }
                    check()
                })) {
                    Text("Use fsearch for file search")
                    Text("Whole-disk results that tolerate typos, and filters such as ext:swift in / searches.")
                }.accessibilityIdentifier("settings.fsearch")
                .settingAnchor(.useFSearch)
                LabeledContent("fsearch") {
                    Text(status ?? String(localized: "Checking…", comment: "fsearch status in Settings while it is being checked")).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Files", comment: "Settings › Search section header for file search")
            } footer: {
                SettingsFooter(String(localized: "Spotlight finds files in your home folder; fsearch, which you install and run yourself with its own Full Disk Access, takes over only while it’s running.",
                                      comment: "Footer under Files in Settings › Search; fsearch is a product name"), learnMore: VolantDocs.launcher)
            }
            MenuItemsSettingsSection(config: config, access: access, apply: apply, configURL: configURL)
        }
        .formStyle(.settings)
        .onAppear(perform: check)
    }

    private func check() {
        status = nil
        client.status { result in
            switch result {
            case .success(let found):
                status = found.fullDiskAccess == false
                    ? String(localized: "Running · \(found.entries.formatted()) items · without Full Disk Access", comment: "fsearch status in Settings; the value is the number of indexed items")
                    : String(localized: "Running · \(found.entries.formatted()) items", comment: "fsearch status in Settings; the value is the number of indexed items")
            case .failure(let error):
                status = error.localizedDescription.replacingOccurrences(of: "fsearch: ", with: "")
            }
        }
    }
}
