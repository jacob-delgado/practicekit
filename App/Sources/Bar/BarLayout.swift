import SwiftUI

/// The bar's parts in a row, each as wide as it asks while the bar has
/// room. Where it hasn't, the parts marked with ``barPart(_:)`` give way
/// in the order of ``Part``'s cases, each down to its narrowest before
/// the next gives up any: the click first, then the display with the
/// session's controls, which give way among themselves (``BarFit``). The
/// rest keep their width. Room the display doesn't need, as in a
/// session, whose display is only as wide as its lines, goes back to
/// the click, and what is left sits before the display, so the session's
/// controls keep to the bar's end. An HStack's layout priorities can't
/// say this: below a higher priority they keep only a part's narrowest,
/// so the click, kept whole, squeezed a step's title to "Sc…".
struct BarLayout: Layout {
    let spacing: CGFloat

    /// A part of the bar that gives way, in the order of the cases.
    enum Part: Int, Comparable {
        /// The click, down to its button.
        case click
        /// The display and the session's controls, which also take the
        /// room left over.
        case display

        static func < (lhs: Part, rhs: Part) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// The parts' sizes for each proposal already laid out, as each costs
    /// a dozen measurements of parts that each hold several forms, and
    /// SwiftUI asks for the bar's size several times a pass. SwiftUI
    /// empties it whenever the bar or a part changes.
    struct Cache {
        fileprivate var sizes: [Proposal: [CGSize]] = [:]
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache
    ) -> CGSize {
        let sizes = sizes(in: proposal, of: subviews, cache: &cache)
        let used = sizes.map(\.width).reduce(0, +) + gaps(subviews)
        // As wide as offered, whatever the parts left, so the bar spans
        // the window.
        let width = proposal.width.map { $0.isFinite ? max($0, used) : used } ?? used
        return CGSize(width: width, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache
    ) {
        let widths = sizes(
            in: ProposedViewSize(width: bounds.width, height: proposal.height), of: subviews,
            cache: &cache
        ).map(\.width)
        let roomLeft = max(bounds.width - widths.reduce(0, +) - gaps(subviews), 0)
        var leading = bounds.minX
        for (subview, width) in zip(subviews, widths) {
            if subview[PartKey.self] == .display { leading += roomLeft }
            subview.place(
                at: CGPoint(x: leading, y: bounds.midY), anchor: .leading,
                proposal: ProposedViewSize(width: width, height: bounds.height))
            leading += width + spacing
        }
    }

    /// Each part's size in the row `proposal` offers, from the cache where
    /// it has been laid out before.
    private func sizes(
        in proposal: ProposedViewSize, of subviews: Subviews, cache: inout Cache
    ) -> [CGSize] {
        let key = Proposal(width: proposal.width, height: proposal.height)
        if let sizes = cache.sizes[key] { return sizes }
        let sizes =
            if let width = proposal.width, width.isFinite {
                fitting(
                    subviews, in: width,
                    ideals: self.sizes(
                        in: ProposedViewSize(width: nil, height: proposal.height),
                        of: subviews, cache: &cache),
                    height: proposal.height)
            } else {
                subviews.map { $0.sizeThatFits(.unspecified) }
            }
        cache.sizes[key] = sizes
        return sizes
    }

    /// Each part's size in a row `width` wide: as wide as it asks, then
    /// narrower, part by part in their order of giving way, until the row
    /// fits; then the click wider by the room the display didn't need,
    /// and the display offered whatever room is left.
    private func fitting(
        _ subviews: Subviews, in width: CGFloat, ideals: [CGSize], height: CGFloat?
    ) -> [CGSize] {
        var sizes = ideals
        let available = width - gaps(subviews)
        func excess() -> CGFloat { sizes.map(\.width).reduce(0, +) - available }
        func offer(_ index: Int, _ room: CGFloat) {
            sizes[index] = subviews[index].sizeThatFits(
                ProposedViewSize(width: max(room, 0), height: height))
        }
        let givingWay = subviews.indices
            .compactMap { index in subviews[index][PartKey.self].map { (index: index, part: $0) } }
            .sorted { $0.part < $1.part }
        for (index, _) in givingWay {
            guard excess() > 0 else { break }
            offer(index, sizes[index].width - excess())
        }
        let part = { (wanted: Part) in givingWay.first { $0.part == wanted }?.index }
        if excess() < 0, let click = part(.click) {
            offer(click, min(sizes[click].width - excess(), ideals[click].width))
        }
        if let display = part(.display) {
            offer(display, sizes[display].width - excess())
        }
        return sizes
    }

    private func gaps(_ subviews: Subviews) -> CGFloat {
        spacing * CGFloat(max(subviews.count - 1, 0))
    }
}

/// A row's proposal, as the cache's key.
private struct Proposal: Hashable {
    let width: CGFloat?
    let height: CGFloat?
}

/// Where a part of the bar stands in its order of giving way; nil for a
/// part that keeps its width.
private struct PartKey: LayoutValueKey {
    static let defaultValue: BarLayout.Part? = nil
}

extension View {
    /// Marks this view as `part` of a ``BarLayout``, which gives way in
    /// that part's turn.
    func barPart(_ part: BarLayout.Part) -> some View {
        layoutValue(key: PartKey.self, value: part)
    }

    /// This view drawn in the place of `steady`, which it is laid out as:
    /// for a readout that changes as it runs, a clock or a level, whose
    /// stand-in changes seldom. A change drawn over the row, not in it,
    /// doesn't lay the row out again, which in the bar measures several
    /// forms of each part: a session's clock cost the bar 60 ms a second.
    func laidOut(as steady: some View) -> some View {
        steady
            .hidden()
            .accessibilityHidden(true)
            .overlay(alignment: .leading) { self }
    }
}

/// Its view laid out as wide as it's offered, but with its narrowest
/// width as its ideal, so a `ViewThatFits` takes it wherever it fits at
/// all, not only where it fits whole: the session's display, whose lines
/// each take their longest form that fits the room they're given.
struct NarrowestIdeal: Layout {
    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGSize {
        let width = proposal.width ?? 0
        return subviews.first?.sizeThatFits(
            ProposedViewSize(width: width, height: proposal.height)) ?? .zero
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        subviews.first?.place(
            at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}

#Preview("Parts giving way, the first first") {
    BarLayout(spacing: 8) {
        Text("A part that keeps its width")
        Text("The first to give way").lineLimit(1).barPart(.click)
        Text("The next, which takes the rest").lineLimit(1)
            .frame(maxWidth: .infinity).background(.quaternary).barPart(.display)
    }
    .frame(width: 420)
    .padding()
}

#Preview("Room the display didn't need, back to the click") {
    BarLayout(spacing: 8) {
        Text("Keeps")
        ViewThatFits(in: .horizontal) {
            Text("The click, whole")
            Text("Click").fixedSize()
        }
        .barPart(.click)
        ViewThatFits(in: .horizontal) {
            Text("The display, in its long form")
            Text("Display").fixedSize()
        }
        .background(.quaternary).barPart(.display)
    }
    .frame(width: 240)
    .padding()
}
