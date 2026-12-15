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
/// a producer hands it cards. Cards carry no header: the content says what each one is, as in
/// Raycast's row, which leaves room for a fourth list row. Motion stays small and quick: the
/// cards fade up in turn when the row appears, the selection slides between cards, and moves
/// and resizes settle with a short spring. Reduce Motion turns all of it off.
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
    /// Whether the launcher is on screen; the cards fade in each time it becomes true.
    var presented = true
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    static let height: CGFloat = 104
    static let spacing: CGFloat = 8
    static let horizontalPadding: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            let unit = Self.unitWidth(total: proxy.size.width, cards: cards.count)
            HStack(alignment: .top, spacing: Self.spacing) {
                ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                    WidgetCardView(card: card, selected: card.id == selectedCardID, activate: activate,
                                   selectedItemID: card.id == selectedCardID ? selectedItemID : nil,
                                   page: card.clampedPage(pages[card.id] ?? 0), turnPage: turnPage.map { turn in { turn(card.id, $0) } },
                                   selection: selection)
                        .frame(width: unit * CGFloat(card.width.rawValue))
                        .overlay(alignment: .topLeading) {
                            if let remove {
                                Button { remove(card.id) } label: {
                                    Image(systemName: "minus.circle.fill").font(.system(size: 15)).symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, Color.secondary)
                                }
                                .buttonStyle(.plain).offset(x: -5, y: -5)
                                .help(String(localized: "Remove Widget", comment: "Settings › Widgets: take a widget out of the row"))
                                .accessibilityLabel(String(localized: "Remove Widget", comment: "Settings › Widgets: take a widget out of the row"))
                            }
                        }
                        .modifier(WidgetEntrance(shown: shown || reduceMotion, index: index))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Self.horizontalPadding)
            .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: layout)
            .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: selectedCardID)
            .animation(reduceMotion ? nil : .snappy(duration: 0.14), value: selectedItemID)
        }
        .frame(height: Self.height)
        .padding(.top, 2)
        .padding(.bottom, 8)
        .onAppear { shown = presented }
        .onDisappear { shown = false }
        .onChange(of: presented) { _, now in shown = now }
    }

    /// Each card's identity and width, so moving or resizing one animates the row.
    private var layout: [String] { cards.map { "\($0.id):\($0.width.rawValue)" } }

    /// One unit's width once the row's padding and the gaps between these cards are taken out, so a
    /// full row ends flush with the launcher's edge and a shorter one leaves its unused units empty.
    static func unitWidth(total: CGFloat, cards: Int) -> CGFloat {
        let gaps = spacing * CGFloat(max(0, cards - 1))
        return max(0, total - horizontalPadding * 2 - gaps) / CGFloat(WidgetLayout.units)
    }
}

/// Fades, unblurs and lifts a card into place, a few hundredths of a second after the one before it.
private struct WidgetEntrance: ViewModifier {
    let shown: Bool
    let index: Int

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .blur(radius: shown ? 0 : 4)
            .offset(y: shown ? 0 : 5)
            .animation(shown ? .smooth(duration: 0.26).delay(Double(index) * 0.035) : nil, value: shown)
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

/// One widget card: its template, with no header. The widget's name is its accessibility label and
/// hover help, and the gallery prints it above each preview. A card with more than one page shows
/// its pages as dots down the trailing edge.
struct WidgetCardView: View {
    let card: WidgetCard
    let selected: Bool
    let activate: (WidgetActivation) -> Void
    /// The row highlighted with ↓ and ↑.
    var selectedItemID: String?
    /// The page of items or figures shown.
    var page = 0
    /// Shows another page when a page dot is clicked.
    var turnPage: ((Int) -> Void)?
    /// The row's namespace, so the selection outline and row highlight slide from card to card.
    var selection: Namespace.ID?
    @Environment(\.volantTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    static let cornerRadius: CGFloat = 12

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
        Group {
            if card.isLoading && card.isEmpty {
                WidgetSkeletonView(card: card)
            } else if card.isEmpty {
                WidgetEmptyView(title: card.emptyTitle, subtitle: card.emptySubtitle)
            } else {
                content
            }
        }
        .id(phase)
        .transition(reduceMotion ? .opacity : AnyTransition(.blurReplace))
        .foregroundStyle(theme.textStyles.0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.leading, 11)
        .padding(.trailing, card.pageCount > 1 ? 18 : 11)
        .padding(.vertical, 9)
        .frame(height: WidgetRowView.height, alignment: .topLeading)
        .clipped()
        .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: phase)
        .overlay(alignment: .trailing) {
            if card.pageCount > 1 {
                WidgetPageDots(count: card.pageCount, page: page, color: card.color?.color, turn: turnPage).padding(.trailing, 6)
            }
        }
        .background(shape.fill(theme.card(selected: selected || hovering)))
        .background { wash }
        .environment(\.widgetTint, card.color?.color)
        .environment(\.widgetSelection, selection)
        .overlay {
            if selected {
                let outline = shape.strokeBorder(theme.accent ?? .accentColor, lineWidth: 1.5)
                if let selection { outline.matchedGeometryEffect(id: "widget-selection", in: selection) } else { outline }
            }
        }
        .contentShape(shape)
        .onHover { inside in withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) { hovering = inside } }
        .onTapGesture { activate(WidgetActivation(cardID: card.id, itemID: nil)) }
        .help(Text(verbatim: card.title))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: card.title))
    }

    /// What the card is showing, so moving between loading, empty and a page blurs one into the next.
    private var phase: String {
        if card.isLoading && card.isEmpty { return "loading" }
        if card.isEmpty { return "empty" }
        return "page-\(page)"
    }

    /// A faint gradient of the card's color from its top corner; a sky for forecasts.
    @ViewBuilder private var wash: some View {
        if let color = card.color?.color {
            let forecast = if case .forecast = card.content { true } else { false }
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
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
            let stats = card.stats(page: page)
            if stats.contains(where: { $0.boxes != nil }) { WidgetBoxFiguresView(stats: stats) } else { WidgetStatsView(stats: stats) }
        case .timer(let timer):
            WidgetTimerView(timer: timer, wide: card.width >= .half)
        case .forecast(let forecast):
            WidgetForecastView(forecast: forecast, wide: card.width >= .third)
        case .status(let title, let subtitle):
            WidgetEmptyView(title: title, subtitle: subtitle, prominent: true)
        }
    }
}

private struct WidgetSelectionKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    /// The widget row's namespace, which the selection outline and row highlight move within.
    var widgetSelection: Namespace.ID? {
        get { self[WidgetSelectionKey.self] }
        set { self[WidgetSelectionKey.self] = newValue }
    }
}

/// List rows: the item's symbol, title and subtitle, and a trailing accessory that becomes the item's
/// ⌘-number while its card is selected. Rows that arrive or leave on a refresh blur in and out.
private struct WidgetListView: View {
    let card: WidgetCard
    let page: Int
    let selected: Bool
    let highlighted: String?
    let activate: (WidgetActivation) -> Void
    @Environment(\.volantTheme) private var theme
    @Environment(\.widgetTint) private var tint
    @Environment(\.widgetSelection) private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shortcuts = card.numberShortcuts(page: page)
        let secondary = theme.textStyles.1
        let items = card.listItems(page: page)
        VStack(alignment: .leading, spacing: 2) {
            ForEach(items) { item in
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
                            WidgetKeycap(text: "⌘\(number)").transition(.opacity.combined(with: .scale(scale: 0.85)))
                        } else if let accessory = item.accessory {
                            Text(verbatim: accessory).font(.system(size: 11)).monospacedDigit().foregroundStyle(secondary).lineLimit(1)
                                .contentTransition(.numericText())
                        }
                    }
                    .frame(height: 19)
                    .padding(.horizontal, 4)
                    .background {
                        if item.id == highlighted {
                            let highlight = RoundedRectangle(cornerRadius: 5, style: .continuous).fill(theme.selection)
                            if let selection { highlight.matchedGeometryEffect(id: "widget-row", in: selection) } else { highlight }
                        }
                    }
                    .padding(.horizontal, -4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!item.opens)
                .transition(reduceMotion ? .opacity : AnyTransition(.blurReplace))
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: items)
        .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: selected)
    }
}

/// A card's pages as dots down its trailing edge, the current one drawn longer in the card's color.
/// Each dot shows its page when clicked, if the card allows it.
private struct WidgetPageDots: View {
    let count: Int
    let page: Int
    let color: Color?
    let turn: ((Int) -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 3) {
            ForEach(0..<count, id: \.self) { index in
                Button { turn?(index) } label: {
                    Capsule().fill(index == page ? AnyShapeStyle(color ?? .accentColor) : AnyShapeStyle(Color.secondary.opacity(0.35)))
                        .frame(width: 4, height: index == page ? 10 : 4).padding(2).contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(turn == nil)
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: page)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Page \(page + 1, specifier: "%lld") of \(count, specifier: "%lld")", comment: "Widget card: which page of its items is shown"))
    }
}

/// A 0–1 ring that draws itself in when it appears and slides to a new value when it changes.
private struct WidgetRing: View {
    let fraction: Double
    let color: Color
    @Environment(\.volantTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = 0.0

    var body: some View {
        ZStack {
            Circle().stroke(theme.separator(0.16), lineWidth: 4)
            Circle().trim(from: 0, to: drawn).stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 30, height: 30)
        .onAppear { draw() }
        .onChange(of: fraction) { _, _ in draw() }
    }

    private func draw() {
        if reduceMotion { drawn = fraction } else { withAnimation(.smooth(duration: 0.7)) { drawn = fraction } }
    }
}

/// Figures side by side, each with an optional ring; a changed value rolls to its new digits.
private struct WidgetStatsView: View {
    let stats: [WidgetStat]
    @Environment(\.volantTheme) private var theme
    @Environment(\.widgetTint) private var tint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(stats) { stat in
                HStack(spacing: 8) {
                    if let fraction = stat.fraction {
                        WidgetRing(fraction: fraction, color: tint ?? theme.accent ?? .accentColor)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: stat.value).font(.system(size: 20, weight: .semibold)).monospacedDigit().lineLimit(1)
                            .contentTransition(.numericText())
                            .opacity(stat.isStale ? 0.5 : 1)
                        Text(verbatim: stat.title).font(.system(size: 11)).foregroundStyle(theme.textStyles.1).lineLimit(1)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .center)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: stats)
    }
}

/// Figures drawn as grids of boxes, side by side: each grid as large as its share of the card allows,
/// with its title and value under it.
private struct WidgetBoxFiguresView: View {
    let stats: [WidgetStat]
    @Environment(\.volantTheme) private var theme
    @Environment(\.widgetTint) private var tint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            ForEach(stats) { stat in
                VStack(alignment: .leading, spacing: 5) {
                    if let boxes = stat.boxes {
                        GeometryReader { proxy in
                            let layout = ProgressBoxesView.layout(boxes, in: proxy.size, maximumBox: 12)
                            ProgressBoxesView(boxes: boxes, color: tint ?? theme.accent ?? .accentColor, maximumBox: 12)
                                .frame(width: layout.width, height: layout.height)
                        }
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(verbatim: stat.title).font(.system(size: 11)).foregroundStyle(theme.textStyles.1).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(verbatim: stat.value).font(.system(size: 13, weight: .semibold)).monospacedDigit().lineLimit(1)
                            .contentTransition(.numericText()).opacity(stat.isStale ? 0.5 : 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: stats)
    }
}

/// A countdown or stopwatch that ticks once a second while it runs, its digits rolling as they change,
/// with a progress bar for countdowns.
private struct WidgetTimerView: View {
    let timer: WidgetTimer
    let wide: Bool
    @Environment(\.volantTheme) private var theme
    @Environment(\.widgetTint) private var tint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: timer.pausedAt == nil ? 1 : 3600)) { context in
            let clock = Self.clock(timer.seconds(at: context.date))
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: clock)
                        .font(.system(size: 26, weight: .semibold)).monospacedDigit().lineLimit(1)
                        .contentTransition(.numericText(countsDown: timer.endsAt != nil))
                        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: clock)
                        .opacity(timer.pausedAt == nil ? 1 : 0.55)
                    if wide { Text(verbatim: timer.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1) }
                }
                Text(verbatim: wide ? (timer.subtitle ?? "") : timer.title).font(.system(size: 11.5)).foregroundStyle(theme.textStyles.1).lineLimit(1)
                Spacer(minLength: 0)
                if let progress = timer.progress(at: context.date) {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(theme.separator(0.10))
                            Capsule().fill(tint ?? theme.accent ?? .accentColor).frame(width: max(4, proxy.size.width * progress))
                                .animation(reduceMotion ? nil : .linear(duration: 0.9), value: progress)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var traced = false

    var body: some View {
        let secondary = theme.textStyles.1
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .center, spacing: 8) {
                if let symbol = forecast.symbol {
                    Image(systemName: symbol).symbolRenderingMode(.multicolor).font(.system(size: 22))
                        .contentTransition(.symbolEffect(.replace))
                }
                Text(verbatim: forecast.temperature).font(.system(size: 26, weight: .semibold)).monospacedDigit().lineLimit(1)
                    .contentTransition(.numericText())
                if wide, forecast.hourly.count > 1 {
                    WidgetSparkline(values: forecast.hourly).trim(from: 0, to: traced || reduceMotion ? 1 : 0)
                        .stroke(tint ?? theme.accent ?? .accentColor, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                        .frame(height: 22).padding(.leading, 4)
                        .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.8)) { traced = true } }
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: forecast.temperature)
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

/// Shown only until a card's first content arrives in this launcher session: the widget's icon and
/// name, since the card has no header, over placeholder lines with a light sweeping across them.
private struct WidgetSkeletonView: View {
    let card: WidgetCard
    @Environment(\.volantTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sweep = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                WidgetIcon(symbol: card.symbol, color: card.color?.color)
                Text(verbatim: card.title).font(.system(size: 11, weight: .medium)).foregroundStyle(theme.textStyles.1).lineLimit(1)
            }
            ForEach([0.92, 0.7, 0.8], id: \.self) { width in
                GeometryReader { proxy in
                    Capsule().fill(theme.separator(0.12)).frame(width: proxy.size.width * width)
                }
                .frame(height: 7)
            }
        }
        .mask {
            LinearGradient(stops: [.init(color: .black.opacity(0.55), location: 0), .init(color: .black, location: 0.5), .init(color: .black.opacity(0.55), location: 1)],
                           startPoint: sweep ? .init(x: 1, y: 0) : .init(x: -1, y: 0), endPoint: sweep ? .init(x: 2, y: 0) : .init(x: 0, y: 0))
        }
        .frame(maxHeight: .infinity, alignment: .center)
        .onAppear { if !reduceMotion { withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { sweep = true } } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Loading…"))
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
