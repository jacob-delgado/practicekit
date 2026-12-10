/// Where on the neck a scale is played: the open position, or one of five
/// positions up the neck.
public enum ScalePosition: Hashable, Sendable {
    /// Frets 0 to 4, with open strings: the first position.
    case open
    /// Positions 1 to 5. Position 1 starts on the root on the low E string;
    /// each next one starts on the next note of the scale.
    case number(Int)

    /// "open position" or "position 2".
    public var name: String {
        switch self {
        case .open: "open position"
        case .number(let number): "position \(number)"
        }
    }
}

/// A standard-tuned guitar neck and where a scale's notes fall on it.
public enum Fretboard {
    /// The neck drawn for reference: frets 0 to 15. A position may reach a
    /// fret or two past it.
    public static let lastFret = 15

    /// Each string's open note as a MIDI number, string 1 (high E) first.
    static let openStrings = [64, 59, 55, 50, 45, 40]

    /// What a chart names `string`: "E" for the low string and "e" for the
    /// high one, as tab writes them, so the two E strings differ.
    public static func stringName(_ string: Int) -> String {
        let names = GuitarTuning.standard.tabNames
        return names[names.count - string]
    }

    /// The MIDI note on `string` at `fret` (string 6, fret 0 is E2, 40).
    public static func midi(string: Int, fret: Int) -> Int {
        openStrings[string - 1] + fret
    }

    /// The pitch class on `string` at `fret`.
    public static func pitch(string: Int, fret: Int) -> PitchClass {
        PitchClass(openStrings[string - 1] + fret)
    }

    /// The frets `scale`'s notes in `position` span, open strings included.
    public static func frets(of scale: Scale, in position: ScalePosition) -> ClosedRange<Int> {
        let frets = notes(of: scale, in: position).inPosition.map(\.fret)
        return (frets.min() ?? 0)...(frets.max() ?? 0)
    }

    /// The scale's notes in `position`, fingered, and the rest of its notes
    /// on frets 0 to 15 for reference (shown faded).
    public static func notes(
        of scale: Scale, in position: ScalePosition
    ) -> (inPosition: [FretNote], outside: [FretNote]) {
        let fretted = Set(
            position == .open ? openPosition(scale) : box(scale, number: position.number ?? 1))
        // The open position is one finger a fret from fret 1, whatever the
        // scale has there; a box counts from its own lowest fret.
        let lowest = position == .open ? 1 : fretted.map(\.fret).filter { $0 > 0 }.min() ?? 1
        let fingers = fingering(
            fretted, from: lowest,
            stringByString: position != .open && scale.type.intervals.count == 7)
        let inPosition = fretted.map { note in
            FretNote(
                string: note.string, fret: note.fret,
                finger: fingers[[note.string, note.fret]].flatMap { $0 },
                isRoot: pitch(string: note.string, fret: note.fret) == scale.key)
        }
        .sorted { $0.string != $1.string ? $0.string > $1.string : $0.fret < $1.fret }
        let places = Set(fretted.map { [$0.string, $0.fret] })
        let outside = (1...6).flatMap { string in
            (0...lastFret).compactMap { fret -> FretNote? in
                guard scale.contains(pitch(string: string, fret: fret)),
                    !places.contains([string, fret])
                else { return nil }
                return FretNote(
                    string: string, fret: fret, finger: nil,
                    isRoot: pitch(string: string, fret: fret) == scale.key)
            }
        }
        return (inPosition, outside)
    }

    /// Which finger plays each note, by string and fret; nil for an open
    /// string. A box of four frets is one finger a fret from its lowest, and
    /// a note past the box (the blues' flat fifth can be one) takes the
    /// little finger, the notes below it moving down a finger to make room.
    /// Three notes on a string span up to five frets, so each string starts
    /// on the index and the hand shifts between strings: a half step then a
    /// whole step, or two whole steps, is 1-2-4; a whole step then a half
    /// step is 1-3-4.
    private static func fingering(
        _ notes: Set<FretNote>, from lowest: Int, stringByString: Bool
    ) -> [[Int]: Int?] {
        var fingers: [[Int]: Int?] = [:]
        for string in 1...6 {
            let frets = notes.filter { $0.string == string }.map(\.fret).sorted()
            let chosen = stringByString ? threeNotes(frets) : inBox(frets, lowest: lowest)
            for (fret, finger) in zip(frets, chosen) {
                fingers[[string, fret]] = finger
            }
        }
        return fingers
    }

    /// Fingers in a four-fret box from `lowest`, rising along the string and
    /// never past the little finger.
    private static func inBox(_ frets: [Int], lowest: Int) -> [Int?] {
        var room = 4
        return frets.reversed().map { fret -> Int? in
            guard fret > 0 else { return nil }
            let finger = min(max(fret - lowest + 1, 1), room)
            room = finger - 1
            return finger
        }
        .reversed()
    }

    /// Fingers for three notes on one string, lowest fret first.
    private static func threeNotes(_ frets: [Int]) -> [Int?] {
        // Near the nut an open string is a note of its own, and the rest
        // fall one finger a fret from fret 1.
        guard let first = frets.first, first > 0 else {
            return frets.map { $0 == 0 ? nil : min($0, 4) }
        }
        guard frets.count == 3 else { return frets.map { min($0 - first + 1, 4) } }
        let middle = frets[1] - first == 1 ? 2 : frets[2] - frets[1] == 1 ? 3 : 2
        return [1, middle, frets[2] - first == 2 ? 3 : 4]
    }

    /// Every note of the scale from the nut to fret 4, the first position:
    /// one finger a fret, the little finger on 4, which holds notes no other
    /// string has there (A Dorian's F♯ on the D string, a G♯ on the low E).
    /// The G string's fourth fret is left to the open B, the same note, as
    /// first position plays it.
    private static func openPosition(_ scale: Scale) -> [FretNote] {
        (1...6).flatMap { string in
            (0...4).filter { fret in
                scale.contains(pitch(string: string, fret: fret)) && !(string == 3 && fret == 4)
            }
            .map { FretNote(string: string, fret: $0, finger: nil) }
        }
    }

    /// Position `number`: from the scale's `number`th note on the low E
    /// string, the next notes of the scale string by string, two per string
    /// for a pentatonic (the five boxes) and three for a seven-note scale.
    /// The blues is its minor pentatonic box with the flat fifth added.
    private static func box(_ scale: Scale, number: Int) -> [FretNote] {
        if scale.type == .blues {
            let pentatonic = box(Scale(key: scale.key, type: .minorPentatonic), number: number)
            let frets = pentatonic.map(\.fret)
            let range = (frets.min() ?? 0)...((frets.max() ?? 0) + 1)
            let blueNote = PitchClass(scale.key.value + 6)
            let added = (1...6).flatMap { string in
                range.filter { pitch(string: string, fret: $0) == blueNote }
                    .map { FretNote(string: string, fret: $0, finger: nil) }
            }
            return pentatonic + added
        }
        let perString = scale.type.intervals.count == 5 ? 2 : 3
        let degree = scale.pitchClasses[(number - 1) % scale.pitchClasses.count]
        let start = PitchClass(degree.value - openStrings[5]).value
        // The lowest octave the whole box fits in without an open string,
        // which belongs to the open position; a box starting at fret 12
        // reaches past fret 15, as it does on any real neck.
        let low = box(from: start, perString: perString, scale: scale)
        return low.allSatisfy { $0.fret >= 1 }
            ? low : box(from: start + 12, perString: perString, scale: scale)
    }

    private static func box(from start: Int, perString: Int, scale: Scale) -> [FretNote] {
        var midi = openStrings[5] + start
        var notes: [FretNote] = []
        for string in (1...6).reversed() {
            for _ in 0..<perString {
                notes.append(
                    FretNote(string: string, fret: midi - openStrings[string - 1], finger: nil))
                midi = nextNote(of: scale, above: midi)
            }
        }
        return notes
    }

    private static func nextNote(of scale: Scale, above midi: Int) -> Int {
        var next = midi + 1
        while !scale.contains(PitchClass(next)) { next += 1 }
        return next
    }
}

extension ScalePosition {
    fileprivate var number: Int? {
        if case .number(let number) = self { number } else { nil }
    }
}
