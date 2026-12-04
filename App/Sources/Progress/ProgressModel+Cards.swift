import Foundation
import Journal
import Practice

/// Flash cards, for Progress's chart.
extension ProgressModel {
    /// The cards in one Leitner box.
    struct CardBox: Identifiable {
        /// The box, 1 to 3.
        let box: Int
        let cards: Int
        var id: Int { box }

        /// How often the box comes up: "Every day", "Every 3 days",
        /// "Every week". Plainer than a box number.
        var name: String {
            switch Leitner.days[box - 1] {
            case 1: "Every day"
            case 7: "Every week"
            case let days: "Every \(days) days"
            }
        }
    }

    /// The cards in each box, and reviews in all.
    struct CardTally {
        /// Boxes 1 to 3, each with its count; empty with no cards reviewed.
        let boxes: [CardBox]
        let reviews: Int
        /// Cards in the last box: learned.
        var learned: Int { boxes.last?.cards ?? 0 }
    }

    static func cardTally(_ reviews: [CardReview]) -> CardTally {
        guard !reviews.isEmpty else { return CardTally(boxes: [], reviews: 0) }
        return CardTally(
            boxes: Leitner.days.indices.map { index in
                CardBox(box: index + 1, cards: reviews.filter { $0.box == index + 1 }.count)
            },
            reviews: reviews.map(\.reviews).reduce(0, +))
    }
}
