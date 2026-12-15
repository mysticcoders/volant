import SwiftUI
import VolantCore

/// `ProgressBoxes` as a grid of small rounded squares, drawn in one pass: done boxes in the color, the
/// current one at partial strength, and the rest faint. Boxes take the largest size that fits the
/// frame, up to `maximumBox`, from the top leading corner; `layout` gives callers the grid's size so
/// they can frame it exactly.
struct ProgressBoxesView: View {
    let boxes: ProgressBoxes
    let color: Color
    var maximumBox: CGFloat = 10
    @Environment(\.volantTheme) private var theme

    /// The gap between boxes as a share of a box's side.
    static let gapRatio: CGFloat = 0.3

    /// The box size that fits `size`, and the grid's width and height at that size.
    static func layout(_ boxes: ProgressBoxes, in size: CGSize, maximumBox: CGFloat) -> (box: CGFloat, width: CGFloat, height: CGFloat) {
        let (columns, rows) = boxes.grid
        let across = CGFloat(columns) + CGFloat(max(0, columns - 1)) * gapRatio
        let down = CGFloat(rows) + CGFloat(max(0, rows - 1)) * gapRatio
        let box = max(1, min(maximumBox, size.width / across, size.height / down))
        return (box, box * across, box * down)
    }

    var body: some View {
        Canvas { context, size in
            let box = Self.layout(boxes, in: size, maximumBox: maximumBox).box
            let step = box * (1 + Self.gapRatio)
            let empty = theme.separator(0.14)
            for index in 0..<boxes.total {
                let (column, row) = boxes.position(index)
                let path = Path(roundedRect: CGRect(x: CGFloat(column) * step, y: CGFloat(row) * step, width: box, height: box),
                                cornerRadius: box * 0.28)
                context.fill(path, with: .color(index < boxes.filled ? color : index == boxes.filled ? color.opacity(0.42) : empty))
            }
        }
        .accessibilityElement()
        .accessibilityLabel(String(localized: "\(boxes.filled, specifier: "%lld") of \(boxes.total, specifier: "%lld")"))
    }
}
