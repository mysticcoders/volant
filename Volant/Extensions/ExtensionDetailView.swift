import SwiftUI
import VolantCore

/// One extension's settings in one place, opened from its Settings… button in Settings › Extensions:
/// its servers' addresses, its tokens, its preferences, the widgets it offers, what it may reach, and
/// its data. Every change goes through the same narrow, stale-checked writes as the rest of Settings,
/// and turning it on or off, clearing data and uninstalling stay with the list, which confirms them.
struct ExtensionDetailView: View {
    let ext: InstalledExtension
    let manager: ExtensionManager
    /// Called after any saved change, so the list and the launcher pick it up.
    let changed: () -> Void
    let clearData: () -> Void
    let uninstall: () -> Void
    let done: () -> Void
    @State private var tokens: [String: String] = [:]
    @State private var tokenState: [String: Bool] = [:]
    @State private var failure: String?
    @Environment(\.volantTheme) private var theme

    private var manifest: ExtensionManifest { ext.manifest }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(24)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if !manifest.declaredServers.isEmpty { serversSection }
                    if !manifest.declaredSecrets.isEmpty { tokensSection }
                    if !manifest.declaredPreferences.isEmpty {
                        section(String(localized: "Preferences", comment: "Extension settings page section title")) {
                            ExtensionPreferencesView(ext: ext, manager: manager, embedded: true, done: changed)
                        }
                    }
                    if !manifest.declaredWidgets.isEmpty { widgetsSection }
                    accessSection
                    if let failure { Text(failure).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
                }
                .padding(24)
            }
            Divider()
            HStack {
                if manifest.usesStorage && manager.hasStoredData(ext) {
                    Button("Clear Data…", action: clearData).accessibilityIdentifier("extension-detail-clear-data")
                }
                if ext.isCommunity { Button("Uninstall…", action: uninstall).accessibilityIdentifier("extension-detail-uninstall") }
                Spacer()
                Button("Done", action: done).keyboardShortcut(.defaultAction).accessibilityIdentifier("extension-detail-done")
            }
            .padding(16)
        }
        .frame(width: 560, height: 640)
        .background(Color(nsColor: .windowBackgroundColor))
        .toggleStyle(SettingsToggleStyle())
        .labeledContentStyle(SettingsLabeledContentStyle())
        .onAppear { refreshTokens() }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Group {
                if let icon = ExtensionIcon.image(for: ext) {
                    Image(nsImage: icon).resizable().clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Image(systemName: "puzzlepiece.extension").font(.system(size: 26)).foregroundStyle(.secondary)
                }
            }
            .frame(width: 40, height: 40).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: ext.name).font(.title2.bold())
                Text(summary).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Version, origin and whether it's on, separated by middle dots.
    private var summary: String {
        var parts = [String(localized: "Version \(manifest.version)", comment: "Settings → Extensions row detail; the value is a version number")]
        parts.append(ext.isCommunity ? String(localized: "Community", comment: "Settings → Extensions row detail: a community extension")
                     : String(localized: "Bundled with Volant", comment: "Settings → Extensions row detail"))
        parts.append(ext.enabled ? String(localized: "On", comment: "Extension settings page: the extension is enabled")
                     : String(localized: "Off: turn it on in the list", comment: "Extension settings page: the extension is disabled"))
        return parts.joined(separator: " · ")
    }

    private var serversSection: some View {
        section(String(localized: "Server", comment: "Extension settings page section title for the owner's server addresses"),
                footer: String(localized: "Only this extension can reach these addresses. Its token goes to whichever one it uses.", comment: "Extension settings page footer under server addresses")) {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(manifest.declaredServers, id: \.id) { server in
                    ExtensionServerEditor(target: .init(ext: ext, server: server), configURL: manager.configURL, embedded: true, done: changed)
                }
            }
        }
    }

    private var tokensSection: some View {
        section(String(localized: "Tokens", comment: "Extension settings page section title")) {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(manifest.declaredSecrets, id: \.id) { secret in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(verbatim: secret.title).font(.headline)
                            Spacer()
                            Label(tokenState[secret.id] == true ? String(localized: "Saved in your Keychain", comment: "Extension token status")
                                  : String(localized: "Not set", comment: "Extension token status"),
                                  systemImage: tokenState[secret.id] == true ? "checkmark.seal" : "exclamationmark.circle")
                                .font(.callout).foregroundStyle(tokenState[secret.id] == true ? Color.secondary : Color.orange)
                        }
                        HStack {
                            SecureField(tokenState[secret.id] == true ? String(localized: "Replace token", comment: "Placeholder for replacing a saved extension token")
                                        : secret.title, text: Binding(get: { tokens[secret.id, default: ""] }, set: { tokens[secret.id] = $0 }))
                                .textFieldStyle(.roundedBorder).accessibilityIdentifier("extension-detail-token-\(secret.id)")
                            Button("Save") { saveToken(secret) }
                                .disabled(!ExtensionSecret.isValidValue(tokens[secret.id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)))
                            if tokenState[secret.id] == true {
                                Button("Remove") { removeToken(secret) }.accessibilityIdentifier("extension-detail-remove-token-\(secret.id)")
                            }
                        }
                        if let help = secret.help { Text(verbatim: help).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                    }
                }
            }
        }
    }

    private var widgetsSection: some View {
        let placed = (try? JSONDecoder().decode(Preferences.self, from: Data(contentsOf: manager.configURL)))?.widgets
        return section(String(localized: "Widgets", comment: "Extension settings page section title"),
                       footer: String(localized: "Add or remove widgets in Settings › Widgets, or with Add Widgets in the launcher.", comment: "Extension settings page footer under widgets")) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(manifest.declaredWidgets, id: \.name) { widget in
                    HStack {
                        Text(verbatim: widget.title)
                        Spacer()
                        Text(placed?.contains(widget.placementID(extensionID: ext.id)) == true
                             ? String(localized: "In your launcher", comment: "Extension widget status")
                             : String(localized: "Not added", comment: "Extension widget status"))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var accessSection: some View {
        section(String(localized: "Access", comment: "Extension settings page section title")) {
            VStack(alignment: .leading, spacing: 6) {
                Text(ext.accessDescription).fixedSize(horizontal: false, vertical: true)
                if !manifest.declaredHosts.isEmpty {
                    Text(String(localized: "Reads \(manifest.declaredHosts.joined(separator: ", "), format: .verbatim)", comment: "Extension settings page: the hosts it reads"))
                        .font(.callout.monospaced()).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// A titled card, like the other Settings sections.
    private func section<Content: View>(_ title: String, footer: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content()
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.settingsCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            if let footer { Text(footer).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func refreshTokens() {
        tokenState = Dictionary(uniqueKeysWithValues: manifest.declaredSecrets.map { ($0.id, manager.hasSecret(ext, $0)) })
    }

    private func saveToken(_ secret: ExtensionSecret) {
        do {
            try manager.saveSecrets(ext, [secret.id: tokens[secret.id, default: ""]])
            tokens[secret.id] = ""; failure = nil; refreshTokens(); changed()
        } catch { failure = error.localizedDescription }
    }

    private func removeToken(_ secret: ExtensionSecret) {
        do { try manager.forgetSecret(ext, secret); refreshTokens(); changed() } catch { failure = error.localizedDescription }
    }
}
