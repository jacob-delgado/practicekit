import SwiftUI

/// Its subviews side by side where their ideal widths fit `width`, else
/// one under another, leading: chosen as it lays them out (`AnyLayout`),
/// so they stay the same views whichever way they lie. A `ViewThatFits`
/// builds each of its candidates anew, and a button pressed as its row
/// changed width lost the keyboard's focus.
///
/// Once `width` is measured, it lays them out in that, never the width a
/// parent offers: a grid asks a cell its height at a narrower width than
/// it then places it at, and a sentence wrapped there, or a choice made
/// there, set the row's height for a layout it wasn't placed in, leaving a
/// blank band above it.
struct BesideOrUnder: Layout {
    /// The width it's laid out in, as measured; until it is, or where
    /// nothing measures it, the width offered.
    var width: CGFloat?
    /// Between subviews side by side.
    var besideSpacing: CGFloat
    /// Between subviews one under another.
    var underSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let proposal = inWidth(proposal)
        let layout = layout(of: subviews, in: proposal.width)
        var inner = layout.makeCache(subviews: subviews)
        return layout.sizeThatFits(proposal: proposal, subviews: subviews, cache: &inner)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let proposal = inWidth(proposal)
        let layout = layout(of: subviews, in: width ?? bounds.width)
        var inner = layout.makeCache(subviews: subviews)
        layout.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &inner)
    }

    /// The first line's text baseline, so a label beside it lines up with
    /// that line: side by side, the subviews' own, which they line up on;
    /// one under another, the first's.
    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
        subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        guard guide == .firstTextBaseline, let first = subviews.first else { return nil }
        let laidOutIn = width ?? bounds.width
        guard isUnder(subviews, in: laidOutIn) else {
            let baselines = subviews.map { $0.dimensions(in: .unspecified)[.firstTextBaseline] }
            return bounds.minY + (baselines.max() ?? 0)
        }
        let proposal = ProposedViewSize(width: laidOutIn, height: nil)
        return bounds.minY + first.dimensions(in: proposal)[.firstTextBaseline]
    }

    /// `offered` in `width` once it's measured.
    private func inWidth(_ offered: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: width ?? offered.width, height: offered.height)
    }

    /// The least width a subview takes side by side, where its ideal
    /// width is less: a slider's, whose ideal is too short to set finely.
    struct LeastWidthBeside: LayoutValueKey {
        static let defaultValue: CGFloat = 0
    }

    /// Side by side, or one under another (``isUnder(_:in:)``).
    private func layout(of subviews: Subviews, in width: CGFloat?) -> AnyLayout {
        isUnder(subviews, in: width)
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: underSpacing))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: besideSpacing))
    }

    /// One under another where the subviews' ideal widths don't fit
    /// `width`; side by side where they do, or with no width, as when
    /// asked for an ideal size.
    private func isUnder(_ subviews: Subviews, in width: CGFloat?) -> Bool {
        guard let width, width.isFinite else { return false }
        let ideal =
            subviews.map { max($0.sizeThatFits(.unspecified).width, $0[LeastWidthBeside.self]) }
            .reduce(0, +) + besideSpacing * CGFloat(max(subviews.count - 1, 0))
        return ideal > width
    }
}
