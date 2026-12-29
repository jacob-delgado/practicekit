import Foundation
import Journal
import Practice
import Theory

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
        var name: String { Leitner.howOften(box: box) }
    }

    /// The cards in each box, and reviews in all.
    struct CardTally {
        /// Boxes 1 to 3, each with its count; empty with no cards reviewed.
        let boxes: [CardBox]
        let reviews: Int
        /// Cards learned (``Leitner/isLearned(box:)``).
        var learned: Int {
            boxes.filter { Leitner.isLearned(box: $0.box) }.map(\.cards).reduce(0, +)
        }
    }

    /// `person`'s cards in each box, and their answers in all, as
    /// `journal` keeps them.
    static func cardTally(of person: Person, in journal: Journal) throws -> CardTally {
        // A card whose ID changed is no longer in any deck.
        let boxes = try journal.cardBoxes(for: person).filter { Cards.ids.contains($0.key) }
        guard !boxes.isEmpty else { return CardTally(boxes: [], reviews: 0) }
        return CardTally(
            boxes: Leitner.days.indices.map { index in
                CardBox(box: index + 1, cards: boxes.values.count { $0 == index + 1 })
            },
            reviews: try journal.cardAnswerCount(for: person, ofCards: Cards.ids))
    }
}
