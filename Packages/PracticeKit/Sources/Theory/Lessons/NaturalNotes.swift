/// Lesson 1's neck (docs/design.md, *Lessons*): the natural notes, those
/// a letter names alone, from the nut to fret 12 on every string. E to F
/// and B to C show a fret apart, a half step with nothing between, and
/// every other pair of letters two frets apart.
public enum NaturalNotes {
    /// Every natural note from the nut to fret 12, string by string from
    /// the high E, each string's frets in order.
    public static let onTheNeck: [FretNote] = (1...6).flatMap { string in
        (0...12).compactMap { fret in
            let note = FretNote(string: string, fret: fret, finger: nil)
            return name(of: note).count == 1 ? note : nil
        }
    }

    /// The note's name, its letter for a natural note: "E", "F♯".
    public static func name(of note: FretNote) -> String {
        Fretboard.pitch(string: note.string, fret: note.fret).name()
    }

    /// Whether `note` is E, F, B or C: one end of a half step between two
    /// letters.
    public static func isHalfStep(_ note: FretNote) -> Bool {
        ["E", "F", "B", "C"].contains(name(of: note))
    }
}
