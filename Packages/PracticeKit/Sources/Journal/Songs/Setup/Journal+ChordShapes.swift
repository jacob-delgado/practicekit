import Foundation
import PracticeVocabulary
import SwiftData
import Theory

/// The shape each person chose for each of a song's chords, kept in
/// their setup of it as ``ChordShapeChoice`` rows, and kept whole: a
/// chord left out of their next choice loses its shape, and no one's
/// shapes change by another person's write.
extension Journal {
    /// The shape `person` chose for each of `song`'s chords: a `Voicing`
    /// id by chord symbol, in the song's recorded key, before Key moves
    /// it, as `Chord(symbol:)` spells it: one spelling for each root and
    /// quality, whatever the key (E♭, G♯m); none where
    /// they chose none, or for a chord the song's progression no longer
    /// has, which keeps its row until their next choice.
    public func chordShapes(of song: SongID, for person: Person) throws -> [String: String] {
        guard let setup = try existingSetup(of: song, for: person) else { return [:] }
        let symbols = Set((setup.song.chords ?? []).map(\.symbol))
        return Dictionary(
            (setup.shapes ?? []).filter { symbols.contains($0.chordSymbol) }.map {
                ($0.chordSymbol, $0.voicingID)
            },
            uniquingKeysWith: { first, _ in first })
    }

    /// Keeps `chosen`, a `Voicing` id by chord symbol, as every shape
    /// `person` chose for `song`'s chords: each chord as `Chord(symbol:)`
    /// spells it now, a symbol that names none left out, and a chord
    /// `chosen` leaves out losing its shape. No other part of their setup
    /// changes. Throws ``Failure/songUnknown`` for a song not ready, and
    /// ``Failure/personBeingRemoved`` for someone being removed.
    public func setChordShapes(
        _ chosen: [String: String], of song: SongID, for person: Person
    ) throws {
        let spelled = Dictionary(
            chosen.compactMap { symbol, voicing in
                Chord(symbol: symbol).map { ($0.symbol, voicing) }
            },
            uniquingKeysWith: { first, _ in first })
        try write {
            let setup = try setup(of: song, for: person)
            keepShapes(spelled, in: setup)
        }
    }

    /// Keeps `chosen` as `setup`'s shapes, each chord's row found or
    /// made, and a chord with none deleted.
    private func keepShapes(_ chosen: [String: String], in setup: SongSetup) {
        var kept: [ChordShapeChoice] = []
        for row in setup.shapes ?? [] {
            if let voicing = chosen[row.chordSymbol] {
                row.voicingID = voicing
                kept.append(row)
            } else {
                context.delete(row)
            }
        }
        let held = Set(kept.map(\.chordSymbol))
        for (symbol, voicing) in chosen where !held.contains(symbol) {
            let row = ChordShapeChoice(setup: setup, chordSymbol: symbol, voicingID: voicing)
            context.insert(row)
            kept.append(row)
        }
        // Through the setup's own setter, as its strips are.
        setup.shapes = kept
    }
}
