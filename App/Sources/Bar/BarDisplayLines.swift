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
/// as wide as the first, a song's name: up to `ideal` asked their ideal
/// and up to `widest` asked the most they can use, the two widths the
/// bar's parts give way to in their turns (``BarLayout``). The lines
/// under it, the position or what a song loading or unable to play says,
/// take the name's width in their shorter forms and never set the
/// display's, so the bar's parts give way to the name alone, never to
/// the song loading, failing or playing on past 10:00; but never
/// narrower than those lines at their narrowest, so a short name
/// ("Tide") never cuts "Can't play." to "Can't…".
struct FirstLineSetsWidth: Layout {
    let ideal: CGFloat
    let widest: CGFloat
    let spacing: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGSize {
        let width = width(in: proposal, of: subviews)
        let line = ProposedViewSize(width: width, height: nil)
        let heights = subviews.map { $0.sizeThatFits(line).height }
        return CGSize(
            width: width,
            height: heights.reduce(0, +) + spacing * CGFloat(max(subviews.count - 1, 0)))
    }

    /// As wide as offered; else the name's width, up to `ideal` for the
    /// ideal and up to `widest` offered all the room there is, and never
    /// narrower than the lines under the name at their narrowest. A
    /// finite offer is taken whole, floor or not: a container measuring
    /// how far the lines can shrink (an HStack offers 0) would read a
    /// floor there as lines that can't stretch.
    private func width(in proposal: ProposedViewSize, of subviews: Subviews) -> CGFloat {
        if let offered = proposal.width, offered.isFinite { return offered }
        let name = subviews.first?.sizeThatFits(.unspecified).width ?? 0
        let narrowest =
            subviews.dropFirst()
            .map { $0.sizeThatFits(ProposedViewSize(width: 0, height: nil)).width }
            .max() ?? 0
        return max(min(name, proposal.width == nil ? ideal : widest), narrowest)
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

/// The display without a session: as wide as offered, never narrower
/// than `minimum`, and asked its ideal or the most it can use, as wide
/// as its content says, or `fixed`. A frame with no maximum asks for all
/// the room there is, which the bar reads as no widest at all: this
/// keeps the display's widest its name's, which the click gives way to.
struct DisplayFrame: Layout {
    let minimum: CGFloat
    var fixed: CGFloat?

    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGSize {
        let width =
            if let offered = proposal.width, offered.isFinite {
                max(offered, minimum)
            } else {
                max(fixed ?? subviews.first?.sizeThatFits(proposal).width ?? 0, minimum)
            }
        let height =
            subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: proposal.height))
            .height ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        subviews.first?.place(
            at: bounds.origin, anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}
