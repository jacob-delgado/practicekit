import Foundation
import Theory

/// The song's chords in time, from the player's side.
extension PlayerModel {
    /// Finds a first draft of the chords from the song's stems, read from
    /// disk for it: the player holds its own copy, which it never shares.
    func findChords() async {
        guard let stems = song.stems else { return }
        await chordLane.findDraft(
            stems: stems, key: keyGuess, tuningOffset: song.info.tuningOffset?.value ?? 0)
        // The chords found weigh in the song's likely key.
        readKey()
    }

    /// A recorded chord's symbol as it's heard with the key shifted, and
    /// as that key spells it: "B♭" in F, not "A♯".
    func chordName(_ chord: Chord) -> String {
        let heard = chord.transposed(by: keyShift)
        guard let key = keyGuess else { return heard.symbol }
        return Key(PitchClass(key.tonic + keyShift + (key.isMinor ? 3 : 0))).symbol(heard)
    }

    /// The chord the recording has where `heard` is heard with the key
    /// shifted: what the chord lane keeps, whatever the shift.
    func recordedChord(_ heard: Chord) -> Chord {
        heard.transposed(by: -keyShift)
    }
}
