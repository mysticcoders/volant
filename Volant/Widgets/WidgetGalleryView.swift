import SwiftUI
import VolantCore

/// The first row of the home results until the owner adds a widget or dismisses it: an invitation to
/// open the Add Widgets gallery. Return or a click opens it; ⌃X or Dismiss hides it on this Mac.
struct WidgetIntroRow: View {
    let selected: Bool
    let open: () -> Void
    @Environment(\.volantTheme) private var theme

    var body: some View {
        let (primary, secondary) = theme.textStyles
        Button(action: open) {
            HStack(spacing: 12) {
                Image(systemName: "rectangle.3.group.fill")
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(LinearGradient(colors: [.orange, .pink], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Get Started with Widgets", comment: "Launcher row inviting the owner to add widgets above the results")
                        .font(.system(size: 14, weight: .medium)).foregroundStyle(primary)
                    Text("Put your next meeting, the weather and more above your results", comment: "Launcher row subtitle for Get Started with Widgets")
                        .font(.system(size: 12)).foregroundStyle(secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text("Get Started", comment: "Launcher: opens the Add Widgets gallery").font(.system(size: 12.5)).foregroundStyle(secondary)
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(selected ? theme.selection : theme.card(selected: false)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8).padding(.top, 2).padding(.bottom, 6)
        .accessibilityIdentifier("launcher-widget-intro")
    }
}

/// Add Widgets, in place of the results: the row as it stands (each card removable) above a grid of
/// live previews of the widgets not yet in it. A click or Return adds one; Done, ⌘↩ or Escape go back.
/// Previews come from the same builders as the row and never ask for calendar or location access.
struct WidgetGalleryView: View {
    @ObservedObject var model: LauncherModel
    @Environment(\.volantTheme) private var theme
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 3)

    var body: some View {
        let (primary, secondary) = theme.textStyles
        let rowFull = WidgetKind.allCases.allSatisfy { model.config.widgets.adding($0) == nil }
        VStack(spacing: 0) {
            Group {
                if model.widgetCards.isEmpty {
                    Text("Click a widget below to add it", comment: "Add Widgets gallery when the row is empty")
                        .font(.system(size: 12.5)).foregroundStyle(secondary)
                        .frame(maxWidth: .infinity).frame(height: WidgetRowView.height)
                        .background(RoundedRectangle(cornerRadius: WidgetCardView.cornerRadius, style: .continuous)
                            .strokeBorder(theme.separator(0.18), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                        .padding(.horizontal, WidgetRowView.horizontalPadding).padding(.bottom, 8)
                } else {
                    WidgetRowView(cards: model.widgetCards, remove: { model.removeWidget($0) })
                }
            }
            Divider().opacity(0.5)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "rectangle.3.group").foregroundStyle(secondary)
                        Text("Add Widgets", comment: "Add Widgets gallery title").font(.system(size: 15, weight: .semibold)).foregroundStyle(primary)
                        Spacer()
                        if rowFull && !model.galleryCards.isEmpty {
                            Text("The row is full. Remove a widget to add another.", comment: "Add Widgets gallery when four widgets or 12 units are in use")
                                .font(.system(size: 11.5)).foregroundStyle(secondary)
                        }
                    }
                    if model.galleryCards.isEmpty {
                        Text("Every widget is in your row.", comment: "Add Widgets gallery when nothing is left to add")
                            .font(.system(size: 12.5)).foregroundStyle(secondary)
                    }
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                        ForEach(Array(model.galleryCards.enumerated()), id: \.element.id) { index, card in
                            preview(card, selected: index == model.gallerySelection, disabled: rowFull)
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            Divider().opacity(0.5)
            HStack(spacing: 12) {
                Button { model.openWidgetSettings() } label: {
                    Text("Manage in Settings", comment: "Add Widgets gallery: opens Settings › Widgets")
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                Spacer()
                Button { model.closeWidgetGallery() } label: {
                    HStack(spacing: 5) { Text("Done", comment: "Add Widgets gallery: back to the launcher's results"); KeyCap("⌘"); KeyCap("↩") }
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
    }

    private func preview(_ card: WidgetCard, selected: Bool, disabled: Bool) -> some View {
        let kind = WidgetKind(rawValue: card.id)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                WidgetIcon(symbol: card.symbol, color: card.color?.color, size: 18)
                Text(verbatim: kind.map(WidgetCards.title) ?? card.title)
            }
            .font(.system(size: 12, weight: .medium)).foregroundStyle(theme.textStyles.1)
            WidgetCardView(card: card, selected: selected, activate: { _ in if !disabled { model.addWidget(card.id) } })
                .opacity(disabled ? 0.5 : 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("launcher-widget-gallery-\(card.id)")
    }
}
