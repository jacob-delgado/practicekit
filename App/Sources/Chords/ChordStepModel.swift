import AudioEngine
import Foundation
import Journal
import Library
import Observation
import Practice
import Theory

/// The chord changes step for one song: the song's chords and the way to
/// play each, and the one-minute changes drill.
@MainActor
@Observable
final class ChordStepModel {
    enum Tab: Hashable { case shapes, changes }

    /// The one-minute drill. One value, so a minute is never both running
    /// and waiting for its count.
    enum Drill: Equatable {
        case idle
        /// Counting down to `until`.
        case running(until: Date)
        /// The minute is over; waiting for how many clean changes.
        case counting
        /// Saved with this many changes.
        case saved(Int)
    }

    let song: Song
    var tab = Tab.shapes
    private(set) var chords: SongChords
    private(set) var scores: [String: ChangeScore] = [:]
    private(set) var drill = Drill.idle
    private(set) var problem: String?
    var selected: ChordChange?
    private let journal: Journal
    private let person: Person
    @ObservationIgnored private let tone: ReferenceTone

    /// A minute, or two seconds under UI test so a test can finish one.
    static var drillSeconds: Double {
        #if DEBUG
            if UITestLibrary.isActive { return 2 }
        #endif
        return 60
    }

    init(journal: Journal, person: Person, song: Song, silent: Bool) {
        self.journal = journal
        self.person = person
        self.song = song
        tone = ReferenceTone(silent: silent)
        chords = SongChords.load(from: song.folder)
        scores = (try? journal.changeScores(in: song.relativePath, for: person)) ?? [:]
    }

    /// The song's changes, slowest first.
    var ranked: [RankedChange] {
        ChordChanges.ranked(progression: chords.progression, best: scores.mapValues(\.best))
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

    func startDrill(at date: Date = .now) {
        guard selected != nil else { return }
        drill = .running(until: date + Self.drillSeconds)
    }

    /// Moves the drill on when its minute is up.
    func tick(_ date: Date = .now) {
        if case .running(let until) = drill, date >= until { drill = .counting }
    }

    /// Saves the minute's count of clean changes.
    func saveDrill(_ count: Int, at date: Date = .now) {
        guard drill == .counting, let change = selected, count >= 0 else { return }
        do {
            try journal.recordChanges(
                count, of: change.id, in: song.relativePath, for: person, at: date)
            scores = try journal.changeScores(in: song.relativePath, for: person)
            drill = .saved(count)
        } catch {
            problem = "That minute could not be saved. Try again."
        }
    }

    /// Picks `change` to drill, ready for a new minute.
    func select(_ change: ChordChange) {
        selected = change
        drill = .idle
    }

    private func save() {
        do {
            try chords.save(to: song.folder)
        } catch {
            problem = "The chords could not be saved beside the song."
        }
    }
}
