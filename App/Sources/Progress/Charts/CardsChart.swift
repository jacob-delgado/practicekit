import Charts
import SwiftUI

/// Flash cards by Leitner box (docs/design.md, *Progress*): how many come
/// up every day, every 3 days and every week. A card moves up a box each
/// time it is known, so the weekly box is the cards learned.
struct CardsChart: View {
    let tally: ProgressModel.CardTally

    var body: some View {
        ChartCard(title: "Flash cards", isEmpty: tally.boxes.isEmpty) {
            VStack(alignment: .leading, spacing: 6) {
                Chart(tally.boxes) { box in
                    BarMark(x: .value("Box", box.name), y: .value("Cards", box.cards))
                        .annotation(position: .top) {
                            Text("\(box.cards)").font(.caption).foregroundStyle(.secondary)
                        }
                }
                .chartYAxis(.hidden)
                .frame(height: 140)
                Text(tally.reviews == 1 ? "1 review in all" : "\(tally.reviews) reviews in all")
                    .font(.caption).foregroundStyle(.secondary)
            }
        } values: {
            ForEach(tally.boxes) { box in
                Text("\(box.name): \(box.cards == 1 ? "1 card" : "\(box.cards) cards")")
            }
        }
    }
}

#Preview("Cards in every box") {
    CardsChart(
        tally: ProgressModel.CardTally(
            boxes: [
                ProgressModel.CardBox(box: 1, cards: 12), ProgressModel.CardBox(box: 2, cards: 7),
                ProgressModel.CardBox(box: 3, cards: 4),
            ],
            reviews: 86)
    )
    .frame(width: 812)
    .padding()
}

#Preview("No cards yet") {
    CardsChart(tally: ProgressModel.CardTally(boxes: [], reviews: 0))
        .frame(width: 812)
        .padding()
}
