import Library
import Practice
import SwiftUI

/// The plan as tiles, each as wide as its share of the time (docs/design.md,
/// *Today*): its minutes, its name and what it works on. Song steps are
/// tinted; a break is only outlined. A long plan wraps onto more rows
/// rather than shrink a tile past reading.
struct PlanTiles: View {
    let steps: [PlannedStep]
    /// What a step works on, in words.
    let detail: (PracticeStep) -> String?

    var body: some View {
        WeightedRows(spacing: 8, minWidth: 88) {
            ForEach(steps) { step in
                tile(step)
                    .layoutValue(key: TileWeight.self, value: Double(max(step.minutes, 2)))
            }
        }
    }

    private func tile(_ step: PlannedStep) -> some View {
        let detail = detail(step.step)
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(step.minutes) min").font(.caption)
                .monospacedDigit()
            Text(step.step.title).font(.callout.weight(.semibold))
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
                [step.step.title, Self.minutes(step.minutes), detail].compactMap { $0 }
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
        case .song, .coldRun, .hearIt, .eyesClosed: AnyShapeStyle(Color.accentColor.opacity(0.15))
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
    PlanTiles(steps: model.draft?.steps ?? []) {
        $0.detail(
            targets: model.targets(songs: PreviewLibrary.songs), on: .now,
            songs: PreviewLibrary.songs)
    }
    .frame(width: 592)
    .padding()
}

/// A tile's share of its row.
private struct TileWeight: LayoutValueKey {
    static let defaultValue = 1.0
}

/// Lays its views out in as few rows as keep each at least `minWidth`, the
/// rows as even as they can be. In a row each view gets `minWidth` and a
/// share of what's left by its weight, and all are as tall as the tallest.
private struct WeightedRows: Layout {
    var spacing: CGFloat
    var minWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // An unbounded or missing width lays out as one comfortable row.
        let proposed = proposal.width ?? .infinity
        let width = proposed.isFinite ? proposed : 480
        let heights = rows(subviews.count, in: width).map { row in
            rowHeight(subviews[row], in: width)
        }
        let height = heights.reduce(0, +) + spacing * CGFloat(max(heights.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        var y = bounds.minY
        for row in rows(subviews.count, in: bounds.width) {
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

    /// The views of each row: as many as fit at `minWidth`, spread evenly.
    private func rows(_ count: Int, in width: CGFloat) -> [Range<Int>] {
        guard count > 0 else { return [] }
        guard width.isFinite, width > 0 else { return [0..<count] }
        let fit = max(1, Int((width + spacing) / (minWidth + spacing)))
        let rowCount = (count + fit - 1) / fit
        let perRow = (count + rowCount - 1) / rowCount
        return stride(from: 0, to: count, by: perRow).map { $0..<min($0 + perRow, count) }
    }

    private func rowHeight(_ views: Subviews.SubSequence, in width: CGFloat) -> CGFloat {
        zip(views, widths(views, in: width)).map { view, width in
            view.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }.max() ?? 0
    }

    private func widths(_ views: Subviews.SubSequence, in width: CGFloat) -> [CGFloat] {
        let weights = views.map { $0[TileWeight.self] }
        let total = weights.reduce(0, +)
        let free = width - spacing * CGFloat(max(views.count - 1, 0))
        let extra = max(0, free - minWidth * CGFloat(views.count))
        guard total > 0 else { return weights.map { _ in minWidth } }
        return weights.map { minWidth + extra * CGFloat($0 / total) }
    }
}
