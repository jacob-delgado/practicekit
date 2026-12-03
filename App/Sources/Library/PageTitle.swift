import SwiftUI

extension Font {
    /// A screen's title, in New York, Apple's serif, as in the approved
    /// design: it marks where you are; everything else stays in the system
    /// font.
    static let pageTitle = Font.system(.largeTitle, design: .serif, weight: .bold)
}

/// A screen's title with its controls (a range, a rig, a button or two):
/// beside the title when both fit at their natural width, under it when
/// they don't, so on a small window (a 13-inch laptop's) the title is never
/// squeezed to a letter a line.
struct PageHeader<Accessory: View>: View {
    let title: String
    @ViewBuilder let accessory: Accessory

    var body: some View {
        TitleAndAccessory(spacing: 16) {
            Text(title)
                .font(.pageTitle)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            HStack { accessory }
        }
    }
}

/// Two views, the title and its accessory: in a row (the accessory at the
/// trailing edge) when their ideal widths fit the offered width, stacked
/// otherwise. Its size depends only on the width offered, never on a
/// measurement of itself, so a split view's column sizing cannot loop on it.
private struct TitleAndAccessory: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let title = subviews[0].sizeThatFits(.unspecified)
        let accessory = subviews[1].sizeThatFits(.unspecified)
        let together = title.width + spacing + accessory.width
        guard let width = proposal.width, width.isFinite else {
            return CGSize(width: together, height: max(title.height, accessory.height))
        }
        if together <= width {
            return CGSize(width: width, height: max(title.height, accessory.height))
        }
        let offer = ProposedViewSize(width: width, height: nil)
        let height =
            subviews[0].sizeThatFits(offer).height + spacing
            + subviews[1].sizeThatFits(offer).height
        return CGSize(width: width, height: height)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        guard subviews.count == 2 else { return }
        let title = subviews[0].sizeThatFits(.unspecified)
        let accessory = subviews[1].sizeThatFits(.unspecified)
        if title.width + spacing + accessory.width <= bounds.width {
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading,
                proposal: .unspecified)
            subviews[1].place(
                at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing,
                proposal: .unspecified)
        } else {
            let offer = ProposedViewSize(width: bounds.width, height: nil)
            let titleHeight = subviews[0].sizeThatFits(offer).height
            subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: offer)
            subviews[1].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + titleHeight + spacing),
                anchor: .topLeading, proposal: .unspecified)
        }
    }
}
