import AudioEngine
import Foundation
import Journal
import Library
import Observation
import Practice
import Theory

/// Theory and cards (docs/design.md, *Theory and cards*): a key chosen on
/// the circle of fifths, shown on the fretboard, flash cards in Leitner
/// boxes, and lessons. Every note, chord and card plays.
@MainActor
@Observable
final class LearnModel {
    /// The page shows keys, or the modes each key holds: the lessons'
    /// chapters, so a lesson shows its own.
    typealias Showing = TheoryLesson.Chapter

    /// The flash card decks: what is due, the key or mode shown, telling
    /// the modes apart, the fretboard, the notes in each chord, and
    /// intervals.
    enum Deck: CaseIterable, Identifiable {
        case due, shown, modes, fretboard, chordNotes, intervals
        var id: Self { self }
    }

    /// Keys or Modes, and the key or mode it shows.
    private(set) var page = TheoryPage.keys(Key(PitchClass(7)))
    /// The key chosen in Keys, or the parent key of the mode shown.
    var key: Key { page.key }
    var showing: Showing { page.showing }
    /// The mode shown in the Modes view, or the key's own major in Keys.
    var modal: ModalScale { page.modal }
    /// Whether the mode's chords show as sevenths.
    var sevenths = false
    var neckView = NeckChart.View.notes
    /// The backing chord sounding now, for the targets; nil while none plays.
    var chordNow: ModeGuide.BackingChord?
    var deck = Deck.due {
        didSet {
            position = 0
            answerShown = nil
            deckDay = .now
            deckStandings = standings
            drawHearing()
        }
    }
    /// How a Which Mode card shown is heard: drawn for each showing, and
    /// the same until it is answered, so Play the Sound repeats it.
    private var hearing = ModeHearing(home: PitchClass(9), sound: .scale)
    /// The day the deck was chosen, whose order it keeps while open: at
    /// midnight, the card shown is still the one answered.
    private var deckDay = Date.now
    /// Where each card stood as the deck was chosen: an order by what is
    /// due keeps it while open, so answering a card doesn't move the rest
    /// under the next position.
    private var deckStandings: [String: Leitner.Standing] = [:]
    private(set) var position = 0
    /// The card whose answer shows, kept as it was shown: past midnight
    /// another may become due ahead of it, and the answer is to this one.
    private(set) var answerShown: Card?
    /// The person's answered cards, as last read from the journal.
    private var cardStandings = Leitner.Standings.unread
    /// The lesson chosen, on the one path of Keys then Modes.
    private(set) var lessonIndex = 0
    /// The lessons the person marked done, by ID.
    private(set) var lessonsDone: Set<String> = []
    /// The scale path's steps the person passed, by ID.
    private(set) var scalesPassed: Set<String> = []
    private let journal: Journal?
    private let problems: LibraryProblems
    /// Whom the page shows: work for someone else leaves it as it is.
    private var shown = PersonShown()
    /// Whether the page has opened yet, for the person it shows.
    @ObservationIgnored private var hasOpened = false
    @ObservationIgnored private let tone: ReferenceTone
    /// Keys or Modes, as each person last chose it.
    @ObservationIgnored private let viewChoices: TheoryViewChoices

    /// The page for `journal`'s people, keeping each one's choice of Keys
    /// or Modes in `defaults`: the app's settings, or a preview's own.
    init(
        journal: Journal?, problems: LibraryProblems, silent: Bool,
        defaults: UserDefaults = AppSettings.store
    ) {
        self.journal = journal
        self.problems = problems
        tone = ReferenceTone(silent: silent)
        viewChoices = TheoryViewChoices(defaults: defaults)
        drawHearing()
    }

    /// A new home and sound for the next Which Mode card: never the home
    /// just heard, which would give the next answer a head start.
    private func drawHearing() {
        var generator = SystemRandomNumberGenerator()
        hearing = ModeHearing.draw(after: hearing.home, using: &generator)
    }

    /// Reads `person`'s practice again, as the page appears. The page opens
    /// for a person it hasn't shown yet on the view they last chose, after
    /// a relaunch too, or with none chosen, on the path's chapter; coming
    /// back to it keeps Keys or Modes as the person left it.
    func refresh(for person: Person?) {
        let opensAnew = !hasOpened || person?.id != shown.person?.id
        hasOpened = true
        shown.person = person
        position = 0
        answerShown = nil
        cardStandings = .unread
        deckDay = .now
        deckStandings = [:]
        lessonsDone = []
        scalesPassed = []
        openPath()
        if let journal, let person {
            problems.attempt(.notRead("your flash cards and lessons")) { [self] in
                guard shown.shows(person) else { return }
                try load(for: person, from: journal)
                openPath()
            }
        }
        // The view kept for them, not a choice of theirs to keep again.
        let path = lessons[lessonIndex].chapter
        if opensAnew { turn(to: page.showing(viewChoices.opening(for: person?.id, onPath: path))) }
    }

    /// Reads `person`'s card reviews, the lessons done and the scales passed.
    private func load(for person: Person, from journal: Journal) throws {
        try readCardStandings(for: person, from: journal)
        deckStandings = standings
        lessonsDone = try journal.theoryLessonsDone(for: person)
        scalesPassed = Set(
            try journal.scaleProgress(for: person).filter { $0.value.passedAt != nil }.keys)
    }

    /// Reads where each of `person`'s answered cards stands.
    private func readCardStandings(for person: Person, from journal: Journal) throws {
        cardStandings = .read(
            try journal.cardReviews(for: person).mapValues {
                Leitner.Standing(box: $0.box, reviewed: $0.reviewedAt)
            })
    }

    /// Opens the path on its first lesson not done, whose chapter the page
    /// opens on only for a person who never left it on Keys or Modes.
    private func openPath() {
        lessonIndex = lessons.firstIndex { !lessonsDone.contains($0.id) } ?? 0
    }

    // MARK: Key and fretboard

    /// Chooses `key` and plays its chord: in Keys, the key; in Modes, its
    /// family from its own major (G Ionian for G major), as a note on the
    /// Modes circle is a key, and a song's Learn This Key finds the page
    /// on either.
    func choose(_ key: Key) {
        turn(to: page.choosing(key))
        play(chord: key.chords[0])
    }

    /// Shows keys or modes: a mode starts as the key's own major scale,
    /// written as the key is, and a key as the parent of the mode shown.
    /// Every change of view is the person's, by the switch, the View
    /// menu, Show Its Modes or a lesson, so it is kept as where they left
    /// the page.
    func show(_ showing: Showing) {
        guard showing != self.showing else { return }
        turn(to: page.showing(showing))
        if let person = shown.person { viewChoices.keep(showing, for: person.id) }
    }

    /// Turns the page to `next`. A Fifth Up asks about the page's key or
    /// mode, so it starts a new card, and the neck keeps to a view the
    /// page has.
    private func turn(to next: TheoryPage) {
        page = next
        if deck == .shown { position = 0; answerShown = nil }
        if !neckChart.views.contains(neckView) { neckView = .notes }
    }

    /// Shows `mode` on the same home as its rung writes it, the shown mode
    /// as it is, and plays its chord.
    func chooseMode(_ mode: Mode) {
        choose(ModeGuide.ladder(from: modal)[mode.brightness])
    }

    /// Shows `modal`, and plays its home chord.
    func choose(_ modal: ModalScale) {
        turn(to: .modes(modal))
        play(chord: modal.chords()[0].chord)
    }

    /// The key or mode on the neck.
    var neckChart: NeckChart {
        switch showing {
        case .keys: NeckChart(key)
        case .modes: NeckChart(modal)
        }
    }

    /// The notes the neck shows, the targets over the chord sounding now.
    var boardDots: [NeckChart.Dot] { neckChart.dots(neckView, over: chordNow) }

    /// What the neck's marks mean.
    var neckLegend: String? { neckChart.legend(neckView, over: chordNow) }

    // MARK: Lessons

    /// The lessons, one path: the Keys chapter, then the Modes chapter's,
    /// told on the home shown.
    var lessons: [TheoryLesson] { TheoryLesson.keys + TheoryLesson.modes(home: modal.home) }

    /// Chooses the lesson at `index` on the path, and shows its chapter:
    /// the page's switch changes only the view, never the lesson.
    func chooseLesson(_ index: Int) {
        guard lessons.indices.contains(index) else { return }
        lessonIndex = index
        show(lessons[index].chapter)
    }

    /// Whether `lesson` is done, next, or neither.
    func status(of lesson: TheoryLesson) -> TheoryLesson.Status {
        TheoryLesson.status(of: lesson, done: lessonsDone)
    }

    /// Over the Modes lessons: what they build on that is still to do.
    var modesAdvice: String? {
        TheoryLesson.modesAdvice(done: lessonsDone, passedScales: scalesPassed)
    }

    /// Marks `lesson` done for the person.
    func markDone(_ lesson: TheoryLesson) {
        guard let journal, let person = shown.person else { return }
        let date = Date.now
        let lessonID = lesson.id
        problems.attempt(.notSaved("whether you finished the lesson", of: lessonID)) { [self] in
            try journal.markTheoryLessonDone(lesson.id, for: person, at: date)
            if shown.shows(person) { lessonsDone.insert(lesson.id) }
        }
    }

    /// Marks `lesson` not done again.
    func markNotDone(_ lesson: TheoryLesson) {
        guard let journal, let person = shown.person else { return }
        let lessonID = lesson.id
        problems.attempt(.notSaved("whether you finished the lesson", of: lessonID)) { [self] in
            try journal.markTheoryLessonNotDone(lesson.id, for: person)
            if shown.shows(person) { lessonsDone.remove(lesson.id) }
        }
    }

    /// Shows the mode a lesson's button plays, on the Modes page, without
    /// its chord: the button's own sound starts.
    func showMode(_ scale: ModalScale) {
        show(.modes)
        turn(to: .modes(scale))
    }

    // MARK: Sound

    func play(note: FretNote) {
        tone.pluck(hertz: Self.hertz(Fretboard.midi(string: note.string, fret: note.fret)))
    }

    func play(chord: Chord) {
        tone.strum(hertz: Self.triad(chord).map(Self.hertz))
    }

    /// I, IV, V, I: away from home and back.
    func playCadence() {
        let chords = key.cadence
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
        case .overDrone(let notes):
            tone.play(ScaleDemo.samples(scales: [notes], tempoBPM: 100, sampleRate: tone.rate))
        case .progression(let chords): playChords(chords)
        case .chordsOverDrone(let home, let chords):
            let loop = chords.map {
                ChordLoop.Chord(tonesMIDI: $0.tonesMIDI, bassMIDI: home, bars: $0.bars)
            }
            tone.play(
                ChordLoop.samples(
                    chords: loop, tempoBPM: 100, sampleRate: tone.rate, droneMIDI: home))
        case nil: break
        }
    }

    private func playChords(_ chords: [[Int]]) {
        Task { [tone] in
            for chord in chords {
                tone.strum(hertz: chord.map(Self.hertz))
                try? await Task.sleep(for: .milliseconds(1_200))
            }
        }
    }

    /// Plucks `notes`, MIDI note numbers, one after another.
    func playMelody(_ notes: [Int]) {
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
}

// MARK: Cards

extension LearnModel {
    /// The cards of the chosen deck.
    var cards: [Card] {
        switch deck {
        // In the day's order, so no answer follows from the one before,
        // the missed first. A card answered leaves, and the rest keep
        // their places, so the same position is the next card.
        case .due:
            Leitner.studyOrder(
                Cards.inDailyOrder(dueCards, on: deckDay), standings: standings, now: .now)
        // A fifth up, so the answer is never the one on the page, and
        // none the page answers.
        case .shown:
            switch showing {
            case .keys: Cards.about(key.neighbors.dominant, besides: key)
            case .modes: Cards.about(modal.fifthUp)
            }
        // Mixed: each Which Mode card is on A, so in a fixed order the
        // order would give the answer before the ear did.
        case .modes:
            Cards.inDailyOrder(Cards.modes, on: deckDay)
        // Due first, the missed first, then new from the low E string.
        case .fretboard:
            Leitner.studyOrder(
                Cards.fretboardInDailyOrder(on: deckDay), standings: deckStandings, now: deckDay)
        // Due first, the missed first, then new from the open chords.
        case .chordNotes:
            Leitner.studyOrder(
                Cards.chordNotesInDailyOrder(on: deckDay), standings: deckStandings, now: deckDay)
        case .intervals:
            Cards.inDailyOrder(
                Cards.all.filter { [.intervalsByEar, .intervalSizes].contains($0.deck) },
                on: deckDay)
        }
    }

    /// What the deck is called: the shown deck asks about the key or mode a
    /// fifth up from the page's.
    func title(of deck: Deck) -> String {
        switch deck {
        case .due: "Due"
        case .shown: fifthUpName
        case .modes: "Which Mode"
        case .fretboard: "Fretboard"
        case .chordNotes: "Chord Notes"
        case .intervals: "Intervals"
        }
    }

    var currentCard: Card? {
        let cards = cards
        return cards.isEmpty ? nil : Cards.heard(cards[position % cards.count], as: hearing)
    }

    func box(of card: Card) -> Int { standings[card.id]?.box ?? 1 }

    /// The cards answered before that are due today.
    private var dueCards: [Card] {
        Cards.all.filter { card in
            guard let standing = standings[card.id] else { return false }
            return Leitner.isDue(box: standing.box, reviewed: standing.reviewed, now: .now)
        }
    }

    /// Where each card answered stands now, as far as known.
    private var standings: [String: Leitner.Standing] { cardStandings.known }

    /// Whether `card` has never been answered.
    func isNew(_ card: Card) -> Bool { standings[card.id] == nil }

    /// Whether a card's answer shows.
    var isShowingAnswer: Bool { answerShown != nil }

    /// The key or mode a fifth up from the page's, which A Fifth Up asks
    /// about: "D major" beside G major, "D Mixolydian" beside G Mixolydian.
    var fifthUpName: String {
        switch showing {
        case .keys: key.neighbors.dominant.name
        case .modes: modal.fifthUp.name
        }
    }

    /// The deck the empty Due deck offers: the Fretboard, where a
    /// beginner starts, to someone who has answered no card, else the
    /// cards a fifth up.
    var newCardsDeck: Deck { standings.isEmpty ? .fretboard : .shown }

    /// The button opening `newCardsDeck`.
    var newCardsTitle: String { standings.isEmpty ? "Start Fretboard Cards" : "Learn New Cards" }

    /// Whether the card shown asks what the circle of fifths shows: a key
    /// a fifth from another, or a relative minor, inside its major.
    var circleAnswersTheCard: Bool {
        guard !isShowingAnswer, let card = currentCard else { return false }
        return [.circle, .relativeMinors].contains(card.deck)
    }

    /// Where on the neck the Fretboard card shown asks about, which the
    /// neck then shows alone; nil for another card.
    var cardPlace: FretNote? { (answerShown ?? currentCard).flatMap(Cards.place(of:)) }

    func showAnswer() { answerShown = currentCard }

    /// Records the answer to the card whose answer shows, moves it between
    /// boxes, and turns to the next. With the person's cards unread, it
    /// reads them first; if they still can't be read the answer is
    /// refused, said with Try Again, and its card stays to answer again.
    func answer(knewIt: Bool) {
        guard let card = answerShown else { return }
        if let journal, let person = shown.person {
            if case .unread = cardStandings {
                problems.attempt(.notRead("your flash cards")) { [self] in
                    guard shown.shows(person) else { return }
                    try readCardStandings(for: person, from: journal)
                }
            }
            let date = Date.now
            guard
                let box = cardStandings.box(afterAnswering: card.id, wasRight: knewIt, now: date)
            else { return }
            problems.attempt(.notSaved("the flash card's review")) {
                try journal.review(card: card.id, wasRight: knewIt, box: box, for: person, at: date)
            }
            problems.attempt(.notRead("your flash cards")) { [self] in
                guard shown.shows(person) else { return }
                // Unread until read again: the card answered stands
                // elsewhere now.
                cardStandings = .unread
                try readCardStandings(for: person, from: journal)
            }
        }
        answerShown = nil
        drawHearing()
        // A card just reviewed leaves the Due deck, so the same position is
        // already the next card there.
        if deck != .due { position += 1 }
    }
}

extension LearnModel {
    /// The scale Space plays and stops the sound of: the mode shown, in
    /// the Modes view; none in Keys, whose scale stops by its own button.
    var spaceScale: Hearable? { showing == .modes ? Hearable(modal) : nil }
}

extension LearnModel {
    /// A model with no journal and no sound, for previews.
    static func preview() -> LearnModel {
        LearnModel(journal: nil, problems: LibraryProblems(), silent: true, defaults: .previews)
    }
}
