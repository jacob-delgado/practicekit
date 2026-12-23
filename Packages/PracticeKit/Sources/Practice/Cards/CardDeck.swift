import Foundation
import Theory

/// The flash card decks (docs/design.md, *Theory and cards*): what is due,
/// the key or mode a fifth up from the page's, telling the modes apart,
/// the fretboard, the notes in each chord, and intervals.
public enum CardDeck: CaseIterable, Hashable, Identifiable, Sendable {
    case due, fifthUp, modes, fretboard, chordNotes, intervals

    /// The deck itself.
    public var id: Self { self }

    /// Whether the deck asks about what the Theory page shows: A Fifth Up,
    /// whose cards change as the page turns.
    public var followsThePage: Bool { self == .fifthUp }

    /// Whether a card answered leaves the deck: Due, so the same position
    /// is already the next card.
    public var answeredCardsLeave: Bool { self == .due }

    /// Whether the deck holds back a card the page answers until the page
    /// turns: Due, which asks about any key or mode. A Fifth Up asks about
    /// another than the page's, and the others about none.
    public var holdsBackWhatThePageAnswers: Bool { self == .due }

    /// The deck's cards in the order they are asked, beside `page`, dealt
    /// on `day` with the person's cards standing as `dealt` then and as
    /// `standings` at `now`.
    public func cards(
        beside page: TheoryPage, dealtOn day: Date, dealt: [String: Leitner.Standing],
        standings: [String: Leitner.Standing], now: Date
    ) -> [Card] {
        switch self {
        // In the day's order, so no answer follows from the one before,
        // the missed first; none the page answers.
        case .due:
            Leitner.studyOrder(
                Cards.inDailyOrder(
                    Self.due(standings, now: now).filter { !page.answers($0) }, on: day),
                standings: standings, now: now)
        // A fifth up, so the answer is never the one on the page, and
        // none the page answers.
        case .fifthUp:
            switch page {
            case .keys(let key, let ring):
                Cards.about(key.neighbors.dominant, besides: key, on: ring)
            case .modes(let modal): Cards.about(modal.fifthUp)
            }
        // Mixed: each Which Mode card is on A, so in a fixed order the
        // order would give the answer before the ear did.
        case .modes:
            Cards.inDailyOrder(Cards.modes, on: day)
        // Due first, the missed first, then new from the low E string.
        case .fretboard:
            Leitner.studyOrder(Cards.fretboardInDailyOrder(on: day), standings: dealt, now: day)
        // Due first, the missed first, then new from the open chords.
        case .chordNotes:
            Leitner.studyOrder(Cards.chordNotesInDailyOrder(on: day), standings: dealt, now: day)
        case .intervals:
            Cards.inDailyOrder(
                Cards.all.filter { [.intervalsByEar, .intervalSizes].contains($0.deck) }, on: day)
        }
    }

    /// What A Fifth Up asks about beside `page`, which names it: "D major"
    /// beside G major and beside E minor at its place, as every key card
    /// is about a major key; "D Mixolydian" beside G Mixolydian.
    public static func fifthUpName(beside page: TheoryPage) -> String {
        switch page {
        case .keys(let key, _): key.neighbors.dominant.name
        case .modes(let modal): modal.fifthUp.name
        }
    }

    /// The cards due on `now`'s day that Due holds back beside `page`,
    /// which answers them, until the page turns.
    public static func heldBack(
        beside page: TheoryPage, standings: [String: Leitner.Standing], now: Date
    ) -> [Card] {
        due(standings, now: now).filter(page.answers)
    }

    /// The cards answered before that are due on `now`'s day.
    private static func due(_ standings: [String: Leitner.Standing], now: Date) -> [Card] {
        Cards.all.filter { card in
            guard let standing = standings[card.id] else { return false }
            return Leitner.isDue(box: standing.box, reviewed: standing.reviewed, now: now)
        }
    }
}
