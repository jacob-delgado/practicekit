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

/// Lines one under another, leading, as wide as they're offered, and
/// ideally as wide as the first, a song's name, up to `cap`. The lines
/// under it, the position or what a song loading or unable to play says,
/// take the name's width in their shorter forms and never set the
/// display's, so the bar's parts give way to the name alone, never to
/// the song loading, failing or playing on past 10:00.
struct FirstLineSetsIdealWidth: Layout {
    let cap: CGFloat
    let spacing: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGSize {
        let width =
            proposal.width ?? min(subviews.first?.sizeThatFits(.unspecified).width ?? 0, cap)
        let line = ProposedViewSize(width: width, height: nil)
        let heights = subviews.map { $0.sizeThatFits(line).height }
        return CGSize(
            width: width,
            height: heights.reduce(0, +) + spacing * CGFloat(max(subviews.count - 1, 0)))
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let line = ProposedViewSize(width: bounds.width, height: nil)
        var top = bounds.minY
        for subview in subviews {
            subview.place(at: CGPoint(x: bounds.minX, y: top), anchor: .topLeading, proposal: line)
            top += subview.sizeThatFits(line).height + spacing
        }
    }
}
