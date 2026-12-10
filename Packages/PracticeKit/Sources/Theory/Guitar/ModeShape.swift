/// Where a mode's position parts from its major's or minor's in the same
/// position: each changed note a fret from the note it changes, on the
/// same string, except those listed in ``moved``, which sit better on
/// another (C Lydian's higher F♯, on the B string's fret 7, not a fret
/// above the G string's F).
public struct ModeShape: Equatable, Sendable {
    /// A changed note on another string than the note it changes.
    public struct Moved: Equatable, Sendable {
        /// Where it is: its string, 1 for the high E, and fret.
        public let string: Int, fret: Int
        /// Where it would be a fret from the note it changes.
        public let insteadString: Int, insteadFret: Int
        /// Which of the position's notes of its name it is, lowest first,
        /// of how many: 2 of 2 is the higher of two.
        public let occurrence: Int, count: Int

        /// A changed note at `string` and `fret`, where `insteadString` and
        /// `insteadFret` would have it, the `occurrence`th of `count`.
        public init(
            string: Int, fret: Int, insteadString: Int, insteadFret: Int, occurrence: Int,
            of count: Int
        ) {
            self.string = string
            self.fret = fret
            self.insteadString = insteadString
            self.insteadFret = insteadFret
            self.occurrence = occurrence
            self.count = count
        }
    }

    /// The frets the mode's position sits from its major's or minor's: 12
    /// where one is played an octave up, as at the nut it would stretch,
    /// and the other isn't; else 0.
    public let frets: Int
    /// The changed notes on another string than the notes they change.
    public let moved: [Moved]

    /// A mode `frets` from its major's or minor's, with `moved` notes.
    public init(frets: Int, moved: [Moved]) {
        self.frets = frets
        self.moved = moved
    }
}

extension Fretboard {
    /// How `mode` in `position` parts from `yardstick`, its major or
    /// minor on the same home, in the same position.
    public static func modeShape(
        of mode: Scale, against yardstick: Scale, in position: ScalePosition
    ) -> ModeShape {
        let played = notes(of: mode, in: position).inPosition
        let known = notes(of: yardstick, in: position).inPosition
        let lowest = (played.map(\.fret).min() ?? 0) - (known.map(\.fret).min() ?? 0)
        let frets = abs(lowest) >= 6 ? lowest.signum() * 12 : 0
        let changed = played.filter {
            !yardstick.contains(pitch(string: $0.string, fret: $0.fret))
        }
        let moved = changed.compactMap { note -> ModeShape.Moved? in
            let midi = midi(string: note.string, fret: note.fret)
            guard
                let instead = known.first(where: { place in
                    let known = self.midi(string: place.string, fret: place.fret + frets)
                    return abs(known - midi) == 1 && !mode.contains(PitchClass(known))
                }),
                instead.string != note.string
            else { return nil }
            let alike = played.map { self.midi(string: $0.string, fret: $0.fret) }
                .filter { PitchClass($0) == PitchClass(midi) }.sorted()
            return ModeShape.Moved(
                string: note.string, fret: note.fret, insteadString: instead.string,
                insteadFret: instead.fret + frets + midi
                    - self.midi(string: instead.string, fret: instead.fret + frets),
                occurrence: (alike.firstIndex(of: midi) ?? 0) + 1, of: alike.count)
        }
        return ModeShape(frets: frets, moved: moved)
    }
}
