import SwiftUI

/// The bar's parts in a row, each as wide as it can use while the bar has
/// room. Where it hasn't, the parts marked with ``barPart(_:)`` give way
/// in turn: the click first, down to its ideal width, its button, or in
/// a step with a tempo of its own the tempo between − and +; then the
/// display, down to its ideal width, whole with its lines in their
/// shorter forms beside the session's controls, whose words the
/// window's width sets (``BarFit``); then the song's volume, to a button;
/// then the click below its ideal, to its button, which a step's own
/// tempo the window keeps never goes to (``ClickControls/StepsTempo``);
/// and last the display below its ideal, its title cut. The rest keep
/// their width. Room the display doesn't need, as in a session, whose
/// display is only as wide as its lines, goes back to the click, and
/// what is left sits before the display, so the session's controls, and
/// a part after them that keeps its width (the rig in a session), keep
/// to the bar's end. An HStack's layout priorities can't say this: below
/// a higher priority they keep only a part's narrowest, so the click,
/// kept whole, squeezed a step's title to "Sc…".
struct BarLayout: Layout {
    let spacing: CGFloat
    /// How the song's volume decides between its slider and its button.
    var volume = VolumeRule.whereItFits

    /// How the song's volume decides between its slider and its button.
    enum VolumeRule {
        /// A slider wherever the display fits beside it whole.
        case whereItFits
        /// A slider, or a button, whatever room the display leaves: in a
        /// session, where the steps' displays differ in width, so
        /// stepping never turns it from one to the other.
        case slider, button
    }

    /// A part of the bar that gives way.
    enum Part {
        /// The click, down to its ideal, then to its button.
        case click
        /// The display and the session's controls, which also take the
        /// room left over.
        case display
        /// The transport, its song's volume down to a button.
        case volume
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
                    widest: self.sizes(
                        in: ProposedViewSize(width: nil, height: proposal.height),
                        of: subviews, cache: &cache),
                    height: proposal.height)
            } else {
                subviews.map { widest(of: $0, height: proposal.height) }
            }
        cache.sizes[key] = sizes
        return sizes
    }

    /// Each part's size in a row `width` wide: as wide as it can use, then
    /// narrower, part by part in their turn, until the row fits; then the
    /// display offered all the room left, the click wider by the room the
    /// display didn't need, and the display offered what is left.
    private func fitting(
        _ subviews: Subviews, in width: CGFloat, widest: [CGSize], height: CGFloat?
    ) -> [CGSize] {
        var sizes = widest
        let available = width - gaps(subviews)
        func excess() -> CGFloat { sizes.map(\.width).reduce(0, +) - available }
        func offer(_ index: Int, _ room: CGFloat) {
            sizes[index] = subviews[index].sizeThatFits(
                ProposedViewSize(width: max(room, 0), height: height))
        }
        // A part's ideal is its floor: the click's button, or a step's
        // tempo between − and +; the display's lines in their shorter
        // forms, beside the session's buttons.
        func giveWay(_ index: Int?) {
            guard let index, excess() > 0 else { return }
            let floor = subviews[index].sizeThatFits(.unspecified).width
            offer(index, max(sizes[index].width - excess(), floor))
        }
        let part = { (wanted: Part) in subviews.firstIndex { $0[PartKey.self] == wanted } }
        let click = part(.click)
        giveWay(click)
        guard let display = part(.display) else { return sizes }
        giveWay(display)
        if let volume = part(.volume), givesWay(volumeShort: excess()) {
            // Short of whole by a point at least, so it's a button.
            offer(volume, sizes[volume].width - max(excess(), 1))
        }
        if excess() > 0, let click { offer(click, sizes[click].width - excess()) }
        offer(display, sizes[display].width - excess())
        if excess() < 0, let click {
            offer(click, min(sizes[click].width - excess(), widest[click].width))
        }
        offer(display, sizes[display].width - excess())
        return sizes
    }

    /// Whether the song's volume is a button, the row `short` of the room
    /// its parts would take as they stand.
    private func givesWay(volumeShort short: CGFloat) -> Bool {
        switch volume {
        case .whereItFits: short > 0
        case .slider: false
        case .button: true
        }
    }

    /// The most of the row `subview` can use: its size offered all the
    /// room there is, or, where it would take it all, as the display does
    /// without a session, its ideal.
    private func widest(of subview: LayoutSubview, height: CGFloat?) -> CGSize {
        let widest = subview.sizeThatFits(ProposedViewSize(width: .infinity, height: height))
        return widest.width.isFinite ? widest : subview.sizeThatFits(.unspecified)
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
