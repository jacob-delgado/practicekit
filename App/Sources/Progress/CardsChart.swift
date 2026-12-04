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
