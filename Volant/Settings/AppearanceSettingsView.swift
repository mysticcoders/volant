import AppKit
import SwiftUI
import UniformTypeIdentifiers
import VolantCore

/// Appearance, color theme, launcher size, compact layout and launcher opacity. Sliders keep a local draft while dragging and write
/// once on release, so a drag does not reload configuration and re-register hotkeys on every step.
struct AppearanceSettingsView: View {
    let appearance: Appearance
    let configURL: URL
    let onChange: () -> Void
    @State private var scale = 1.0
    @State private var opacity = 1.0
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                HStack(spacing: 18) {
                    ForEach(Appearance.Theme.allCases) { theme in
                        ThemeTile(theme: theme, selected: appearance.theme == theme) {
                            save { $0.theme = theme }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            } header: {
                Text("Mode").settingAnchor(.mode)
            } footer: {
                SettingsFooter(appearanceFooter)
            }
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 14)], spacing: 14) {
                    ForEach(appearance.availableColorThemes) { theme in
                        ColorThemeTile(theme: theme, selected: appearance.resolvedColorTheme.id == theme.id) {
                            save { $0.colorTheme = theme.id }
                        }
                        .contextMenu {
                            if theme.id.hasPrefix("custom-") {
                                Button("Remove Theme") { remove(theme.id) }
                            }
                        }
                        .accessibilityAction(named: "Remove Theme") { if theme.id.hasPrefix("custom-") { remove(theme.id) } }
                    }
                }
                .padding(.vertical, 4)
                LabeledContent("Raycast themes") {
                    HStack {
                        Button("Import File…") { importFile() }
                            .background(ControlAnchor("settings.import-raycast-theme-file"))
                        Button("Paste Theme") { importClipboard() }
                            .background(ControlAnchor("settings.paste-raycast-theme"))
                    }
                }
                .settingAnchor(.raycastThemes)
            } header: {
                Text("Color Theme").settingAnchor(.colorTheme)
            } footer: {
                SettingsFooter(String(localized: "System uses your macOS accent color and Volant its coral one; the others bring their own palette. Themes from themes.ray.so are read from a file or copied link, never downloaded.", comment: "Settings › Appearance › Color Theme footer"),
                               learnMore: VolantDocs.launcher)
            }
            Section {
                LabeledContent {
                    Slider(value: $scale, in: Appearance.scaleRange, step: 0.05) {
                        Text("Size")
                    } minimumValueLabel: {
                        Image(systemName: "textformat.size.smaller").accessibilityLabel("Smaller")
                    } maximumValueLabel: {
                        Image(systemName: "textformat.size.larger").accessibilityLabel("Larger")
                    } onEditingChanged: { editing in
                        if !editing { save { $0.scale = scale } }
                    }.labelsHidden().frame(maxWidth: 280)
                } label: {
                    Text("Size")
                    Text("\(Int((scale * 100).rounded()))%")
                }
                .settingAnchor(.size)
                LabeledContent {
                    Slider(value: $opacity, in: Appearance.opacityRange, step: 0.05) {
                        Text("Opacity")
                    } minimumValueLabel: {
                        Image(systemName: "circle.dotted").accessibilityLabel("More transparent")
                    } maximumValueLabel: {
                        Image(systemName: "circle.fill").accessibilityLabel("Opaque")
                    } onEditingChanged: { editing in
                        if !editing { save { $0.opacity = opacity } }
                    }.labelsHidden().frame(maxWidth: 280)
                } label: {
                    Text("Opacity")
                    Text("\(Int((opacity * 100).rounded()))%")
                }
                .settingAnchor(.opacity)
                Toggle(isOn: Binding(get: { appearance.compact }, set: { compact in save { $0.compact = compact } })) {
                    Text("Compact")
                    Text("Show only the search field and your widgets until you type. ↓ moves into the widgets.",
                         comment: "Settings › Appearance: what the compact launcher does")
                }
                .accessibilityIdentifier("settings.launcher-compact")
                .settingAnchor(.compact)
                if appearance.clampedScale != 1 || appearance.clampedOpacity != 1 {
                    LabeledContent("Launcher") {
                        Button("Restore Defaults") { save { $0.scale = 1; $0.opacity = 1 } }
                    }
                }
            } header: {
                Text("Launcher")
            } footer: {
                SettingsFooter(String(localized: "Changes apply when you let go of a slider. Lower opacity lets more of the desktop show through the launcher."))
            }
        }
        .formStyle(.settings)
        .onAppear(perform: adopt)
        .onChange(of: appearance) { _, _ in adopt() }
        .alert("Couldn’t change appearance", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    private var appearanceFooter: String {
        let theme = appearance.resolvedColorTheme
        if let mode = theme.mode {
            switch mode {
            case .light: return String(localized: "\(theme.name) is a light theme, so Volant stays light while it is selected. Choose System or Volant to use this setting.", comment: "Appearance settings footer; the value is a color theme name")
            case .dark: return String(localized: "\(theme.name) is a dark theme, so Volant stays dark while it is selected. Choose System or Volant to use this setting.", comment: "Appearance settings footer; the value is a color theme name")
            }
        }
        return String(localized: "System follows macOS, including automatic switching at sunset. Light and Dark keep Volant’s launcher, notes and Settings in that appearance.")
    }

    /// Opens a Raycast theme JSON file the owner chooses and imports it.
    private func importFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Choose a Raycast theme JSON file")
        let completion: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= RaycastTheme.maximumBytes else { throw RaycastTheme.ParseError.tooLarge }
                importTheme(try RaycastTheme.parse(json: Data(contentsOf: url)))
            } catch {
                self.error = error.localizedDescription
            }
        }
        if let window = NSApp.keyWindow { panel.beginSheetModal(for: window, completionHandler: completion) } else { completion(panel.runModal()) }
    }

    /// Imports a Raycast theme link or JSON from the clipboard.
    private func importClipboard() {
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
            error = String(localized: "Copy a Raycast theme link or theme JSON first.")
            return
        }
        do {
            importTheme(try RaycastTheme.parse(text))
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Saves an imported theme and selects it.
    private func importTheme(_ theme: RaycastTheme) {
        do {
            try Preferences.saveCustomTheme(theme.customTheme, select: true, expected: appearance, at: configURL)
            onChange()
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Removes an imported theme.
    private func remove(_ id: String) {
        do {
            try Preferences.removeCustomTheme(id, expected: appearance, at: configURL)
            onChange()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func adopt() {
        scale = appearance.clampedScale
        opacity = appearance.clampedOpacity
    }

    private func save(_ change: (inout Appearance) -> Void) {
        var updated = appearance
        change(&updated)
        guard updated != appearance else { return }
        do {
            try Preferences.updateAppearance(updated, expected: appearance, at: configURL)
            onChange()
        } catch {
            self.error = error.localizedDescription
            adopt()
        }
    }
}

/// A miniature window in each appearance, split diagonally for System, like the macOS picker.
private struct ThemeTile: View {
    let theme: Appearance.Theme
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                preview
                    .frame(width: 88, height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.15)), lineWidth: selected ? 3 : 1)
                    }
                Text(theme.title).font(.callout).foregroundStyle(selected ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "\(theme.title) appearance", comment: "Accessibility label of an appearance tile; the value is System, Light or Dark"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .background(ControlAnchor("settings.theme-" + theme.rawValue))
    }

    @ViewBuilder private var preview: some View {
        switch theme {
        case .light: WindowSketch(dark: false)
        case .dark: WindowSketch(dark: true)
        case .system:
            ZStack {
                WindowSketch(dark: false)
                WindowSketch(dark: true).mask {
                    GeometryReader { geometry in
                        Path { path in
                            path.move(to: CGPoint(x: geometry.size.width, y: 0))
                            path.addLine(to: CGPoint(x: geometry.size.width, y: geometry.size.height))
                            path.addLine(to: CGPoint(x: 0, y: geometry.size.height))
                            path.closeSubpath()
                        }
                    }
                }
            }
        }
    }
}

/// Fixed colors rather than semantic ones: each tile shows its own appearance whatever the
/// current one is.
private struct WindowSketch: View {
    let dark: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            (dark ? Color(white: 0.16) : Color(white: 0.93))
            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 3).fill(dark ? Color(white: 0.3) : .white).frame(height: 10)
                RoundedRectangle(cornerRadius: 2).fill(.tint).frame(width: 34, height: 6)
                RoundedRectangle(cornerRadius: 2).fill(dark ? Color(white: 0.34) : Color(white: 0.8)).frame(width: 48, height: 6)
                RoundedRectangle(cornerRadius: 2).fill(dark ? Color(white: 0.34) : Color(white: 0.8)).frame(width: 40, height: 6)
            }
            .padding(8)
        }
    }
}

/// A miniature launcher in a theme's own colors: palette themes draw their background, text,
/// selected row and accent; System and Volant draw a light and dark split with their accent.
private struct ColorThemeTile: View {
    let theme: ColorTheme
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                preview
                    .frame(height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.15)), lineWidth: selected ? 3 : 1)
                    }
                Text(theme.name).font(.callout).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(selected ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "\(theme.name) color theme", comment: "Accessibility label of a color theme tile; the value is the theme name"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .background(ControlAnchor("settings.color-theme-" + theme.id))
    }

    @ViewBuilder private var preview: some View {
        if let palette = theme.palette {
            PaletteSketch(palette: palette)
        } else {
            let accent = theme.accent
            ZStack {
                WindowSketch(dark: false).tint(accent.flatMap { Color(hex: $0.light) } ?? Color(nsColor: .controlAccentColor))
                WindowSketch(dark: true).tint(accent.flatMap { Color(hex: $0.dark) } ?? Color(nsColor: .controlAccentColor)).mask {
                    GeometryReader { geometry in
                        Path { path in
                            path.move(to: CGPoint(x: geometry.size.width, y: 0))
                            path.addLine(to: CGPoint(x: geometry.size.width, y: geometry.size.height))
                            path.addLine(to: CGPoint(x: 0, y: geometry.size.height))
                            path.closeSubpath()
                        }
                    }
                }
            }
        }
    }
}

/// A theme's palette as a sketch: search bar, a selected row with an accent mark, and two rows of text.
private struct PaletteSketch: View {
    let palette: ColorPalette

    var body: some View {
        ZStack(alignment: .topLeading) {
            color(palette.background)
            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 3).fill(color(palette.secondaryBackground)).frame(height: 10)
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(color(palette.accent)).frame(width: 8, height: 6)
                    RoundedRectangle(cornerRadius: 2).fill(color(palette.text)).frame(width: 30, height: 6)
                }
                .padding(3)
                .background(color(palette.selection), in: RoundedRectangle(cornerRadius: 3))
                RoundedRectangle(cornerRadius: 2).fill(color(palette.secondaryText)).frame(width: 48, height: 6)
                HStack(spacing: 3) {
                    ForEach(Array([palette.red, palette.yellow, palette.green, palette.blue, palette.purple].enumerated()), id: \.offset) { _, hex in
                        Circle().fill(color(hex)).frame(width: 6, height: 6)
                    }
                }
            }
            .padding(8)
        }
    }

    private func color(_ hex: String) -> Color { Color(hex: hex) ?? .clear }
}
