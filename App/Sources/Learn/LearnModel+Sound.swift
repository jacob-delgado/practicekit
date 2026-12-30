import Audio
import AudioEngine
import Theory

/// The page's sounds: a note or chord clicked, the chords of a key or a
/// mode, and the flash card's.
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
        // A chosen deck's card, waiting for the choice to settle, would
        // otherwise sound after the person has left the page.
        deckSettling?.cancel()
        sounds.stop()
        tone.stop()
    }

    private static func triad(_ chord: Chord) -> [Int] {
        chord.intervalsFromRoot.map { 48 + chord.root.value + $0 }
    }
}
