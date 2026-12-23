import SwiftUI

// Type has three roles, one face each (App/CLAUDE.md, *Type*), and each
// is one modifier on a title's Text, setting its face and the heading
// VoiceOver moves by together. The fonts are this file's alone, so no
// title takes the look without the heading; and only here does
// SwiftLint's serif_only_in_titles let the serif be written.
extension Font {
    fileprivate static let pageTitle = Font.system(.largeTitle, design: .serif, weight: .bold)
    fileprivate static let paneTitle = Font.system(.title, design: .serif, weight: .bold)
    fileprivate static let sheetTitle = Font.title2.bold()
}

extension Text {
    /// A page's title, in New York, Apple's serif, as in the approved
    /// design: it marks where you are; everything else stays in the system
    /// font. A heading, which VoiceOver moves to (VO-Command-H) and lists
    /// in the rotor's Headings.
    func pageTitleStyle() -> some View {
        font(.pageTitle).accessibilityAddTraits(.isHeader)
    }

    /// The title of a pane inside a page (the song in the player, a key or
    /// mode opened in Learn, a setlist opened in Setlists) or of a window
    /// that isn't a page (the Review window's person's practice): New
    /// York, a size under a page's, and a heading.
    func paneTitleStyle() -> some View {
        font(.paneTitle).accessibilityAddTraits(.isHeader)
    }

    /// Every sheet's title, in the system font: a sheet is presented over a
    /// screen, as the Mac's own dialogs are, so it never takes the serif
    /// that marks where you are. A heading all the same.
    func sheetTitleStyle() -> some View {
        font(.sheetTitle).accessibilityAddTraits(.isHeader)
    }
}

/// A screen's title with its controls (a range, a rig, a button or two):
/// beside the title when both fit at their natural width, under it when
/// they don't, so on a small window (a 13-inch laptop's) the title is never
/// squeezed to a letter a line.
struct PageHeader<Accessory: View>: View {
    /// What the title names: a page, or a pane inside one.
    enum Role {
        case page, pane
    }

    let title: String
    var role = Role.page
    @ViewBuilder let accessory: Accessory

    var body: some View {
        TitleAndAccessory(spacing: 16) {
            titleText.lineLimit(2)
            HStack { accessory }
        }
    }

    @ViewBuilder private var titleText: some View {
        switch role {
        case .page: Text(title).pageTitleStyle()
        case .pane: Text(title).paneTitleStyle()
        }
    }
}

/// Two views, the title and its accessory: in a row (the accessory at the
/// trailing edge) when their ideal widths fit the offered width, stacked
/// otherwise, and stacked when no width is offered. Its size depends only on the width offered, never on a
/// measurement of itself, so a split view's column sizing cannot loop on it.
private struct TitleAndAccessory: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let title = subviews[0].sizeThatFits(.unspecified)
        let accessory = subviews[1].sizeThatFits(.unspecified)
        let together = title.width + spacing + accessory.width
        // With no width offered (asked for an ideal size), the compact,
        // stacked size: a split view never makes a column narrower than its
        // content's ideal width, so a header must not ask for more.
        guard let width = proposal.width, width.isFinite else {
            return CGSize(
                width: max(title.width, accessory.width),
                height: title.height + spacing + accessory.height)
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

/// Views in rows that wrap: as many as fit the offered width on a row, then
/// the next row, like pedals on a smaller board. Its size depends only on
/// the width offered, never on a measurement of itself, so a split view's
/// column sizing cannot loop on it.
struct FlowLayout: Layout {
    var spacing: CGFloat = 12

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // With no width offered (asked for an ideal size), one to a row: a
        // split view never makes a column narrower than its content's ideal
        // width, so the board must not ask for one long row.
        let offered = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 0
        let rows = rows(for: subviews, width: offered)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        var y = bounds.minY
        for row in rows(for: subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let offer = offer(to: subviews[index], inRowOf: bounds.width)
                let size = subviews[index].sizeThatFits(offer)
                subviews[index].place(
                    at: CGPoint(x: x, y: y + row.height - size.height), proposal: offer)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    /// Its first line's text baseline, the first subview's as placed, so
    /// a label beside it lines up with that line, not the middle.
    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
        subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        guard guide == .firstTextBaseline,
            let row = rows(for: subviews, width: bounds.width).first,
            let first = row.indices.first
        else { return nil }
        let placed = subviews[first].dimensions(
            in: offer(to: subviews[first], inRowOf: bounds.width))
        return bounds.minY + row.height - placed.height + placed[.firstTextBaseline]
    }

    /// Its ideal size, or a row's width where that's narrower, on a row of
    /// its own: a view that can narrow, a segmented picker or a sentence,
    /// does, where at its ideal width it ran past the row's ends and was
    /// cut off. With no width to fit (`width` 0, as when asked for an
    /// ideal size), its ideal.
    private func offer(to subview: LayoutSubview, inRowOf width: CGFloat) -> ProposedViewSize {
        guard width > 0, subview.sizeThatFits(.unspecified).width > width else {
            return .unspecified
        }
        return ProposedViewSize(width: width, height: nil)
    }

    /// One row: which subviews, and its width and height.
    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    /// Which subviews go on each row, and each row's width and height.
    private func rows(for subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(offer(to: subviews[index], inRowOf: width))
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if !current.indices.isEmpty, needed > width {
                rows.append(current)
                current = Row(indices: [index], width: size.width, height: size.height)
            } else {
                current = Row(
                    indices: current.indices + [index], width: needed,
                    height: max(current.height, size.height))
            }
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}

#Preview("The three title roles") {
    VStack(alignment: .leading, spacing: 16) {
        Text("Today").pageTitleStyle()
        Text("Harbor Road").paneTitleStyle()
        Text("Session Saved").sheetTitleStyle()
        Text("Everything else is in the system's text styles.")
    }
    .padding()
    .frame(width: 420, alignment: .leading)
}

#Preview("Title beside its controls") {
    PageHeader(title: "Progress") {
        Picker("Range", selection: .constant(0)) {
            Text("Week").tag(0)
            Text("Month").tag(1)
            Text("Year").tag(2)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }
    .frame(width: 760)
    .padding()
}

#Preview("Long title over its controls") {
    PageHeader(title: "Import Songs from Your Music Folder") {
        Button("Choose Files…") {}
        Button("Get the Separation Model") {}
    }
    .frame(width: 360)
    .padding()
}
