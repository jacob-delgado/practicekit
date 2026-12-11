import SwiftUI

/// The Theory page's circle, the key's text and the flash card, placed by
/// the width the page gives them as one layout: a window crossing a width
/// moves the three, never rebuilds them, so a sound playing in the panel
/// plays on and focus stays where it was. The width is the one offered,
/// which is less than the window's where scroll bars show, so the three
/// never claim more than there is.
struct TheoryLayout: Layout {
    /// Where the card goes: beside the circle and the key on a wide
    /// window; under the key's text, in its column, on a medium one, so no
    /// space is left empty beside it; under the circle and the key's text
    /// where their column is narrower than the card, so the key's chords
    /// stay in view beside the circle; under everything on a 13-inch
    /// laptop's smallest window, so nothing is squeezed or cut off.
    private enum Arrangement {
        case side
        case cardUnderPanel
        case cardUnderBoth
        case stacked
    }

    /// The narrowest the key's text is beside the circle and the card.
    var panelMinimumWidth: CGFloat
    var spacing: CGFloat = 24
    var rowSpacing: CGFloat = 18

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 0
        return frames(of: subviews, width: width).reduce(CGRect.zero) { $0.union($1) }.size
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        for (subview, frame) in zip(subviews, frames(of: subviews, width: bounds.width)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size))
        }
    }

    /// Where the card goes in `width`, beside a circle `circle` wide, for
    /// a card `card` wide: in the panel's column only where the column is
    /// as wide as the card.
    private func arrangement(in width: CGFloat, circle: CGFloat, card: CGFloat) -> Arrangement {
        let besideCircle = circle + spacing
        if width >= besideCircle + panelMinimumWidth + spacing + card { return .side }
        if width >= besideCircle + max(card, panelMinimumWidth) { return .cardUnderPanel }
        return width >= besideCircle + panelMinimumWidth ? .cardUnderBoth : .stacked
    }

    /// The circle's, the panel's and the card's frames, in that order,
    /// across `width`, tops aligned where they sit side by side.
    private func frames(of subviews: Subviews, width: CGFloat) -> [CGRect] {
        guard subviews.count == 3 else { return [] }
        let circle = subviews[0].sizeThatFits(.unspecified)
        let card = subviews[2].sizeThatFits(.unspecified)
        let panel = { (panelWidth: CGFloat) in
            CGSize(
                width: panelWidth,
                height: subviews[1].sizeThatFits(ProposedViewSize(width: panelWidth, height: nil))
                    .height)
        }
        switch arrangement(in: width, circle: circle.width, card: card.width) {
        case .side:
            let besideCircle = circle.width + spacing
            let panelSize = panel(max(width - besideCircle - card.width - spacing, 0))
            return [
                CGRect(origin: .zero, size: circle),
                CGRect(origin: CGPoint(x: besideCircle, y: 0), size: panelSize),
                CGRect(
                    origin: CGPoint(x: besideCircle + panelSize.width + spacing, y: 0), size: card),
            ]
        case .cardUnderPanel:
            let besideCircle = circle.width + spacing
            let panelSize = panel(max(width - besideCircle, 0))
            return [
                CGRect(origin: .zero, size: circle),
                CGRect(origin: CGPoint(x: besideCircle, y: 0), size: panelSize),
                CGRect(
                    origin: CGPoint(x: besideCircle, y: panelSize.height + rowSpacing), size: card),
            ]
        case .cardUnderBoth:
            let besideCircle = circle.width + spacing
            let panelSize = panel(max(width - besideCircle, 0))
            let cardTop = max(circle.height, panelSize.height) + rowSpacing
            return [
                CGRect(origin: .zero, size: circle),
                CGRect(origin: CGPoint(x: besideCircle, y: 0), size: panelSize),
                CGRect(origin: CGPoint(x: 0, y: cardTop), size: card),
            ]
        case .stacked:
            let panelSize = panel(width)
            let panelTop = circle.height + rowSpacing
            return [
                CGRect(origin: .zero, size: circle),
                CGRect(origin: CGPoint(x: 0, y: panelTop), size: panelSize),
                CGRect(
                    origin: CGPoint(x: 0, y: panelTop + panelSize.height + rowSpacing), size: card),
            ]
        }
    }
}
