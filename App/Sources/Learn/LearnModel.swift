import AppKit
import Audio
import AudioEngine
import Foundation
import Journal
import Library
import Observation
import Practice
import Theory
import Tuner

/// Theory and cards (docs/design.md, *Theory and cards*): a key chosen on
/// the circle of fifths, shown on the fretboard, flash cards in Leitner
/// boxes, and lessons. Every note, chord and card plays.
@MainActor
@Observable
final class LearnModel {
    /// The page shows keys, or the modes each key holds: the lessons'
    /// chapters, so a lesson shows its own.
    typealias Showing = TheoryLesson.Chapter

    /// The page as it first opens: G major, in Keys.
    private static let firstPage = TheoryPage.keys(Key(PitchClass(7)))

    /// Keys or Modes, and the key or mode it shows.
    private(set) var page = firstPage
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
    /// The flash card on the table: its deck, and its question or answer.
    private(set) var deal: CardDeal
    /// The deck chosen: choosing one, even the same again, deals it anew,
    /// and plays its card if heard once the choice settles.
    var deck: CardDeck {
        get { deal.deck }
        set {
            dealAnew(newValue, on: .now, hearing: nextHearing())
            playOnceTheDeckSettles()
        }
    }
    /// The wait for the deck chosen to settle before its card plays.
    @ObservationIgnored private var deckSettling: Task<Void, Never>?
    /// How long a deck stays chosen before its card plays: the arrow keys
    /// step through the decks faster, and a card heard on the way past
    /// would play.
    private static let deckSettles = Duration.milliseconds(300)
    /// The person's answered cards, as last read from the journal: none
    /// until a person's are read.
    private var cardStandings = Leitner.Standings.read([:])
    /// How many times the person turned the card or answered it, by its
    /// buttons, its keys or the Cards menu: the card moves VoiceOver to
    /// what each brings. A deal of the page's own is not counted.
    private(set) var cardMoves = 0
    /// The lesson chosen, on the one path of Keys then Modes.
    private(set) var lessonIndex = 0
    /// How many times the songs' likely keys were asked for again, by Try
    /// Again after a read that failed: the page reads them on each.
    private(set) var keysAskedFor = 0
    /// The lessons the person marked done, by ID.
    private(set) var lessonsDone: Set<String> = []
    /// The scale path's steps the person passed, by ID.
    private(set) var scalesPassed: Set<String> = []
    private let journal: Journal
    private let problems: PersonProblems
    /// Whose it is, for good: nil while nobody practices.
    let person: Person?
    /// Whether the page has opened yet.
    @ObservationIgnored private var hasOpened = false
    @ObservationIgnored private let tone: ReferenceTone
    /// The card's or the key's sound playing in turn: one at a time.
    @ObservationIgnored private let sounds = SoundSequence()
    /// The person's preferences: Keys or Modes as they last chose it, and
    /// their pitch of A, read as each note sounds.
    @ObservationIgnored private let preferences: PreferencesModel

    /// The page for `person`, on `journal`, keeping their choice of Keys
    /// or Modes with their `preferences`, and sounding at their pitch of A.
    init(
        for person: Person?, journal: Journal, problems: PersonProblems, silent: Bool,
        preferences: PreferencesModel
    ) {
        self.preferences = preferences
        self.person = person
        self.journal = journal
        self.problems = problems
        tone = ReferenceTone(silent: silent)
        var generator = SystemRandomNumberGenerator()
        deal = .deal(
            .due, beside: Self.firstPage, standings: .read([:]), on: .now,
            hearing: ModeHearing.draw(after: PitchClass(9), using: &generator))
    }

    /// Each of `songs`' likely key, by its identity
    /// (``Journal/likelyKeys(of:problems:readAgain:)``). Try Again after a
    /// read that failed asks for them again (``keysAskedFor``).
    func likelyKeys(of songs: [Song]) async -> [Song.ID: ModalScale] {
        await journal.likelyKeys(of: songs, problems: problems) { [weak self] in
            self?.keysAskedFor += 1
        }
    }

    /// A new home and sound for the next Which Mode card: never the home
    /// just heard, which would give the next answer a head start.
    private func nextHearing() -> ModeHearing {
        var generator = SystemRandomNumberGenerator()
        return ModeHearing.draw(after: deal.hearing.home, using: &generator)
    }

    /// Deals `deck` anew on `day`, its Which Mode cards heard as `hearing`.
    private func dealAnew(_ deck: CardDeck, on day: Date, hearing: ModeHearing) {
        deal = .deal(deck, beside: page, standings: cardStandings, on: day, hearing: hearing)
    }

    /// Reads the person's practice again, as the page appears. The page
    /// opens first on the view they last chose, after a relaunch too, or
    /// with none chosen, on the path's chapter; coming back to it keeps
    /// Keys or Modes as the person left it, and the card asked, its
    /// question or its answer, while it is still in the deck
    /// (``CardDeal/cardsRead(as:beside:now:calendar:)``).
    func refresh() {
        let opensAnew = !hasOpened
        hasOpened = true
        if opensAnew {
            // None to read without a journal or a person: none answered.
            cardStandings = person != nil ? .unread : .read([:])
            dealAnew(deck, on: .now, hearing: deal.hearing)
        }
        openPath()
        if let person {
            problems.attempt(.notRead("your flash cards and lessons")) { [self] in
                try load(for: person, from: journal)
                openPath()
            }
        } else {
            showCardStandings([:])
        }
        // The view kept for them, not a choice of theirs to keep again.
        let path = lessons[lessonIndex].chapter
        if opensAnew { turn(to: page.showing(preferences.theoryView ?? path)) }
    }

    /// Reads `person`'s card reviews, the lessons done and the scales
    /// passed, and shows them once all are read: a read that fails
    /// halfway shows none of it, never cards beside lessons unread.
    private func load(for person: Person, from journal: Journal) throws {
        let standings = try Self.cardStandings(of: person, in: journal)
        let lessons = try journal.theoryLessonsDone(for: person)
        let scales = Set(
            try journal.scaleProgress(for: person).filter { $0.value.passedAt != nil }.keys)
        showCardStandings(standings)
        lessonsDone = lessons
        scalesPassed = scales
    }

    /// Reads where each of `person`'s answered cards stands, and shows it.
    private func readCardStandings(for person: Person, from journal: Journal) throws {
        showCardStandings(try Self.cardStandings(of: person, in: journal))
    }

    /// Where each of `person`'s answered cards stands in `journal`.
    private static func cardStandings(
        of person: Person, in journal: Journal
    ) throws -> [String: Leitner.Standing] {
        try journal.cardStandings(for: person, answeredSince: Leitner.lookBack(from: .now))
            .mapValues { Leitner.Standing(box: $0.box, reviewed: $0.lastAnsweredAt) }
    }

    /// The person's cards read as `standings`: the card that couldn't be
    /// asked while they were unread is asked.
    private func showCardStandings(_ standings: [String: Leitner.Standing]) {
        cardStandings = .read(standings)
        deal = deal.cardsRead(as: cardStandings, beside: page, now: .now)
    }

    /// The card's Try Again: reads the person's cards again, after they
    /// couldn't be.
    func readCardsAgain() {
        guard let person else { return }
        problems.attempt(.notRead("your flash cards")) { [self] in
            try readCardStandings(for: person, from: journal)
        }
    }

    /// Opens the path on its first lesson not done, whose chapter the page
    /// opens on only for a person who never left it on Keys or Modes.
    private func openPath() {
        lessonIndex = lessons.firstIndex { !lessonsDone.contains($0.id) } ?? 0
    }

    // MARK: Key and fretboard

    /// Chooses `key`'s place on the circle's `ring`, its major or its
    /// relative minor, and plays that home chord: in Keys, the key; in
    /// Modes, its family from that major or minor (G Ionian for G major),
    /// as a note on the Modes circle is a key.
    func choose(_ key: Key, on ring: Key.Ring = .major) {
        turn(to: page.choosing(key, on: ring))
        play(chord: key.scale(on: ring).chords()[0].chord)
    }

    /// Chooses a song's key, as its Learn This Key does, in the view the
    /// page is on (``TheoryPage/choosing(_:)``): A minor for a song in A
    /// minor, never the C major of its notes. Plays the home chord shown.
    func choose(songKey: ModalScale) {
        let chosen = page.choosing(songKey)
        turn(to: chosen)
        play(chord: chosen.modal.chords()[0].chord)
    }

    /// The circle's ring chosen in Keys: the major key, or its relative
    /// minor. Modes chooses none, so it says major.
    var ring: Key.Ring {
        if case .keys(_, let ring) = page { ring } else { .major }
    }

    /// Shows keys or modes: a mode starts as the key's own major scale,
    /// written as the key is, and a key as the parent of the mode shown.
    /// Every change of view is the person's, by the switch, the View
    /// menu, Show Its Modes or a lesson, so it is kept as where they left
    /// the page.
    func showView(_ showing: Showing) {
        guard showing != self.showing else { return }
        turn(to: page.showing(showing))
        if person != nil { preferences.set(\.theoryView, to: showing) }
    }

    /// Turns the page to `next`. A Fifth Up asks about the page's key or
    /// mode, so it starts a new card, and the neck keeps to a view the
    /// page has.
    private func turn(to next: TheoryPage) {
        page = next
        deal = deal.turningThePage(to: next, standings: cardStandings, now: .now)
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
        case .keys: NeckChart(key, on: ring)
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
        showView(lessons[index].chapter)
    }

    /// How many times Show Lesson opened a lesson, for the page to scroll
    /// to it and move focus there each time, the same lesson again too.
    private(set) var lessonsShown = 0

    /// Show Lesson: chooses the lesson at `index` and lands the page on it.
    func showLesson(_ index: Int) {
        chooseLesson(index)
        lessonsShown += 1
    }

    /// The lesson the page names as next on the view shown, and where it
    /// is on the path.
    var nextLesson: (index: Int, lesson: TheoryLesson)? {
        guard
            let next = TheoryLesson.next(showing: showing, done: lessonsDone, home: modal.home),
            let index = lessons.firstIndex(where: { $0.id == next.id })
        else { return nil }
        return (index, lessons[index])
    }

    /// Whether `lesson` is done, next, or neither.
    func status(of lesson: TheoryLesson) -> TheoryLesson.Status {
        TheoryLesson.status(of: lesson, done: lessonsDone)
    }

    /// Over the Modes lessons: what they build on that is still to do.
    var modesAdvice: String? {
        TheoryLesson.modesAdvice(done: lessonsDone, passedScales: scalesPassed)
    }

    /// Over the deck's card: the lesson its cards ask about advised first,
    /// while it's still to do.
    var deckAdvice: String? { deck.advice(done: lessonsDone) }

    /// Marks `lesson` done for the person.
    func markDone(_ lesson: TheoryLesson) {
        guard let person else { return }
        let date = Date.now
        let lessonID = lesson.id
        problems.attempt(.notSaved("whether you finished the lesson", of: lessonID)) { [self] in
            try journal.markTheoryLessonDone(lesson.id, for: person, at: date)
            lessonsDone.insert(lesson.id)
        }
    }

    /// Marks `lesson` not done again.
    func markNotDone(_ lesson: TheoryLesson) {
        guard let person else { return }
        let lessonID = lesson.id
        problems.attempt(.notSaved("whether you finished the lesson", of: lessonID)) { [self] in
            try journal.markTheoryLessonNotDone(lesson.id, for: person)
            lessonsDone.remove(lesson.id)
        }
    }

    /// Shows the mode a lesson's button plays, on the Modes page, without
    /// its chord: the button's own sound starts.
    func showMode(_ scale: ModalScale) {
        showView(.modes)
        turn(to: .modes(scale))
    }
}

// MARK: Sound

extension LearnModel {
    func play(note: FretNote) {
        sounds.stop()
        tone.pluck(
            Fretboard.midi(string: note.string, fret: note.fret), at: preferences.pitchOfA)
    }

    func play(chord: Chord) {
        sounds.stop()
        tone.strum(Self.triad(chord), at: preferences.pitchOfA)
    }

    /// The chosen key's home, away and home again: a major's I, IV, V, I,
    /// a minor's i, iv, V7, i (``ModalScale/cadence``).
    var cadence: [ModeChord] { modal.cadence }

    /// The cadence played: away from home and back.
    func playCadence() { play(chords: cadence) }

    /// `chords` strummed one after another, as the chord row shows them.
    func play(chords: [ModeChord]) {
        let pitchOfA = preferences.pitchOfA
        let strum: @MainActor (Chord) -> Void = { [tone] chord in
            tone.strum(Self.triad(chord), at: pitchOfA)
        }
        sounds.play(
            SoundSequence.Step.each(of: chords.map(\.chord), apart: .milliseconds(800), strum))
    }

    /// Plays the card's sound, after stopping whatever plays: a drone
    /// left from the card before would run on under a melody.
    func playCard() {
        stopSounds()
        let pitchOfA = preferences.pitchOfA
        switch deal.face.card?.sound {
        case .melody(let notes): playMelody(notes)
        case .chord(let notes): tone.strum(notes, at: pitchOfA)
        case .overDrone(let notes):
            tone.play(
                ScaleDemo.samples(
                    scales: [notes], tempoBPM: 100, sampleRate: tone.rate, pitchOfA: pitchOfA))
        case .notesThenChord(let notes):
            sounds.play(
                SoundSequence.Step.each(of: notes, apart: .milliseconds(500)) { [tone] note in
                    tone.pluck(note, at: pitchOfA)
                } + [
                    SoundSequence.Step(after: .milliseconds(700)) { [tone] in
                        tone.strum(notes, at: pitchOfA)
                    }
                ])
        case .progression(let chords):
            sounds.play(
                SoundSequence.Step.each(of: chords, apart: .milliseconds(1_200)) { [tone] chord in
                    tone.strum(chord, at: pitchOfA)
                })
        case .chordsOverDrone(let home, let chords):
            let loop = chords.map {
                ChordLoop.Chord(tonesMIDI: $0.tonesMIDI, bassMIDI: home, bars: $0.bars)
            }
            tone.play(
                ChordLoop.samples(
                    chords: loop, tempoBPM: 100, sampleRate: tone.rate, pitchOfA: pitchOfA,
                    droneMIDI: home))
        case nil: break
        }
    }

    /// Plucks `notes`, MIDI note numbers, one after another, at the
    /// person's pitch of A.
    func playMelody(_ notes: [Int]) {
        let pitchOfA = preferences.pitchOfA
        sounds.play(
            SoundSequence.Step.each(of: notes, apart: .milliseconds(380)) { [tone] note in
                tone.pluck(note, at: pitchOfA)
            })
    }

    /// Plays `scales`, MIDI from home to its octave, one after another,
    /// each up and down over a drone on its own home, at the person's
    /// pitch of A: the same notes heard over two homes.
    func playOverDrones(_ scales: [[Int]]) {
        sounds.stop()
        let pitchOfA = preferences.pitchOfA
        tone.play(
            scales.flatMap {
                ScaleDemo.samples(
                    scales: [$0], tempoBPM: 100, sampleRate: tone.rate, pitchOfA: pitchOfA)
            })
    }

    /// Ends the sound playing, in turn or at once, a drone too: the page
    /// left, or its card answered.
    func stopSounds() {
        sounds.stop()
        tone.stop()
    }

    private static func triad(_ chord: Chord) -> [Int] {
        chord.intervalsFromRoot.map { 48 + chord.root.value + $0 }
    }
}

// MARK: Cards

extension LearnModel {
    /// What the deck is called: A Fifth Up's names the key or mode a fifth
    /// up from the page's.
    func title(of deck: CardDeck) -> String {
        switch deck {
        case .due: "Due"
        case .fifthUp: CardDeck.fifthUpName(beside: page)
        case .modes: "Which Mode"
        case .fretboard: "Fretboard"
        case .chordNotes: "Chord Notes"
        case .intervals: "Intervals"
        }
    }

    func box(of card: Card) -> Int { standings[card.id]?.box ?? 1 }

    /// How much of the deck chosen is learned: "Fretboard: 14 of 48
    /// learned"; nil for Due, and while the person's cards are unread.
    var deckLearned: String? {
        guard case .read = cardStandings,
            let learned = deck.learned(beside: page, standings: standings)
        else { return nil }
        return "\(title(of: deck)): \(learned.count) of \(learned.of) learned"
    }

    /// Where each card answered stands now, as far as known.
    private var standings: [String: Leitner.Standing] { cardStandings.known }

    /// Whether `card` has never been answered.
    func isNew(_ card: Card) -> Bool { standings[card.id] == nil }

    /// Whether a card's answer shows.
    var isShowingAnswer: Bool {
        if case .answer = deal.face { true } else { false }
    }

    /// The key or mode a fifth up from the page's, which A Fifth Up asks
    /// about, and where it is from the page: "D major, the next key
    /// clockwise" (``CardDeck/fifthUpSaid(beside:)``).
    var fifthUpSaid: String { CardDeck.fifthUpSaid(beside: page) }

    /// How A Fifth Up's cards write its key or mode, while it is the deck
    /// chosen and they write it otherwise than the page's circle
    /// (``CardDeck/fifthUpSpelling(beside:)``).
    var fifthUpSpelling: String? {
        deck == .fifthUp ? CardDeck.fifthUpSpelling(beside: page) : nil
    }

    /// The deck the empty Due deck offers: the Fretboard, where a
    /// beginner starts, to someone who has answered no card, else the
    /// cards a fifth up.
    var newCardsDeck: CardDeck { standings.isEmpty ? .fretboard : .fifthUp }

    /// The button opening `newCardsDeck`.
    var newCardsTitle: String { standings.isEmpty ? "Start Fretboard Cards" : "Learn New Cards" }

    /// Choose Another Key, or Mode, while due cards wait for the page to
    /// turn and another page answers none of them; nil while none wait.
    var anotherPageTitle: String? {
        guard dueHeldBack > 0, anotherPage != nil else { return nil }
        return showing == .keys ? "Choose Another Key" : "Choose Another Mode"
    }

    /// The empty Due deck's default button: another page while cards
    /// wait for one, else new cards.
    var dueWayOnTitle: String { anotherPageTitle ?? newCardsTitle }

    /// Presses the empty Due deck's default button.
    func takeDueWayOn() {
        if anotherPageTitle != nil { chooseAnotherPage() } else { deck = newCardsDeck }
    }

    /// Turns to the first page clockwise that answers none of the cards
    /// due, so Due can ask them, and plays its home chord.
    func chooseAnotherPage() {
        switch anotherPage {
        case .keys(let key, let ring): choose(key, on: ring)
        case .modes(let modal): choose(modal)
        case nil: break
        }
    }

    /// The first page clockwise that answers none of the cards due.
    private var anotherPage: TheoryPage? {
        CardDeck.pageAnsweringNone(after: page, standings: standings, now: .now)
    }

    /// How many cards due now Due holds back beside the page, which
    /// answers them.
    var dueHeldBack: Int {
        CardDeck.heldBack(beside: page, standings: standings, now: .now).count
    }

    /// How many answered cards come back tomorrow, not due today.
    var dueTomorrow: Int { CardDeck.dueTomorrow(standings: standings, now: .now) }

    /// The page's key or mode as its heading names it: "E minor", "G
    /// Mixolydian".
    var pageName: String { showing == .keys ? modal.everydayName : modal.name }

    /// Whether the card shown asks what the circle of fifths shows: a key
    /// a fifth from another, or a relative minor, inside its major.
    var circleAnswersTheCard: Bool {
        guard case .question(let card) = deal.face else { return false }
        return [.circle, .relativeMinors].contains(card.deck)
    }

    /// Where on the neck the Fretboard card shown asks about, which the
    /// neck then shows alone; nil for another card.
    var cardPlace: FretNote? { deal.face.card.flatMap(Cards.place(of:)) }

    /// Go Again: the deck asked through dealt again in a new order, the
    /// cards this pass said Not Yet to first.
    func dealAgain() {
        deal = deal.dealtAgain(
            beside: page, standings: cardStandings, now: .now, hearing: nextHearing())
        cardMoves += 1
        playIfHeard()
    }

    /// Plays the card asked if it is answered by ear, as it appears on the
    /// person's own action: a deck chosen, Go Again, or the card before
    /// answered. Never as the page opens or reads the cards again, which
    /// would sound unasked, nor under VoiceOver, which reads the prompt
    /// as the card comes: Play the Sound, a little after it, plays it.
    private func playIfHeard() {
        guard case .question(let card) = deal.face, card.deck.isHeard,
            !NSWorkspace.shared.isVoiceOverEnabled
        else { return }
        playCard()
    }

    /// Plays the deck's card if heard once no other deck is chosen for
    /// ``deckSettles``.
    private func playOnceTheDeckSettles() {
        deckSettling?.cancel()
        deckSettling = Task { [weak self] in
            do {
                try await Task.sleep(for: Self.deckSettles)
            } catch {
                // Cancelled: another deck was chosen, and plays instead.
                return
            }
            self?.playIfHeard()
        }
    }

    func showAnswer() {
        do {
            deal = try deal.turned()
            cardMoves += 1
        } catch {
            Self.nothingToDo(error)
        }
    }

    /// Records the answer to the card whose answer shows, moves it between
    /// boxes, and turns to the next. A card's answer shows only with the
    /// person's cards read, so its box is never worked out from none.
    func answer(knewIt: Bool) {
        guard case .answer(let card) = deal.face else { return }
        stopSounds()
        if let person {
            let date = Date.now
            guard
                let box = cardStandings.box(afterAnswering: card.id, wasRight: knewIt, now: date)
            else { return }
            problems.attempt(.notSaved("the flash card's review")) { [journal] in
                try journal.review(card: card.id, wasRight: knewIt, box: box, for: person, at: date)
            }
            problems.attempt(.notRead("your flash cards")) { [self] in
                // Unread until read again: the card answered stands
                // elsewhere now.
                cardStandings = .unread
                try readCardStandings(for: person, from: journal)
            }
        }
        do {
            deal = try deal.answered(
                knewIt: knewIt, beside: page, standings: cardStandings, now: .now,
                hearing: nextHearing())
            cardMoves += 1
            playIfHeard()
        } catch {
            Self.nothingToDo(error)
        }
    }

    /// What a refused Show Answer or answer needs: none can come from the
    /// person, as the card's buttons and the Cards menu's Return act on the
    /// face showing, and an answer is given only with its answer showing.
    /// So one is a mistake; naming every case makes a new refusal a
    /// compile error.
    private static func nothingToDo(_ refusal: CardDeal.Refusal) {
        switch refusal {
        case .noQuestion, .noAnswer:
            Mistake.report("The flash card refused what its buttons rule out: \(refusal)")
        }
    }
}

extension LearnModel {
    /// The scale Space plays and stops the sound of: the mode shown, in
    /// the Modes view; none in Keys, whose scale stops by its own button.
    var spaceScale: Hearable? { showing == .modes ? Hearable(modal) : nil }
}

extension LearnModel {
    /// A model with nobody practicing and no sound, for previews.
    static func preview() -> LearnModel {
        LearnModel(
            for: nil, journal: PreviewLibrary.inMemoryJournal(),
            problems: LibraryProblems().owned(by: nil), silent: true,
            preferences: PreferencesModel())
    }

    /// A model whose person's cards couldn't be read, for previews.
    static func previewCardsUnread() -> LearnModel {
        let model = preview()
        model.cardStandings = .unread
        model.dealAnew(.due, on: .now, hearing: model.deal.hearing)
        return model
    }
}
