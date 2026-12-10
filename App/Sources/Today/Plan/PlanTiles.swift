import Library
import Practice
import SwiftUI

/// The plan as tiles, each as wide as its share of the time (docs/design.md,
/// *Today*): its minutes, its name and what it works on. A break is only
/// outlined. A long plan wraps onto more rows rather than shrink a tile
/// past reading.
struct PlanTiles: View {
    let steps: [PlannedStep]
    /// The steps in words.
    let names: StepNames

    var body: some View {
        WeightedRows(spacing: 8, minWidth: 88) {
            ForEach(steps) { step in
                tile(step)
                    .layoutValue(key: TileWeight.self, value: Double(max(step.minutes, 2)))
            }
        }
    }

    private func tile(_ step: PlannedStep) -> some View {
        let title = names.title(of: step, in: steps)
        let detail = names.detail(of: step, in: steps)
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(step.minutes) min").font(.caption)
                .monospacedDigit()
            Text(title).font(.callout.weight(.semibold))
            if let detail {
                Text(detail).font(.caption)
            }
            Spacer(minLength: 0)
        }
        .lineLimit(3)
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(background(step.step), in: .rect(cornerRadius: 10))
        .overlay {
            if step.kind == .rest {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(.separator, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        // One text, read as the tile shows it: a bare element has no role,
        // which the accessibility audit refuses.
        .accessibilityRepresentation {
            Text(
                [title, Self.minutes(step.minutes), detail].compactMap { $0 }
                    .joined(separator: ", "))
        }
    }

    /// "1 minute", "6 minutes".
    private static func minutes(_ count: Int) -> String {
        count == 1 ? "1 minute" : "\(count) minutes"
    }

    private func background(_ step: PracticeStep) -> AnyShapeStyle {
        switch step {
        case .rest: AnyShapeStyle(.clear)
        default: AnyShapeStyle(.quaternary.opacity(0.6))
        }
    }
}

#Preview("A 30-minute plan") {
    planTilesPreview(
        TodayModel.preview(
            PreviewLibrary.practiced(), length: .preset(30),
            song: PreviewLibrary.typicalSong, drills: [.warmUp, .scale, .changes]))
}

#Preview("Two hours, wrapped onto rows") {
    planTilesPreview(
        TodayModel.preview(
            PreviewLibrary.practiced(), length: .other(120),
            song: PreviewLibrary.longTitleSong, drills: [.warmUp, .scale, .changes]))
}

#Preview("Five minutes of drills") {
    planTilesPreview(
        TodayModel.preview(PreviewLibrary.practiced(), length: .preset(5), drills: [.warmUp]))
}

/// The tiles of `model`'s plan, as wide as Today's column.
@MainActor
private func planTilesPreview(_ model: TodayModel) -> some View {
    PlanTiles(
        steps: model.draft?.steps ?? [],
        names: StepNames(
            targets: model.targets(songs: PreviewLibrary.songs), songs: PreviewLibrary.songs)
    )
    .frame(width: 592)
    .padding()
}

/// A tile's share of its row.
private struct TileWeight: LayoutValueKey {
    static let defaultValue = 1.0
}

/// Lays its views out in as few rows as keep each at least `minWidth`, the
/// rows as even by weight as they can be, so a view's width says its
/// weight alike in every row. In a row each view is as wide as its share
/// of the row by its weight, but never narrower than `minWidth`, and all
/// are as tall as the tallest.
private struct WeightedRows: Layout {
    var spacing: CGFloat
    var minWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // An unbounded or missing width lays out as one comfortable row.
        let proposed = proposal.width ?? .infinity
        let width = proposed.isFinite ? proposed : 480
        let heights = rows(subviews, in: width).map { row in
            rowHeight(subviews[row], in: width)
        }
        let height = heights.reduce(0, +) + spacing * CGFloat(max(heights.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        var y = bounds.minY
        for row in rows(subviews, in: bounds.width) {
            let views = subviews[row]
            let height = rowHeight(views, in: bounds.width)
            var x = bounds.minX
            for (view, width) in zip(views, widths(views, in: bounds.width)) {
                view.place(
                    at: CGPoint(x: x, y: y), anchor: .topLeading,
                    proposal: ProposedViewSize(width: width, height: height))
                x += width + spacing
            }
            y += height + spacing
        }
    }

    /// The views of each row: as few rows as hold them at `minWidth`,
    /// each taking its share of the total weight, so a long view isn't
    /// stretched in a row of few; a row ends at a view more than half of
    /// which would go past that share, or once it holds as many as fit.
    private func rows(_ views: Subviews, in width: CGFloat) -> [Range<Int>] {
        let count = views.count
        guard count > 0 else { return [] }
        guard width.isFinite, width > 0 else { return [0..<count] }
        let fit = max(1, Int((width + spacing) / (minWidth + spacing)))
        let rowCount = (count + fit - 1) / fit
        let weights = views.map { $0[TileWeight.self] }
        let share = weights.reduce(0, +) / Double(rowCount)
        var rows: [Range<Int>] = []
        var start = 0
        var weight = 0.0
        for index in weights.indices {
            let full = index - start == fit
            // Early only where the views left still fit the rows left.
            let restFit = count - index <= fit * (rowCount - rows.count - 1)
            let pastShare = restFit && weight + weights[index] / 2 > share
            if index > start, full || pastShare {
                rows.append(start..<index)
                start = index
                weight = 0
            }
            weight += weights[index]
        }
        return rows + [start..<count]
    }

    private func rowHeight(_ views: Subviews.SubSequence, in width: CGFloat) -> CGFloat {
        zip(views, widths(views, in: width)).map { view, width in
            view.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }.max() ?? 0
    }

    /// Each view's width: its weight's share of the row. One whose share
    /// is under `minWidth` gets `minWidth`, and the rest share what's
    /// left, until every share fits.
    private func widths(_ views: Subviews.SubSequence, in width: CGFloat) -> [CGFloat] {
        let weights = views.map { $0[TileWeight.self] }
        let free = width - spacing * CGFloat(max(views.count - 1, 0))
        var atMinimum = Set<Int>()
        while atMinimum.count < weights.count {
            let shared = weights.indices.filter { !atMinimum.contains($0) }
            let total = shared.map { weights[$0] }.reduce(0, +)
            let left = free - minWidth * CGFloat(atMinimum.count)
            guard total > 0 else { break }
            let share = { (index: Int) in left * CGFloat(weights[index] / total) }
            let narrow = shared.filter { share($0) < minWidth }
            guard !narrow.isEmpty else {
                return weights.indices.map { atMinimum.contains($0) ? minWidth : share($0) }
            }
            atMinimum.formUnion(narrow)
        }
        return weights.map { _ in minWidth }
    }
}
