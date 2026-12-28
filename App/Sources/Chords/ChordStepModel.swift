import Audio
import AudioEngine
import Foundation
import Journal
import Library
import Observation
import Practice
import PracticeVocabulary
import Theory

/// The chord changes step: a song's chords and the way to play each, or
/// two chords the person chose, and the one-minute changes drill.
@MainActor
@Observable
final class ChordStepModel {
    enum Tab: Hashable { case shapes, changes }

    /// What the changes come from.
    enum Source: Equatable {
        /// The song's progression, kept in the journal.
        case song(Song)
        /// Two chords the person chose, in no song.
        case pair(ChordChange)
    }

    let source: Source
    var tab = Tab.shapes
    /// The chords as heard, once read: the song's, moved by its Key shift,
    /// or the two chosen, read from the start. Until the song's are read,
    /// none are changed, as keeping the rest would remove them.
    private var heard: JournalRead<SongChords>
    /// How far the song is moved from the recording: its saved Key shift,
    /// which the chords and the key follow, as the song is heard.
    private(set) var keyShift = KeyShift.none
    /// The song's key as the journal keeps it, as the recording has it:
    /// the key heard in its sound, and the one chosen.
    private(set) var songKey = SongKey()
    /// The chords Find Chords found through the song, with their times, as
    /// the recording has them.
    private(set) var foundTimeline = ChordTimeline()
    /// The shapes chosen for the song's chords, as the recording has them:
    /// a ``Voicing/id`` by chord symbol, kept beside the song.
    @ObservationIgnored private var chosenShapes: [String: String] = [:]
    /// The song's sections, to say where a chord outside the key sounds.
    private(set) var sections = SongSections()
    private(set) var scores: [String: ChangeScore] = [:]
    /// The minute: the change chosen and where its minute is.
    private(set) var drill = MinuteDrill.none
    /// Why the chords typed can't be used, said under the field they were
    /// typed in.
    private(set) var chordsProblem: String?
    /// The capo on the person's guitar this visit; 0 for none.
    private(set) var yourCapo = 0
    private let journal: Journal
    private let problems: PersonProblems
    /// The song's files this step read, and those it couldn't, which it
    /// never saves over.
    private let reads: SongFileReads
    private let person: Person
    @ObservationIgnored private let tone: ReferenceTone
    /// A change heard, chord by chord: Hear pressed again starts it over.
    @ObservationIgnored private let sounds = SoundSequence()

    /// A minute: 60 seconds, or under UI test 2, so a test can finish
    /// one, or as many as `PRACTICEKIT_UI_TEST_DRILL_MINUTE` says, so a
    /// test can act while one runs.
    static var drillSeconds: Double {
        #if DEBUG
            if let seconds = ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_DRILL_MINUTE"]
                .flatMap(Double.init)
            {
                return seconds
            }
            if UITestLibrary.isActive { return 2 }
        #endif
        return 60
    }

    init(
        journal: Journal, problems: PersonProblems, person: Person, source: Source, silent: Bool
    ) {
        self.journal = journal
        self.problems = problems
        reads = SongFileReads(problems: problems.library)
        self.person = person
        self.source = source
        tone = ReferenceTone(silent: silent)
        heard = .unread
        switch source {
        case .song(let song):
            readKeyShift(of: song)
            readFiles(of: song)
            readChords(of: song)
            readKey(of: song)
            readSections(of: song)
        case .pair(let change):
            var pair = SongChords()
            pair.setProgression([change.from, change.to])
            heard = .read(pair)
            drill.choose(change)
        }
        readScores()
    }

    /// Reads the song's key, the person's Key shift and the song's
    /// sections again as the step shows again: the session keeps the
    /// step, and the song's step, after it, may have chosen the key,
    /// moved Key or named a section since. Its files, read once, are left,
    /// so a damaged one isn't said again.
    func readSongAgain() {
        guard case .song(let song) = source else { return }
        readKey(of: song)
        readKeyShift(of: song)
        readSections(of: song)
    }

    /// Reads the Key the person plays the song at, as they keep it in the
    /// player, and moves the song's chords to it.
    private func readKeyShift(of song: Song) {
        problems.attempt(.notRead("\(song.name)'s key setting")) { [self] in
            follow(try journal.songSettings(of: song.id, for: person).keyShift)
        }
    }

    /// Reads the song's key as the journal keeps it now: the session's
    /// song may have had its key heard since the library listed it.
    private func readKey(of song: Song) {
        problems.attempt(.notRead("\(song.name)'s key")) { [self] in
            songKey = try journal.songs(withIDs: [song.id])[song.id]?.key ?? song.facts.key
        }
    }

    /// Reads the song's sections, as the journal keeps them.
    private func readSections(of song: Song) {
        problems.attempt(.notRead("\(song.name)'s sections")) { [self] in
            sections = try journal.sections(of: song.id)
        }
    }

    /// Reads the shapes chosen for the song's chords, kept beside it. Made
    /// once for the session's step, so it can say what couldn't be read.
    private func readFiles(of song: Song) {
        let (folder, name) = (song.folder, song.name)
        let shapes = ChosenChordShapes.url(in: folder)
        reads.read("\(name)'s chord shapes", file: shapes) { [weak self] in
            self?.chosenShapes = try ChosenChordShapes.load(from: folder).chosen
        }
        reads.sayUnread()
    }

    /// Reads the song's progression and the chords found in it, as the
    /// journal keeps them, each chord played the way chosen for it, all
    /// moved by the song's Key shift.
    private func readChords(of song: Song) {
        problems.attempt(.notRead("\(song.name)'s chords")) { [weak self, journal] in
            let progression = try journal.progression(of: song.id)
            let found = try journal.chordTimeline(of: song.id) ?? ChordTimeline()
            guard let self else { return }
            heard = .read(
                SongChords(progression: progression, chosen: chosenShapes).transposed(by: keyShift))
            foundTimeline = found
        }
    }

    /// Moves the song to `shift`, its Key shift as read, and its chords
    /// with it: chords read while the shift couldn't be were shown as the
    /// recording has them, and saving them unmoved would move every one.
    private func follow(_ shift: KeyShift) {
        heard = heard.map { $0.transposed(by: keyShift.reversed).transposed(by: shift) }
        keyShift = shift
    }

    /// The chords as heard; none while the song's weren't read.
    var chords: SongChords { heard.value ?? SongChords() }

    /// Changes the chords heard with `change`; not until the song's were
    /// read, as keeping them unread would erase them. Whether it changed
    /// them.
    private func changeChords(_ change: (inout SongChords) -> Void) -> Bool {
        if !heard.isRead, let song { readChords(of: song) }
        do {
            try heard.change(change)
            return true
        } catch {
            // Unread: the read that failed is said in the window's notice,
            // with Try Again, and nothing is kept over the journal's.
            return false
        }
    }

    /// Whether the shapes chosen for the song's chords may be changed: not
    /// while they couldn't be read, which is said, as saving would erase
    /// them.
    private var mayChangeShapes: Bool {
        guard let song else { return true }
        return reads.allowsChange(to: ChosenChordShapes.url(in: song.folder), .isNotMade)
    }

    /// Reads how many clean changes the person has made of each change.
    private func readScores() {
        problems.attempt(.notRead("your chord change scores")) { [self] in
            scores = try journal.changeScores(in: songID, for: person)
        }
    }

    /// What a move the drill refused needs: nothing. It refuses one it
    /// isn't in a state for (Start pressed twice, a pause with no minute
    /// running), and stays as it is.
    private static func nothingToDo(_ error: MinuteDrill.Failure) {
        switch error {
        case .noChange, .notReady, .notRunning, .notHeld, .notCounting, .negativeCount: break
        }
    }

    /// The song, when the changes are a song's.
    var song: Song? {
        if case .song(let song) = source { song } else { nil }
    }

    /// The song the minutes are kept under, or nil for two chords in no
    /// song.
    var songID: SongID? { song?.id }

    /// The change chosen to drill, if any.
    var selected: ChordChange? { drill.change }

    /// The changes to drill, slowest first: the song's, or the one chosen.
    var ranked: [RankedChange] {
        switch source {
        case .song:
            ChordChanges.ranked(progression: chords.progression, best: scores.mapValues(\.best))
        case .pair(let change):
            [RankedChange(change: change, frequency: 1, best: scores[change.id]?.best)]
        }
    }

    /// The progression as one line: "G D Em C".
    var progressionText: String {
        chords.progression.map(\.symbol).joined(separator: " ")
    }

    /// Replaces the progression with the chords in `text`; false, with the
    /// problem said, if a symbol is not a chord.
    @discardableResult
    func setProgression(_ text: String) -> Bool {
        let symbols = text.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
        let parsed = symbols.map { Chord(symbol: $0) }
        if let bad = zip(symbols, parsed).first(where: { $0.1 == nil })?.0 {
            chordsProblem =
                if let meant = Chord.suggestion(for: bad) {
                    "PracticeKit doesn't know \(bad). Did you mean \(meant.symbol)? H is the German name for B."
                } else {
                    "PracticeKit doesn't know \(bad). Use chords like G, Am, F♯m7, B♭maj7, Dsus2 or E5."
                }
            return false
        }
        guard mayChangeShapes, changeChords({ $0.setProgression(parsed.compactMap { $0 }) }) else {
            return false
        }
        chordsProblem = nil
        saveProgression()
        return true
    }

    /// The chords are typed afresh: what was wrong last time is gone.
    func startTypingChords() {
        chordsProblem = nil
    }

    /// Plays `chord` the way `voicing` does, and remembers it for the song.
    func choose(_ voicing: Voicing, for chord: Chord) {
        tone.strum(voicing.soundingMIDI, at: AppSettings.tuningPitchOfA)
        guard mayChangeShapes, changeChords({ $0.choose(voicing.id, for: chord) }) else { return }
        saveShapes()
    }

    /// Follows the capo on the person's guitar, set in the player; 0 for
    /// none. A song's chords with no way chosen yet are shown behind it.
    /// Never saved, as it is only this visit's.
    func followYourCapo(_ fret: Int) {
        guard case .song = source else { return }
        yourCapo = fret
    }

    /// The fret of the capo every chord is shown behind; 0 for none.
    var capo: Int { chords.capo(yourCapo: yourCapo) }

    /// How the capo on the person's guitar differs from the one the chords
    /// are shown behind; nil when they agree.
    var capoMismatch: SongChords.CapoMismatch? { chords.mismatch(yourCapo: yourCapo) }

    /// Each chord's open shape behind the capo, with the chord it sounds as.
    var shapesBehindTheCapo: [(shape: Chord, sounds: Chord)] {
        chords.shapesBehindTheCapo(yourCapo: yourCapo)
    }

    /// The way chosen for `chord`, or its easiest behind the capo.
    func voicing(for chord: Chord) -> Voicing? {
        chords.voicing(for: chord, yourCapo: yourCapo)
    }

    /// The ways to play `chord` behind the capo.
    func ways(toPlay chord: Chord) -> [Voicing] {
        chords.ways(toPlay: chord, yourCapo: yourCapo)
    }

    /// Plays every chord behind a capo on `fret`, or none for 0.
    func useCapo(_ fret: Int) {
        guard mayChangeShapes, changeChords({ $0.useCapo(fret) }) else { return }
        saveShapes()
    }

    /// Starts a minute on the chosen change after `countIn` seconds of
    /// count-in.
    func startDrill(at date: Date = .now, countIn: TimeInterval = 0) {
        do { try drill.start(at: date, seconds: Self.drillSeconds, countIn: countIn) } catch {
            Self.nothingToDo(error)
        }
    }

    /// Ends the minute under way at once, with no count to save.
    func stopDrill() {
        do { try drill.stop() } catch { Self.nothingToDo(error) }
    }

    /// Starts the minute under way over, after `countIn` seconds of
    /// count-in.
    func restartDrill(at date: Date = .now, countIn: TimeInterval = 0) {
        do { try drill.restart(at: date, seconds: Self.drillSeconds, countIn: countIn) } catch {
            Self.nothingToDo(error)
        }
    }

    /// Whether the minute is counting in.
    var isCountingIn: Bool {
        if case .chosen(_, .countingIn) = drill { true } else { false }
    }

    /// Moves the drill on when its count-in or its minute is up. A copy
    /// is ticked, and kept only once it moves: the clock ticks many times
    /// a second, and a mutating call on the observed drill tells every
    /// view that reads it that it changed, even when it didn't.
    func tick(_ date: Date = .now) {
        var ticked = drill
        _ = ticked.tick(at: date)
        if ticked != drill { drill = ticked }
    }

    /// Holds a running minute while the session is paused.
    func hold(at date: Date = .now) {
        do { try drill.hold(at: date) } catch { Self.nothingToDo(error) }
    }

    /// Runs a held minute on when the session resumes.
    func resume(at date: Date = .now) {
        do { try drill.resume(at: date) } catch { Self.nothingToDo(error) }
    }

    /// Saves the minute's count of clean changes. The minute is done once
    /// counted: a save that fails is tried again from the window's notice,
    /// never by counting the minute twice.
    func saveDrill(_ count: Int, at date: Date = .now) {
        let change: ChordChange
        do { change = try drill.save(count) } catch { return Self.nothingToDo(error) }
        problems.attempt(.notSaved("your minute of chord changes")) { [self] in
            try journal.recordChanges(count, of: change.id, in: songID, for: person, at: date)
            readScores()
        }
    }

    /// Picks `change` to drill, ready for a new minute.
    func select(_ change: ChordChange) {
        drill.choose(change)
    }

    /// Keeps the progression, as the song's key has it, in the journal for
    /// everyone, and the shapes of the chords still in it; a save that
    /// failed is said in the window's notice, with Try Again.
    private func saveProgression() {
        guard let song else { return }
        let progression = chords.transposed(by: keyShift.reversed).progression
        problems.attempt(.notSaved("\(song.name)'s chords")) { [journal] in
            try journal.setProgression(progression, of: song.id)
        }
        saveShapes()
    }

    /// Saves the shapes chosen, as the song's key has them, beside the
    /// song, through the window's notice, which says a save that failed,
    /// with Try Again, so Quit asks before it is lost.
    private func saveShapes() {
        guard let song else { return }
        let shapes = ChosenChordShapes(chords.transposed(by: keyShift.reversed).chosen)
        chosenShapes = shapes.chosen
        let folder = song.folder
        reads.save("chord shapes", ofSong: song.name, file: ChosenChordShapes.url(in: folder)) {
            try shapes.save(to: folder)
        }
    }
}

/// A change heard, as the drill plays it.
extension ChordStepModel {
    /// Strums `change`'s first chord, then its second, at the person's
    /// pitch of A.
    func hear(_ change: ChordChange) {
        guard let first = voicing(for: change.from), let second = voicing(for: change.to)
        else { return }
        let pitchOfA = AppSettings.tuningPitchOfA
        sounds.play([
            SoundSequence.Step { [tone] in tone.strum(first.soundingMIDI, at: pitchOfA) },
            SoundSequence.Step(after: .seconds(1.2)) { [tone] in
                tone.strum(second.soundingMIDI, at: pitchOfA)
            },
        ])
    }
}

/// The song's key, and the chords suggested from those found in it.
extension ChordStepModel {
    /// The song's likely key as heard: the one chosen, or else the one its
    /// chords (typed, or else found) and its sound suggest, moved by the
    /// Key shift.
    var key: ModalScale? {
        let typed = chords.transposed(by: keyShift.reversed).progression
        return songKey.likely(typed: typed, found: found)?.shifted(by: keyShift)
    }

    /// Whether the person chose the key.
    var isKeyChosen: Bool { songKey.chosen != nil }

    /// The chords found through the song, in order, as the recording has
    /// them.
    var found: [Chord] { foundTimeline.changes.map(\.chord) }

    /// The song's own chords outside its key, each once: what it does,
    /// what to play while it sounds, and the section it sounds in when
    /// that is the only one. Only chords the person kept: a found chord
    /// isn't named as fact until they keep it.
    var outsideChords: [OutsideChordLine] {
        guard let key else { return [] }
        return key.outsideChords(of: chords.progression).map { outside in
            let section = onlySection(of: outside.named.chord)
            return OutsideChordLine(
                name: outside.name, sentence: outside.sentence(in: section),
                spoken: outside.spokenSentence(in: section), explanation: outside.explanation,
                spokenExplanation: outside.spokenExplanation,
                spokenName: Spelling.spoken(chord: outside.named.chord, as: outside.name),
                isRare: outside.role == .outside)
        }
    }

    /// The one kind of section `chord`, as heard, sounds in, with the
    /// chords played there, as heard; nil when it sounds in more than one.
    private func onlySection(of chord: Chord) -> OutsideChord.Section? {
        let asRecorded = chord.transposed(by: keyShift.reversed)
        guard let name = foundTimeline.onlySection(of: asRecorded, in: sections) else { return nil }
        let played = foundTimeline.chords(inSection: name, of: sections)
        return OutsideChord.Section(name: name, chords: played.map { $0.transposed(by: keyShift) })
    }

    /// What the lines under the song's chords are about: "C and E7 aren't
    /// in D major. Songs do this often: play them as written.", or "now
    /// and then" when one is outside the modes the key borrows from. Nil
    /// when every chord is in the key.
    var outsideChordsLead: OutsideChordsLead? {
        let lines = outsideChords
        guard let key, !lines.isEmpty else { return nil }
        let isOne = lines.count == 1
        let how = lines.contains(where: \.isRare) ? "now and then" : "often"
        let rest =
            " \(isOne ? "isn't" : "aren't") in \(key.everydayName). Songs do this \(how): "
            + "play \(isOne ? "it" : "them") as written."
        return OutsideChordsLead(
            text: lines.map(\.name).formatted(.list(type: .and)) + rest,
            spoken: Spelling.spoken(lines.map(\.spokenName).formatted(.list(type: .and)) + rest))
    }

    /// "Key: G Mixolydian (probably)", without "probably" once chosen, and
    /// how far the song is moved: "Key: A major, with the song moved up 2
    /// frets".
    var keyLine: String? {
        let moved =
            keyShift == .none
            ? "" : ", with the song moved \(HeardKey(recorded: nil, shift: keyShift).move)"
        return key.map { "Key: \($0.everydayName)" + (isKeyChosen ? "" : " (probably)") + moved }
    }

    /// The loop the found chords repeat most, as heard, offered while none
    /// are typed.
    var suggestion: [Chord]? {
        guard chords.progression.isEmpty else { return nil }
        return ChordChanges.mostRepeatedLoop(in: found)?.map { $0.transposed(by: keyShift) }
    }

    /// The suggested chords outside the key, each once: to check by ear, as
    /// songs use chords outside their key, and finding chords can go wrong.
    var toCheckByEar: [Chord] {
        guard let key, let suggestion else { return [] }
        return suggestion.filter { !key.holds($0) }.reduce(into: []) { unique, chord in
            if !unique.contains(chord) { unique.append(chord) }
        }
    }

    /// The suggested chords outside the key, to check by ear: "F isn't in
    /// G major. Songs often use chords outside their key, but finding
    /// chords can go wrong: hear the change, then listen for it in the
    /// song." Nil when all are in it.
    var checkByEarLine: String? {
        guard let key, let first = toCheckByEar.first else { return nil }
        let isOne = toCheckByEar.count == 1
        let names = isOne ? first.symbol : toCheckByEar.map(\.symbol).formatted(.list(type: .and))
        return "\(names) \(isOne ? "isn't" : "aren't") in \(key.everydayName). "
            + "Songs often use chords outside their key, but finding chords can go wrong: "
            + "hear the \(isOne ? "change" : "changes"), then listen for \(isOne ? "it" : "them") in the song."
    }

    /// The change into each suggested chord outside the key, from the
    /// chord before it, to hear while checking it by ear.
    var changesToCheckByEar: [ChordChange] {
        guard let suggestion else { return [] }
        return toCheckByEar.compactMap { chord in
            suggestion.firstIndex(of: chord).map { index in
                ChordChange(
                    from: suggestion[(index + suggestion.count - 1) % suggestion.count], to: chord)
            }
        }
        .filter { $0.from != $0.to }
    }

    /// Takes the suggested chords as the song's progression.
    func useSuggestion() {
        guard let suggestion, mayChangeShapes, changeChords({ $0.setProgression(suggestion) })
        else { return }
        saveProgression()
    }

    /// Keeps `scale`, the key heard, as the song's key, as the person chose
    /// it: saved as the recording has it.
    func chooseKey(_ scale: ModalScale) {
        guard let song else { return }
        let chosen = scale.shifted(by: keyShift.reversed)
        songKey.chosen = chosen
        problems.attempt(.notSaved("\(song.name)'s key")) { [journal] in
            try journal.chooseKey(chosen, ofSong: song.id)
            // Theory, Cards, setlists and the player list the song by it.
            NotificationCenter.default.post(name: .libraryChanged, object: nil)
        }
    }
}

/// A line under the song's chords for one of its chords outside the key.
struct OutsideChordLine: Identifiable, Equatable {
    /// The chord: "C".
    let name: String
    /// "The verse borrows C (♭VII), so it sounds Mixolydian. While C
    /// plays, play the note C in place of C♯, a fret lower."
    let sentence: String
    /// The sentence as VoiceOver says it.
    let spoken: String
    /// Why it fits, for someone new to keys.
    let explanation: String
    /// The explanation as VoiceOver says it.
    let spokenExplanation: String
    /// The chord as VoiceOver says it: "C major".
    let spokenName: String
    /// Whether it's outside the modes the key borrows from, which songs do
    /// only now and then.
    let isRare: Bool

    var id: String { name }
}

/// What the lines under the song's chords are about, written and as
/// VoiceOver says it: "C and E7 aren't in D major. Songs do this often:
/// play them as written."
struct OutsideChordsLead: Equatable {
    let text: String
    let spoken: String
}
