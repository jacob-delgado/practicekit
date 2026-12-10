import SwiftUI

/// Subviews in equal columns, as many as fit at `minimumWidth`, each row as
/// tall as its tallest, so text wraps within its column, and no more than
/// `maximumColumns`. Rows that wrap are as even as equal columns allow:
/// seven in rows of four and three, not five and two; a single row keeps
/// every column, so a lone lesson stays one column wide. Unlike a
/// lazy grid, every subview exists while off screen, for VoiceOver and for
/// tests.
struct ColumnsLayout: Layout {
    var minimumWidth: CGFloat
    var spacing: CGFloat = 8
    var maximumColumns = Int.max

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // With no width offered, one column, as FlowLayout does: a split
        // view never makes a column narrower than its content's ideal width.
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? minimumWidth
        let heights = rowHeights(of: subviews, width: width)
        let gaps = spacing * CGFloat(max(heights.count - 1, 0))
        return CGSize(width: width, height: heights.reduce(0, +) + gaps)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let columns = columns(in: bounds.width, for: subviews.count)
        var top = bounds.minY
        for (row, height) in rowHeights(of: subviews, width: bounds.width).enumerated() {
            for column in 0..<columns.count {
                let index = row * columns.count + column
                guard subviews.indices.contains(index) else { break }
                let left = bounds.minX + CGFloat(column) * (columns.width + spacing)
                subviews[index].place(
                    at: CGPoint(x: left, y: top),
                    proposal: ProposedViewSize(width: columns.width, height: height))
            }
            top += height + spacing
        }
    }

    /// How many columns `items` take in `width`: all that fit in one row,
    /// else the fewest that keep as few rows as fit; and how wide each is.
    private func columns(in width: CGFloat, for items: Int) -> (count: Int, width: CGFloat) {
        let fitting = min(maximumColumns, max(1, Int((width + spacing) / (minimumWidth + spacing))))
        let rows = max(1, (items + fitting - 1) / fitting)
        let count = rows == 1 ? fitting : (items + rows - 1) / rows
        return (count, (width - spacing * CGFloat(count - 1)) / CGFloat(count))
    }

    private func rowHeights(of subviews: Subviews, width: CGFloat) -> [CGFloat] {
        let columns = columns(in: width, for: subviews.count)
        let proposal = ProposedViewSize(width: columns.width, height: nil)
        return stride(from: 0, to: subviews.count, by: columns.count).map { start in
            subviews[start..<min(start + columns.count, subviews.count)]
                .map { $0.sizeThatFits(proposal).height }.max() ?? 0
        }
    }
}
