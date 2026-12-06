import AudioEngine
import Foundation
import Journal
import Library
import Observation
import Practice
import Theory

/// The chord changes step: a song's chords and the way to play each, or
/// two chords the person chose, and the one-minute changes drill.
@MainActor
@Observable
final class ChordStepModel {
    enum Tab: Hashable { case shapes, changes }

    /// What the changes come from.
    enum Source: Equatable {
        /// The song's progression, kept beside the song.
        case song(Song)
        /// Two chords the person chose, in no song.
        case pair(ChordChange)
    }

    let source: Source
    var tab = Tab.shapes
    private(set) var chords: SongChords
    private(set) var scores: [String: ChangeScore] = [:]
    /// The minute: the change chosen and where its minute is.
    private(set) var drill = MinuteDrill.none
    private(set) var problem: String?
    private let journal: Journal
    private let problems: LibraryProblems
    private let person: Person
    @ObservationIgnored private let tone: ReferenceTone

    /// A minute, or two seconds under UI test so a test can finish one.
    static var drillSeconds: Double {
        #if DEBUG
            if UITestLibrary.isActive { return 2 }
        #endif
        return 60
    }

    init(
        journal: Journal, problems: LibraryProblems, person: Person, source: Source, silent: Bool
    ) {
        self.journal = journal
        self.problems = problems
        self.person = person
        self.source = source
        tone = ReferenceTone(silent: silent)
        switch source {
        case .song(let song):
            chords = SongChords.load(from: song.folder)
        case .pair(let change):
            chords = SongChords()
            chords.setProgression([change.from, change.to])
            drill.choose(change)
        }
        readScores()
    }

    /// Reads how many clean changes the person has made of each change.
    private func readScores() {
        problems.attempt(.notRead("your chord change scores")) { [self] in
            scores = try journal.changeScores(in: songPath, for: person)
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

    /// The song the minutes are kept under: its path, or "" for two chords
    /// in no song.
    var songPath: String { song?.relativePath ?? "" }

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
            problem =
                "PracticeKit doesn't know \(bad). Use chords like G, Am, F♯m7, B♭maj7, Dsus2 or E5."
            return false
        }
        chords.setProgression(parsed.compactMap { $0 })
        problem = nil
        save()
        return true
    }

    /// Plays `chord` the way `voicing` does, and remembers it for the song.
    func choose(_ voicing: Voicing, for chord: Chord) {
        chords.choose(voicing.id, for: chord)
        tone.strum(hertz: voicing.hertz)
        save()
    }

    /// Strums `change`'s first chord, then its second.
    func hear(_ change: ChordChange) {
        guard let first = chords.voicing(for: change.from),
            let second = chords.voicing(for: change.to)
        else { return }
        tone.strum(hertz: first.hertz)
        Task { [tone] in
            try? await Task.sleep(for: .seconds(1.2))
            tone.strum(hertz: second.hertz)
        }
    }

    /// Starts a minute on the chosen change.
    func startDrill(at date: Date = .now) {
        do { try drill.start(at: date, seconds: Self.drillSeconds) } catch {
            Self.nothingToDo(error)
        }
    }

    /// Moves the drill on when its minute is up.
    func tick(_ date: Date = .now) {
        _ = drill.tick(at: date)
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
            try journal.recordChanges(count, of: change.id, in: songPath, for: person, at: date)
            readScores()
        }
    }

    /// Picks `change` to drill, ready for a new minute.
    func select(_ change: ChordChange) {
        drill.choose(change)
    }

    private func save() {
        guard let song else { return }
        do {
            try chords.save(to: song.folder)
        } catch {
            problem = "The chords could not be saved beside the song."
        }
    }
}
