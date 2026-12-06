import SwiftUI

/// Subviews in equal columns, as many as fit at `minimumWidth`, each row as
/// tall as its tallest, so text wraps within its column. Unlike a lazy grid,
/// every subview exists while off screen, for VoiceOver and for tests.
struct ColumnsLayout: Layout {
    var minimumWidth: CGFloat
    var spacing: CGFloat = 8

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
        let columns = columns(in: bounds.width)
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

    /// How many columns fit in `width`, and how wide each is.
    private func columns(in width: CGFloat) -> (count: Int, width: CGFloat) {
        let count = max(1, Int((width + spacing) / (minimumWidth + spacing)))
        return (count, (width - spacing * CGFloat(count - 1)) / CGFloat(count))
    }

    private func rowHeights(of subviews: Subviews, width: CGFloat) -> [CGFloat] {
        let columns = columns(in: width)
        let proposal = ProposedViewSize(width: columns.width, height: nil)
        return stride(from: 0, to: subviews.count, by: columns.count).map { start in
            subviews[start..<min(start + columns.count, subviews.count)]
                .map { $0.sizeThatFits(proposal).height }.max() ?? 0
        }
    }
}
