import AudioEngine
import Foundation
import Journal
import Observation
import Practice
import Theory

/// Theory and cards (docs/design.md, *Theory and cards*): a key chosen on
/// the circle of fifths, shown on the fretboard, flash cards in Leitner
/// boxes, and lessons. Every note, chord and card plays.
@MainActor
@Observable
final class LearnModel {
    /// What the fretboard shows on each note of the key.
    enum NeckView: String, CaseIterable, Identifiable {
        case notes = "Notes"
        case degrees = "Degrees"
        case chordTones = "Home Chord"
        var id: Self { self }
    }

    /// The page shows keys, or the modes each key holds.
    enum Showing: String, CaseIterable, Identifiable {
        case keys = "Keys"
        case modes = "Modes"
        var id: Self { self }
    }

    /// The scale on the neck, from the key or the mode shown.
    struct NeckScale {
        let home: PitchClass
        let pitches: [PitchClass]
        let names: [String]
        let degrees: [String]
        /// A mode's notes changed from major or minor on its home.
        let changed: Set<PitchClass>
    }

    enum Deck: String, CaseIterable, Identifiable {
        case due = "Due"
        case key = "This Key"
        case fretboard = "Fretboard"
        var id: Self { self }
    }

    /// One lesson: a title and its text, pointing at the circle or the neck.
    struct Lesson: Identifiable {
        let title: String
        let text: String
        var id: String { title }
    }

    /// The lessons, in order, from the approved design.
    static let lessons = [
        Lesson(
            title: "Notes and half steps",
            text:
                "Each fret is a half step. Name every note on the low E string up to fret 12, then check yourself with the Fretboard cards."
        ),
        Lesson(
            title: "Intervals by sound and fret",
            text:
                "A perfect fifth is 7 frets; a major third is 4. Play them from the cards and say what you hear."
        ),
        Lesson(
            title: "Each step clockwise adds a sharp",
            text:
                "Count five letter names starting on C (C D E F G) to reach G: G major is C major with F raised to F♯. Choose C, G, D and A on the circle and watch each new sharp appear on the neck below. After F♯'s six sharps the circle carries on in flats: D♭ major has five flats, the same notes as C♯ major's seven sharps."
        ),
        Lesson(
            title: "Flat keys go the other way",
            text: "Counter-clockwise from C, each step adds a flat: F has B♭, B♭ adds E♭."),
        Lesson(
            title: "Chords that live in a key",
            text:
                "The chord row shows the seven chords of the key you choose. Play I, IV, V, I to hear home, away and home again."
        ),
        Lesson(
            title: "Find any key on the neck",
            text: "Show Degrees on the fretboard to see where 1 sits in every position, in any key."
        ),
    ]

    var key = Key(PitchClass(7))
    private(set) var showing = Showing.keys
    /// The mode shown in the Modes view.
    private(set) var modal = ModalScale(home: PitchClass(7), mode: .ionian)
    /// Whether the mode's chords show as sevenths.
    var sevenths = false
    var neckView = NeckView.notes
    var deck = Deck.due {
        didSet { position = 0; isShowingAnswer = false }
    }
    private(set) var position = 0
    private(set) var isShowingAnswer = false
    private(set) var reviews: [String: CardReview] = [:]
    var lesson = 2
    private let journal: Journal?
    private var person: Person?
    @ObservationIgnored private let tone: ReferenceTone

    init(journal: Journal?, silent: Bool) {
        self.journal = journal
        tone = ReferenceTone(silent: silent)
    }

    func refresh(for person: Person?) {
        self.person = person
        reviews = person.flatMap { try? journal?.cardReviews(for: $0) } ?? [:]
        position = 0
        isShowingAnswer = false
    }

    // MARK: Key and fretboard

    func choose(_ key: Key) {
        self.key = key
        if deck == .key { position = 0; isShowingAnswer = false }
        play(chord: key.chords[0])
    }

    /// Shows keys or modes: a mode starts as the key's own major scale,
    /// and a key as the parent of the mode shown.
    func show(_ showing: Showing) {
        guard showing != self.showing else { return }
        self.showing = showing
        switch showing {
        case .keys: key = modal.parent
        case .modes: modal = ModalScale(home: key.tonic, mode: .ionian)
        }
    }

    /// Makes `home` home, keeping the mode, and plays its chord.
    func chooseHome(_ home: PitchClass) {
        choose(ModalScale(home: home, mode: modal.mode))
    }

    /// Shows `mode` on the same home, and plays its chord.
    func chooseMode(_ mode: Mode) {
        choose(ModalScale(home: modal.home, mode: mode))
    }

    /// Shows `modal`, and plays its home chord.
    func choose(_ modal: ModalScale) {
        self.modal = modal
        play(chord: modal.chords()[0].chord)
    }

    /// The scale on the neck: the key's major, or the mode.
    var neckScale: NeckScale {
        switch showing {
        case .keys:
            NeckScale(
                home: key.tonic, pitches: Scale(key: key.tonic, type: .major).pitchClasses,
                names: key.spelledScale, degrees: (1...7).map(String.init), changed: [])
        case .modes:
            NeckScale(
                home: modal.home, pitches: modal.pitches, names: modal.notes,
                degrees: modal.degrees,
                changed: Set(modal.changes.compactMap { PitchClass(name: $0.note) }))
        }
    }

    /// The scale's notes on frets 0 to 12, home marked; for the home chord,
    /// its notes and a mode's changed notes.
    var boardNotes: [FretNote] {
        let scale = neckScale
        let homeChord = Set([0, 2, 4].map { scale.pitches[$0] })
        return (1...6).flatMap { string in
            (0...12).compactMap { fret -> FretNote? in
                let pitch = Fretboard.pitch(string: string, fret: fret)
                guard scale.pitches.contains(pitch),
                    neckView != .chordTones || homeChord.contains(pitch)
                        || scale.changed.contains(pitch)
                else { return nil }
                return FretNote(
                    string: string, fret: fret, finger: nil, isRoot: pitch == scale.home)
            }
        }
    }

    /// Each note's label: its name, its degree, or its place in the home chord.
    var boardLabels: [String: String] {
        let scale = neckScale
        return Dictionary(
            uniqueKeysWithValues: boardNotes.map { note in
                let pitch = Fretboard.pitch(string: note.string, fret: note.fret)
                let degree = scale.pitches.firstIndex(of: pitch) ?? 0
                let label =
                    switch neckView {
                    case .notes: scale.names[degree]
                    case .degrees: scale.degrees[degree]
                    case .chordTones:
                        [
                            "R", scale.names[1], "3", scale.names[3], "5", scale.names[5],
                            scale.names[6],
                        ][degree]
                    }
                return ("\(note.string)-\(note.fret)", label)
            })
    }

    /// The notes drawn as a diamond: a mode's changed notes, by "string-fret".
    var boardMarked: Set<String> {
        let changed = neckScale.changed
        return Set(
            boardNotes.filter {
                changed.contains(Fretboard.pitch(string: $0.string, fret: $0.fret))
            }
            .map { "\($0.string)-\($0.fret)" })
    }

    // MARK: Sound

    func play(note: FretNote) {
        tone.pluck(hertz: Self.hertz(Fretboard.midi(string: note.string, fret: note.fret)))
    }

    func play(chord: Chord) {
        tone.strum(hertz: Self.triad(chord).map(Self.hertz))
    }

    func playScale() {
        let tonic = 48 + key.tonic.value
        playMelody((ScaleType.major.intervals + [12]).map { tonic + $0 })
    }

    /// I, IV, V, I: away from home and back.
    func playCadence() {
        let chords = [0, 3, 4, 0].map { key.chords[$0] }
        Task { [tone] in
            for chord in chords {
                tone.strum(hertz: Self.triad(chord).map(Self.hertz))
                try? await Task.sleep(for: .milliseconds(800))
            }
        }
    }

    func playCard() {
        switch currentCard?.sound {
        case .melody(let notes): playMelody(notes)
        case .chord(let notes): tone.strum(hertz: notes.map(Self.hertz))
        case nil: break
        }
    }

    private func playMelody(_ notes: [Int]) {
        Task { [tone] in
            for note in notes {
                tone.pluck(hertz: Self.hertz(note))
                try? await Task.sleep(for: .milliseconds(380))
            }
        }
    }

    private static func hertz(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }

    private static func triad(_ chord: Chord) -> [Int] {
        chord.intervalsFromRoot.map { 48 + chord.root.value + $0 }
    }

    // MARK: Cards

    /// The cards of the chosen deck, due ones first.
    var cards: [Card] {
        switch deck {
        case .due:
            Cards.all.filter { card in
                let review = reviews[card.id]
                return review != nil
                    && Leitner.isDue(box: review?.box ?? 1, reviewed: review?.reviewedAt, now: .now)
            }
        case .key:
            Cards.all.filter { $0.prompt.contains(key.name) || $0.answer == key.name }
        case .fretboard:
            Cards.all.filter { $0.deck == .fretboard }
        }
    }

    var currentCard: Card? {
        let cards = cards
        return cards.isEmpty ? nil : cards[position % cards.count]
    }

    func box(of card: Card) -> Int { reviews[card.id]?.box ?? 1 }

    func showAnswer() { isShowingAnswer = true }

    /// Records the answer, moves the card between boxes, and turns to the next.
    func answer(knewIt: Bool) {
        guard let card = currentCard, isShowingAnswer else { return }
        if let journal, let person {
            let box = Leitner.box(after: box(of: card), wasRight: knewIt)
            try? journal.review(card: card.id, wasRight: knewIt, box: box, for: person, at: .now)
            reviews = (try? journal.cardReviews(for: person)) ?? reviews
        }
        isShowingAnswer = false
        // A card just reviewed leaves the Due deck, so the same position is
        // already the next card there.
        if deck != .due { position += 1 }
    }
}
