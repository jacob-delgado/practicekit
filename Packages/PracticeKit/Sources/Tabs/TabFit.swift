import Theory

/// Whether a tab's frets, as written, sound with the song on the person's
/// guitar. A tab is written for the recording: fret f on its string s
/// sounds `strings[s] + f`. On the guitar, the same fret sounds the
/// guitar's string plus its capo plus f, and the song plays moved by Key.
public enum TabFit: Equatable, Sendable {
    /// The frets as written sound with the song.
    case fits
    /// Every string sounds `frets` from the song, higher when positive,
    /// leaving out whole octaves, which still play the song's notes:
    /// the capo at `capo` puts it right (nil where it would sit below the
    /// nut, or above fret 7 and the person's own capo, as no advice asks a
    /// capo higher, ``Capo/highestFret(withYoursOn:)``), as does Key at
    /// `key` (nil past an octave).
    case off(frets: Int, capo: Int?, key: KeyShift?)
    /// The tab's strings are tuned to another pattern than the guitar's:
    /// `tuning`, where it is one the app names.
    case otherTuning(GuitarTuning?)
    /// The tab is for another number of strings than the guitar's: a bass
    /// part, or a seven-string guitar's.
    case otherInstrument

    /// How a tab for strings tuned to `strings` (MIDI, low first) fits
    /// `guitar` with the song moved by `shift`.
    public init(strings: [Int], guitar: GuitarSetup, shift: KeyShift) {
        let yours = guitar.tuning.midi
        let offsets = Set(
            zip(yours, strings).map { $0 + guitar.capo - $1 - shift.semitones })
        guard strings.count == yours.count else {
            self = .otherInstrument
            return
        }
        guard offsets.count == 1, let frets = offsets.first else {
            self = .otherTuning(GuitarTuning.allCases.first { $0.midi == strings })
            return
        }
        // An octave off still plays the song's notes, so only the move
        // within an octave is put right.
        let nearest = Self.nearest(frets)
        guard nearest != 0 else {
            self = .fits
            return
        }
        let capo = guitar.capo - nearest
        let key = KeyShift(semitones: shift.semitones + nearest)
        self = .off(
            frets: nearest,
            capo: (0...Capo.highestFret(withYoursOn: guitar.capo)).contains(capo) ? capo : nil,
            key: KeyShift.playable.contains(key) ? key : nil)
    }

    /// `frets` less whole octaves, to the nearest of -5 to 6.
    private static func nearest(_ frets: Int) -> Int {
        let withinOctave = (frets % 12 + 12) % 12
        return withinOctave > 6 ? withinOctave - 12 : withinOctave
    }
}
