import SwiftUI

/// Lines one under another, as wide as the widest of them, each counted
/// no wider than its ideal: the strip, which takes any width, counts as
/// its ideal, and spans the lines as it is laid out. A Grid with the
/// strip's width unsized laid out the same, but laid the whole bar out
/// again each second as the clock drawn over it ticked; so would a
/// layout value marking the strip, read from lines made afresh as it
/// ticks.
struct StripSpansLines: Layout {
    let spacing: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGSize {
        let width = width(in: proposal, of: subviews)
        let heights = subviews.map {
            $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
        return CGSize(width: width, height: heights.reduce(0, +) + gaps(subviews))
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let lineProposal = ProposedViewSize(width: bounds.width, height: nil)
        var top = bounds.minY
        for subview in subviews {
            subview.place(
                at: CGPoint(x: bounds.minX, y: top), anchor: .topLeading,
                proposal: lineProposal)
            top += subview.sizeThatFits(lineProposal).height + spacing
        }
    }

    /// The widest of the lines in the width `proposal` offers, each no
    /// wider than its ideal.
    private func width(in proposal: ProposedViewSize, of subviews: Subviews) -> CGFloat {
        subviews.map { subview in
            min(
                subview.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)).width,
                subview.sizeThatFits(.unspecified).width)
        }
        .max() ?? 0
    }

    private func gaps(_ subviews: Subviews) -> CGFloat {
        spacing * CGFloat(max(subviews.count - 1, 0))
    }
}

/// Its view as wide as it's offered, its ideal width its own up to `cap`:
/// a song's name whole up to that, for the bar's parts to give way to,
/// and no more.
struct IdealWidthUpTo: Layout {
    let cap: CGFloat

    init(_ cap: CGFloat) {
        self.cap = cap
    }

    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let size = content.sizeThatFits(proposal)
        guard proposal.width == nil else { return size }
        return CGSize(width: min(size.width, cap), height: size.height)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        subviews.first?.place(
            at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}
