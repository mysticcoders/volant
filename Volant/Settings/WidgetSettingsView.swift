import SwiftUI
import VolantCore

/// Settings › Widgets: which widgets sit above the launcher's results, in what order and how wide, and
/// the Weather widget's place. Each change is a narrow patch of `widgets` in config.json against the
/// settings this view shows, so a stale copy is refused. Adding Next Meeting asks for calendar access
/// then and there, the only time Volant asks for it on its own.
struct WidgetSettingsView: View {
    let config: Preferences
    let configURL: URL
    let apply: (() throws -> Void) -> Void
    @State private var place = ""
    /// Widgets that extensions offer, read when the view appears: placement id, title and extension name.
    @State private var extensionWidgets: [(id: String, title: String, extensionName: String, color: WidgetColor?)] = []

    var body: some View {
        let widgets = config.widgets
        Form {
            Section {
                if widgets.placements.isEmpty {
                    Text("No widgets yet. Add one below.", comment: "Settings › Widgets when the row is empty").foregroundStyle(.secondary)
                }
                ForEach(Array(widgets.placements.enumerated()), id: \.element.id) { index, placement in
                    row(placement, index: index, in: widgets)
                }
                Menu {
                    ForEach(WidgetKind.allCases.filter { !widgets.contains($0.rawValue) }, id: \.self) { kind in
                        Button { add(kind, to: widgets) } label: { Label(WidgetCards.title(kind), systemImage: kind.symbol) }
                            .disabled(widgets.adding(kind) == nil)
                    }
                    let available = extensionWidgets.filter { !widgets.contains($0.id) }
                    if !available.isEmpty {
                        Divider()
                        ForEach(available, id: \.id) { source in
                            Button { if let next = widgets.adding(placementID: source.id) { save(next, expected: widgets) } } label: {
                                Label { Text(verbatim: "\(source.title) · \(source.extensionName)") } icon: { Image(systemName: "puzzlepiece.extension") }
                            }
                            .disabled(widgets.adding(placementID: source.id) == nil)
                        }
                    }
                } label: {
                    Text("Add Widget", comment: "Settings › Widgets: menu of widgets to add to the launcher")
                }
                .fixedSize()
                .disabled(WidgetKind.allCases.allSatisfy { widgets.adding($0) == nil } && extensionWidgets.allSatisfy { widgets.adding(placementID: $0.id) == nil })
                .accessibilityIdentifier("settings-widgets-add")
            } header: {
                Text("Launcher Widgets", comment: "Settings › Widgets section header")
            } footer: {
                SettingsFooter(String(localized: "Widgets sit above the launcher’s results while the search field is empty: up to four, in one row of 12 units. Press ↑ to select one, ← and → to move between them, Return to open one, and ⌘1–⌘9 to open its items. Volant reads what they show only while the launcher is open and keeps it in memory, never on disk.", comment: "Settings › Widgets footer"))
            }
            Section {
                TextField(text: $place, prompt: Text("Your location", comment: "Settings › Widgets: placeholder for the Weather widget's place when empty")) {
                    Text("Place", comment: "Settings › Widgets: the Weather widget's city or place")
                }
                .onSubmit { savePlace(widgets) }
                .accessibilityIdentifier("settings-widgets-weather-place")
            } header: {
                Text("Weather", comment: "Launcher widget title: the forecast for the owner's place")
            } footer: {
                SettingsFooter(String(localized: "Leave it empty to use where your Mac is, after you allow Location for Volant. Press Return to save.", comment: "Settings › Widgets: Weather place footer"))
            }
        }
        .formStyle(.settings)
        .onAppear {
            place = widgets.weatherPlace
            extensionWidgets = ExtensionManager(configURL: configURL).widgetSources().map { source in
                (source.widget.placementID(extensionID: source.ext.id), source.widget.title, source.ext.name, source.widget.widgetColor)
            }
        }
        .onChange(of: widgets.weatherPlace) { _, new in place = new }
    }

    private func row(_ placement: WidgetPlacement, index: Int, in widgets: WidgetPreferences) -> some View {
        let kind = WidgetKind(rawValue: placement.id)
        return LabeledContent {
            HStack(spacing: 6) {
                Picker(selection: Binding(get: { placement.width }, set: { width in
                    if let next = widgets.resizing(placement.id, to: width) { save(next, expected: widgets) }
                })) {
                    ForEach(WidgetLayout.allowedWidths(at: index, in: widgets.placements.map(\.width)), id: \.self) { width in
                        Text(Self.label(width)).tag(width)
                    }
                } label: {
                    Text("Width", comment: "Settings › Widgets: a widget's width in the launcher row")
                }
                .labelsHidden().fixedSize()
                Button { if let next = widgets.moving(placement.id, by: -1) { save(next, expected: widgets) } } label: { Image(systemName: "chevron.left") }
                    .disabled(index == 0)
                    .help(String(localized: "Move Left", comment: "Settings › Widgets: move a widget one place left in the row"))
                Button { if let next = widgets.moving(placement.id, by: 1) { save(next, expected: widgets) } } label: { Image(systemName: "chevron.right") }
                    .disabled(index == widgets.placements.count - 1)
                    .help(String(localized: "Move Right", comment: "Settings › Widgets: move a widget one place right in the row"))
                Button { save(widgets.removing(placement.id), expected: widgets) } label: { Image(systemName: "minus.circle") }
                    .help(String(localized: "Remove Widget", comment: "Settings › Widgets: take a widget out of the row"))
            }
            .buttonStyle(.borderless)
        } label: {
            let source = extensionWidgets.first { $0.id == placement.id }
            Label { Text(kind.map(WidgetCards.title) ?? source?.title ?? placement.id) } icon: {
                WidgetIcon(symbol: kind?.symbol ?? "puzzlepiece.extension", color: kind?.color.color ?? source?.color?.color, size: 20)
            }
        }
        .accessibilityIdentifier("settings-widget-\(placement.id)")
    }

    /// A width as the share of the row it takes.
    static func label(_ width: WidgetWidth) -> String {
        switch width {
        case .quarter: "¼"
        case .third: "⅓"
        case .half: "½"
        case .twoThirds: "⅔"
        case .threeQuarters: "¾"
        case .full: String(localized: "Full Width", comment: "Settings › Widgets: a widget that fills the whole row")
        }
    }

    private func add(_ kind: WidgetKind, to widgets: WidgetPreferences) {
        guard let next = widgets.adding(kind) else { return }
        save(next, expected: widgets)
        if kind == .calendar { CalendarAgenda().requestAccess { _ in } }
    }

    private func savePlace(_ widgets: WidgetPreferences) {
        var next = widgets
        next.weatherPlace = String(place.trimmingCharacters(in: .whitespacesAndNewlines).prefix(WeatherQuery.maximumPlaceLength))
        guard next != widgets else { return }
        save(next, expected: widgets)
    }

    private func save(_ next: WidgetPreferences, expected: WidgetPreferences) {
        apply { try Preferences.updateWidgets(next, expected: expected, at: configURL) }
    }
}
