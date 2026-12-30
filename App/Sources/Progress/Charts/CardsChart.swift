import Charts
import SwiftUI

/// Flash cards by Leitner box (docs/design.md, *Progress*): how many come
/// up every day, every 3 days and every week. A card moves up a box each
/// time it is known, so the weekly box is the cards learned. Under them,
/// the reviews, and how often a card was right the first time it came up
/// in a day, which says what is known rather than what was drilled.
struct CardsChart: View {
    let tally: ProgressModel.CardTally
    /// The average day's share right the first time, in the range shown.
    var rightFirstTime: Double?

    var body: some View {
        ChartCard(
            title: "Flash cards",
            whatFillsIt: tally.boxes.isEmpty
                ? "Answer flash cards in Theory and Cards: how often each one comes up shows here."
                : nil
        ) {
            VStack(alignment: .leading, spacing: 6) {
                Chart(tally.boxes) { box in
                    BarMark(x: .value("Box", box.name), y: .value("Cards", box.cards))
                        .foregroundStyle(.chartSeries)
                        .annotation(position: .top) {
                            Text("\(box.cards)").font(.caption)
                        }
                }
                .chartYAxis(.hidden)
                .frame(height: 140)
                Text(reviewsLine).font(.caption)
            }
        } values: {
            ForEach(tally.boxes) { box in
                Text("\(box.name): \(box.cards == 1 ? "1 card" : "\(box.cards) cards")")
            }
        }
    }

    /// "86 reviews in all; right the first time each day: 78%".
    private var reviewsLine: String {
        let reviews = tally.reviews == 1 ? "1 review in all" : "\(tally.reviews) reviews in all"
        guard let rightFirstTime else { return reviews }
        return reviews
            + "; right the first time each day: \(Int((rightFirstTime * 100).rounded()))%"
    }
}

#Preview("Cards in every box") {
    CardsChart(
        tally: ProgressModel.CardTally(
            boxes: [
                ProgressModel.CardBox(box: 1, cards: 12), ProgressModel.CardBox(box: 2, cards: 7),
                ProgressModel.CardBox(box: 3, cards: 4),
            ],
            reviews: 86),
        rightFirstTime: 0.78
    )
    .frame(width: 812)
    .padding()
}

#Preview("No cards yet") {
    CardsChart(tally: ProgressModel.CardTally(boxes: [], reviews: 0))
        .frame(width: 812)
        .padding()
}
