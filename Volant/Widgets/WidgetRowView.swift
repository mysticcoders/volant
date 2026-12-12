import AppKit
import SwiftUI
import VolantCore

/// What the owner opened on a widget: the card itself, or one of its items.
struct WidgetActivation: Equatable {
    let cardID: String
    let itemID: String?
}

/// The widget row above the launcher's home results: up to four cards sharing a 12-unit row.
/// Every card draws from template data; nothing here fetches, so the row costs nothing until
/// a producer hands it cards.
struct WidgetRowView: View {
    let cards: [WidgetCard]
    /// The card the owner moved to with ↑, which shows its number shortcuts.
    var selectedCardID: String?
    /// The row highlighted inside the selected card with ↓ and ↑.
    var selectedItemID: String?
    var activate: (WidgetActivation) -> Void = { _ in }
    /// In the Add Widgets gallery, takes a card out of the row; nil hides the remove buttons.
    var remove: ((String) -> Void)?
    /// The page each card shows, by card identity.
    var pages: [String: Int] = [:]
    /// Shows a card's page when its page dots are clicked; nil leaves the dots as a display.
    var turnPage: ((String, Int) -> Void)?

    static let height: CGFloat = 104
    static let spacing: CGFloat = 8
    static let horizontalPadding: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            let unit = Self.unitWidth(total: proxy.size.width, cards: cards.count)
            HStack(alignment: .top, spacing: Self.spacing) {
                ForEach(cards) { card in
                    WidgetCardView(card: card, selected: card.id == selectedCardID, activate: activate,
                                   selectedItemID: card.id == selectedCardID ? selectedItemID : nil,
                                   page: card.clampedPage(pages[card.id] ?? 0), turnPage: turnPage.map { turn in { turn(card.id, $0) } })
                        .frame(width: unit * CGFloat(card.width.rawValue))
                        .overlay(alignment: .topTrailing) {
                            if let remove {
                                Button { remove(card.id) } label: {
                                    Image(systemName: "minus.circle.fill").font(.system(size: 15)).symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, Color.secondary)
                                }
                                .buttonStyle(.plain).padding(6)
                                .help(String(localized: "Remove Widget", comment: "Settings › Widgets: take a widget out of the row"))
                                .accessibilityLabel(String(localized: "Remove Widget", comment: "Settings › Widgets: take a widget out of the row"))
                            }
                        }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Self.horizontalPadding)
        }
        .frame(height: Self.height)
        .padding(.top, 2)
        .padding(.bottom, 8)
    }

    /// One unit's width once the row's padding and the gaps between these cards are taken out, so a
    /// full row ends flush with the launcher's edge and a shorter one leaves its unused units empty.
    static func unitWidth(total: CGFloat, cards: Int) -> CGFloat {
        let gaps = spacing * CGFloat(max(0, cards - 1))
        return max(0, total - horizontalPadding * 2 - gaps) / CGFloat(WidgetLayout.units)
    }
}

extension WidgetColor {
    /// The SwiftUI color: a named system color, which adapts to light and dark, or the exact sRGB one.
    var color: Color {
        switch self {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .mint: .mint
        case .teal: .teal
        case .cyan: .cyan
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        case .gray: .gray
        case .rgb(let red, let green, let blue): Color(.sRGB, red: red, green: green, blue: blue)
        }
    }
}

private struct WidgetTintKey: EnvironmentKey {
    static let defaultValue: Color? = nil
}

extension EnvironmentValues {
    /// The card's color, for its timers, rings, sparklines and item symbols.
    var widgetTint: Color? {
        get { self[WidgetTintKey.self] }
        set { self[WidgetTintKey.self] = newValue }
    }
}

/// A widget's symbol on a small square of its color, white on top, as Settings draws its section icons.
struct WidgetIcon: View {
    let symbol: String
    let color: Color?
    var size: CGFloat = 16

    var body: some View {
        if let color {
            Image(systemName: symbol).font(.system(size: size * 0.56, weight: .semibold)).foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(LinearGradient(colors: [color.opacity(0.85), color], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
        } else {
            Image(systemName: symbol).font(.system(size: size * 0.62, weight: .semibold))
        }
    }
}

/// One widget card: a header with the widget's symbol and name, then its template.
struct WidgetCardView: View {
    let card: WidgetCard
    let selected: Bool
    let activate: (WidgetActivation) -> Void
    /// The gallery names each preview above its card, so the card leaves out its own header there.
    var showsHeader = true
    /// The row highlighted with ↓ and ↑.
    var selectedItemID: String?
    /// The page of items or figures shown.
    var page = 0
    /// Shows another page when a page dot is clicked.
    var turnPage: ((Int) -> Void)?
    @Environment(\.volantTheme) private var theme

    var body: some View {
        let (primary, secondary) = theme.textStyles
        VStack(alignment: .leading, spacing: 7) {
            if showsHeader {
                HStack(spacing: 6) {
                    WidgetIcon(symbol: card.symbol, color: card.color?.color)
                    Text(verbatim: card.title).font(.system(size: 11, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 0)
                    if card.pageCount > 1 {
                        WidgetPageDots(count: card.pageCount, page: page, color: card.color?.color, turn: turnPage)
                    }
                }
                .foregroundStyle(secondary)
            }
            Group {
                if card.isLoading && card.isEmpty {
                    WidgetLoadingView()
                } else if card.isEmpty {
                    WidgetEmptyView(title: card.emptyTitle, subtitle: card.emptySubtitle)
                } else {
                    content
                }
            }
            .foregroundStyle(primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(height: WidgetRowView.height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.card(selected: selected)))
        .background { wash }
        .environment(\.widgetTint, card.color?.color)
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme.accent ?? .accentColor, lineWidth: 1.5)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onTapGesture { activate(WidgetActivation(cardID: card.id, itemID: nil)) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: card.title))
    }

    /// A faint gradient of the card's color from its top corner; a sky for forecasts.
    @ViewBuilder private var wash: some View {
        if let color = card.color?.color {
            let forecast = if case .forecast = card.content { true } else { false }
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: forecast ? [color.opacity(0.42), Color.cyan.opacity(0.16)] : [color.opacity(0.16), color.opacity(0.02)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private var content: some View {
        switch card.content {
        case .list:
            WidgetListView(card: card, page: page, selected: selected, highlighted: selectedItemID, activate: activate)
        case .stats:
            WidgetStatsView(stats: card.stats(page: page))
        case .timer(let timer):
            WidgetTimerView(timer: timer, wide: card.width >= .half)
        case .forecast(let forecast):
            WidgetForecastView(forecast: forecast, wide: card.width >= .third)
        case .status(let title, let subtitle):
            WidgetEmptyView(title: title, subtitle: subtitle, prominent: true)
        }
    }
}

/// List rows: the item's symbol, title and subtitle, and a trailing accessory that becomes the item's
/// ⌘-number while its card is selected.
private struct WidgetListView: View {
    let card: WidgetCard
    let page: Int
    let selected: Bool
    let highlighted: String?
    let activate: (WidgetActivation) -> Void
    @Environment(\.volantTheme) private var theme
    @Environment(\.widgetTint) private var tint

    var body: some View {
        let shortcuts = card.numberShortcuts(page: page)
        let secondary = theme.textStyles.1
        VStack(alignment: .leading, spacing: 3) {
            ForEach(card.listItems(page: page)) { item in
                Button { activate(WidgetActivation(cardID: card.id, itemID: item.id)) } label: {
                    HStack(spacing: 6) {
                        if item.indented { Color.clear.frame(width: 10) }
                        if let symbol = item.symbol {
                            Image(systemName: symbol).font(.system(size: symbol == "circle.fill" ? 7 : 11))
                                .foregroundStyle((item.color?.color ?? tint).map(AnyShapeStyle.init) ?? secondary).frame(width: 14)
                        }
                        Text(verbatim: item.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1).layoutPriority(1)
                        if let subtitle = item.subtitle {
                            Text(verbatim: subtitle).font(.system(size: 11.5)).foregroundStyle(secondary).lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if selected, let number = shortcuts[item.id] {
                            WidgetKeycap(text: "⌘\(number)")
                        } else if let accessory = item.accessory {
                            Text(verbatim: accessory).font(.system(size: 11)).monospacedDigit().foregroundStyle(secondary).lineLimit(1)
                        }
                    }
                    .frame(height: 20)
                    .padding(.horizontal, 4)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(item.id == highlighted ? theme.selection : AnyShapeStyle(Color.clear)))
                    .padding(.horizontal, -4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!item.opens)
            }
        }
    }
}

/// A card's pages as small dots, the current one in the card's color. Each dot shows its page when
/// clicked, if the card allows it.
private struct WidgetPageDots: View {
    let count: Int
    let page: Int
    let color: Color?
    let turn: ((Int) -> Void)?

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { index in
                Button { turn?(index) } label: {
                    Circle().fill(index == page ? AnyShapeStyle(color ?? .accentColor) : AnyShapeStyle(Color.secondary.opacity(0.35)))
                        .frame(width: 5, height: 5).padding(2).contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(turn == nil)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Page \(page + 1, specifier: "%lld") of \(count, specifier: "%lld")", comment: "Widget card: which page of its items is shown"))
    }
}

/// Figures side by side, each with an optional ring.
private struct WidgetStatsView: View {
    let stats: [WidgetStat]
    @Environment(\.volantTheme) private var theme
    @Environment(\.widgetTint) private var tint

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(stats) { stat in
                HStack(spacing: 8) {
                    if let fraction = stat.fraction {
                        ZStack {
                            Circle().stroke(theme.separator(0.16), lineWidth: 4)
                            Circle().trim(from: 0, to: fraction).stroke(tint ?? theme.accent ?? .accentColor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                        .frame(width: 30, height: 30)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: stat.value).font(.system(size: 20, weight: .semibold)).monospacedDigit().lineLimit(1)
                            .opacity(stat.isStale ? 0.5 : 1)
                        Text(verbatim: stat.title).font(.system(size: 11)).foregroundStyle(theme.textStyles.1).lineLimit(1)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .center)
    }
}

/// A countdown or stopwatch that ticks once a second while it runs, with a progress bar for countdowns.
private struct WidgetTimerView: View {
    let timer: WidgetTimer
    let wide: Bool
    @Environment(\.volantTheme) private var theme
    @Environment(\.widgetTint) private var tint

    var body: some View {
        TimelineView(.periodic(from: .now, by: timer.pausedAt == nil ? 1 : 3600)) { context in
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: Self.clock(timer.seconds(at: context.date)))
                        .font(.system(size: 26, weight: .semibold)).monospacedDigit().lineLimit(1)
                        .opacity(timer.pausedAt == nil ? 1 : 0.55)
                    if wide { Text(verbatim: timer.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1) }
                }
                Text(verbatim: wide ? (timer.subtitle ?? "") : timer.title).font(.system(size: 11.5)).foregroundStyle(theme.textStyles.1).lineLimit(1)
                if let progress = timer.progress(at: context.date) {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(theme.separator(0.10))
                            Capsule().fill(tint ?? theme.accent ?? .accentColor).frame(width: max(4, proxy.size.width * progress))
                        }
                    }
                    .frame(height: 4)
                }
            }
        }
    }

    /// Minutes and seconds, with hours when the timer runs past one.
    static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        let hours = total / 3600, minutes = (total % 3600) / 60, rest = total % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
    }
}

/// The forecast summary, with today's temperatures as a sparkline when the card has room, and the
/// Apple Weather mark and data-sources link WeatherKit requires.
private struct WidgetForecastView: View {
    let forecast: WidgetForecast
    let wide: Bool
    @Environment(\.volantTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetTint) private var tint

    var body: some View {
        let secondary = theme.textStyles.1
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .center, spacing: 8) {
                if let symbol = forecast.symbol {
                    Image(systemName: symbol).symbolRenderingMode(.multicolor).font(.system(size: 22))
                }
                Text(verbatim: forecast.temperature).font(.system(size: 26, weight: .semibold)).monospacedDigit().lineLimit(1)
                if wide, forecast.hourly.count > 1 {
                    WidgetSparkline(values: forecast.hourly).stroke(tint ?? theme.accent ?? .accentColor, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                        .frame(height: 22).padding(.leading, 4)
                }
            }
            Text(verbatim: [forecast.condition, forecast.range].compactMap { $0 }.joined(separator: " · "))
                .font(.system(size: 11.5)).foregroundStyle(secondary).lineLimit(1)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Text(verbatim: forecast.place).font(.system(size: 11)).foregroundStyle(secondary).lineLimit(1)
                Spacer(minLength: 0)
                if let data = colorScheme == .dark ? forecast.markDark : forecast.markLight, let mark = NSImage(data: data) {
                    Image(nsImage: mark).resizable().scaledToFit().frame(height: 10)
                        .accessibilityLabel(String(localized: "Apple Weather", comment: "Accessibility label for the Apple Weather mark on the weather card"))
                }
                if let legal = forecast.legalURL.flatMap(URL.init(string:)) {
                    Button(String(localized: "Data Sources", comment: "Weather card link to Apple Weather's legal attribution page")) { NSWorkspace.shared.open(legal) }
                        .buttonStyle(.link).font(.system(size: 10))
                }
            }
        }
    }
}

/// A line through values scaled to the frame, oldest on the left.
struct WidgetSparkline: Shape {
    let values: [Double]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count > 1, let low = values.min(), let high = values.max() else { return path }
        let span = max(high - low, 0.0001)
        for (index, value) in values.enumerated() {
            let point = CGPoint(x: rect.minX + rect.width * CGFloat(index) / CGFloat(values.count - 1),
                                y: rect.maxY - rect.height * CGFloat((value - low) / span))
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

/// Text for a card with nothing to list, or a status card's one line of state.
private struct WidgetEmptyView: View {
    let title: String?
    let subtitle: String?
    var prominent = false
    @Environment(\.volantTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let title { Text(verbatim: title).font(.system(size: prominent ? 14 : 12.5, weight: .medium)).lineLimit(1) }
            if let subtitle { Text(verbatim: subtitle).font(.system(size: 11.5)).foregroundStyle(theme.textStyles.1).lineLimit(2) }
        }
        .frame(maxHeight: .infinity, alignment: .center)
        .opacity(prominent ? 1 : 0.8)
    }
}

/// Shown only until a card's first content arrives in this launcher session.
private struct WidgetLoadingView: View {
    var body: some View {
        HStack(spacing: 6) {
            ProgressView().controlSize(.small)
            Text(String(localized: "Loading…")).font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .frame(maxHeight: .infinity, alignment: .center)
    }
}

/// A small key cap such as ⌘1.
private struct WidgetKeycap: View {
    let text: String
    @Environment(\.volantTheme) private var theme

    var body: some View {
        Text(verbatim: text).font(.system(size: 10.5, weight: .medium)).monospacedDigit()
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(theme.separator(0.10)))
    }
}
