import Foundation
import Theory

/// The flash card decks (docs/design.md, *Theory and cards*), in the
/// order a beginner meets them: what is due, the fretboard, the notes in
/// each chord, intervals, then the key or mode a fifth up from the page's
/// and telling the modes apart, which build on the first lessons.
public enum CardDeck: CaseIterable, Hashable, Identifiable, Sendable {
    case due, fretboard, chordNotes, intervals, fifthUp, modes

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
    /// `standings` at `now`. Each `pass` through the deck after the first,
    /// 0, mixes it anew (``Cards/inDailyOrder(_:on:pass:calendar:)``).
    public func cards(
        beside page: TheoryPage, dealtOn day: Date, pass: Int = 0,
        dealt: [String: Leitner.Standing], standings: [String: Leitner.Standing], now: Date
    ) -> [Card] {
        switch self {
        // In the day's order, so no answer follows from the one before,
        // the missed first; none the page answers.
        case .due:
            Leitner.studyOrder(
                Cards.inDailyOrder(
                    Self.due(standings, now: now).filter { !page.answers($0) }, on: day,
                    pass: pass),
                standings: standings, now: now)
        // A fifth up, so the answer is never the one on the page, and
        // none the page answers: in its own order the first time through,
        // mixed after.
        case .fifthUp:
            if pass == 0 {
                fifthUp(beside: page)
            } else {
                Cards.inDailyOrder(fifthUp(beside: page), on: day, pass: pass)
            }
        // Mixed: each Which Mode card is on A, so in a fixed order the
        // order would give the answer before the ear did.
        case .modes:
            Cards.inDailyOrder(Cards.modes, on: day, pass: pass)
        // Due first, the missed first, then new from the low E string.
        case .fretboard:
            Leitner.studyOrder(
                Cards.fretboardInDailyOrder(on: day, pass: pass), standings: dealt, now: day)
        // Due first, the missed first, then new from the open chords.
        case .chordNotes:
            Leitner.studyOrder(
                Cards.chordNotesInDailyOrder(on: day, pass: pass), standings: dealt, now: day)
        case .intervals:
            Cards.inDailyOrder(Self.intervalCards, on: day, pass: pass)
        }
    }

    /// How many of the deck's cards beside `page` the person has learned,
    /// in the weekly box by `standings` (``Leitner/isLearned(box:)``), of
    /// how many: "14 of 48 learned". Nil for Due, which has no set of its
    /// own.
    public func learned(
        beside page: TheoryPage, standings: [String: Leitner.Standing]
    ) -> (count: Int, of: Int)? {
        let cards: [Card]
        switch self {
        case .due: return nil
        case .fifthUp: cards = fifthUp(beside: page)
        case .modes: cards = Cards.modes
        case .fretboard: cards = Cards.all.filter { $0.deck == .fretboard }
        case .chordNotes:
            cards = Cards.all.filter {
                [.majorChordNotes, .minorChordNotes, .seventhChordNotes].contains($0.deck)
            }
        case .intervals: cards = Self.intervalCards
        }
        let learned = cards.filter { Leitner.isLearned(box: standings[$0.id]?.box ?? 1) }
        return (learned.count, cards.count)
    }

    /// Over the deck's card: the lesson its cards ask about advised first,
    /// never a lock, while it's still to do in `done`: Keys lesson 7's
    /// chords for Chord Notes, which comes before it in the deck order,
    /// and the Modes lessons for Which Mode. Nil for the other decks.
    public func advice(done: Set<String>) -> String? {
        switch self {
        case .chordNotes: Self.chordNotesAdvice(done: done)
        case .modes: TheoryLesson.whichModeAdvice(done: done)
        case .due, .fretboard, .intervals, .fifthUp: nil
        }
    }

    /// Keys lesson 7, "Chords that live in a key", advised over Chord
    /// Notes until it's done.
    private static func chordNotesAdvice(done: Set<String>) -> String? {
        let lessons = TheoryLesson.keys
        guard let index = lessons.firstIndex(where: { $0.id == "keys.chords" }),
            !done.contains(lessons[index].id)
        else { return nil }
        return
            "Best after Keys lesson \(index + 1), “\(lessons[index].title)”. You can answer these now; this is only advice."
    }

    /// The Intervals deck's cards: by ear and by size, Keys lesson 3's.
    private static let intervalCards = Cards.all.filter {
        [.intervalsByEar, .intervalSizes].contains($0.deck)
    }

    /// A Fifth Up's cards beside `page`, in their own order.
    private func fifthUp(beside page: TheoryPage) -> [Card] {
        switch page {
        case .keys(let key, let ring): Cards.about(key.neighbors.dominant, besides: key, on: ring)
        case .modes(let modal): Cards.about(modal.fifthUp)
        }
    }

    /// What A Fifth Up asks about beside `page`, which names it: "D major"
    /// beside G major and beside E minor at its place, as every key card
    /// is about a major key; "D Mixolydian" beside G Mixolydian. A mode is
    /// named as its cards write it, one set for each home: "D♭ Mixolydian"
    /// beside F♯ Mixolydian, where the circle's next key writes it C♯.
    public static func fifthUpName(beside page: TheoryPage) -> String {
        switch page {
        case .keys(let key, _): key.neighbors.dominant.name
        case .modes(let modal): ModalScale(home: modal.fifthUp.home, mode: modal.mode).name
        }
    }

    /// How A Fifth Up's cards write the key or mode a fifth up beside
    /// `page`, where that isn't as the page's circle does: "Some of these
    /// cards write it F♯ major: the same notes as G♭ major." beside C♭
    /// major, whose fifth up gets G♭ major's own cards and F♯ major's
    /// chord and circle cards; "These cards write it D♭ Mixolydian: the
    /// same notes as C♯ Mixolydian." beside F♯ Mixolydian. Nil where
    /// every card writes it one way.
    public static func fifthUpSpelling(beside page: TheoryPage) -> String? {
        switch page {
        case .keys(let key, _):
            let up = key.neighbors.dominant
            let circle = Key(up.tonic)
            guard circle != up else { return nil }
            return "Some of these cards write it \(circle.name): the same notes as \(up.name)."
        case .modes(let modal):
            let up = modal.fifthUp
            let written = ModalScale(home: up.home, mode: up.mode)
            guard written.name != up.name else { return nil }
            return "These cards write it \(written.name): the same notes as \(up.name)."
        }
    }

    /// A Fifth Up's key or mode, and where it is from the page: "D major,
    /// the next key clockwise".
    public static func fifthUpSaid(beside page: TheoryPage) -> String {
        let name = fifthUpName(beside: page)
        return switch page {
        case .keys(_, .major): "\(name), the next key clockwise"
        // Clockwise from E minor is B minor: D major is G major's.
        case .keys(let key, .relativeMinor): "\(name), the major key a fifth above \(key.name)"
        case .modes: "\(name), the same mode a fifth up"
        }
    }

    /// The first page clockwise from `page`, in its view, that answers none
    /// of the cards due on `now`'s day, for Due's Choose Another Key; nil
    /// if every page answers one.
    public static func pageAnsweringNone(
        after page: TheoryPage, standings: [String: Leitner.Standing], now: Date
    ) -> TheoryPage? {
        let due = due(standings, now: now)
        let clockwise = sequence(first: page) { $0.fifthUp }.dropFirst().prefix(11)
        return clockwise.first { next in !due.contains(where: next.answers) }
    }

    /// The cards due on `now`'s day that Due holds back beside `page`,
    /// which answers them, until the page turns.
    public static func heldBack(
        beside page: TheoryPage, standings: [String: Leitner.Standing], now: Date
    ) -> [Card] {
        due(standings, now: now).filter(page.answers)
    }

    /// How many cards answered before come due the day after `now`'s,
    /// not due on `now`'s: "6 cards come back tomorrow".
    public static func dueTomorrow(
        standings: [String: Leitner.Standing], now: Date, calendar: Calendar = .current
    ) -> Int {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else { return 0 }
        return Cards.all.count { card in
            guard let standing = standings[card.id] else { return false }
            let isDue = { (day: Date) in
                Leitner.isDue(
                    box: standing.box, reviewed: standing.reviewed, now: day, calendar: calendar)
            }
            return !isDue(now) && isDue(tomorrow)
        }
    }

    /// The cards answered before that are due on `now`'s day.
    private static func due(_ standings: [String: Leitner.Standing], now: Date) -> [Card] {
        Cards.all.filter { card in
            guard let standing = standings[card.id] else { return false }
            return Leitner.isDue(box: standing.box, reviewed: standing.reviewed, now: now)
        }
    }
}
