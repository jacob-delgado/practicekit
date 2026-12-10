/// Where on the neck a scale is played: the open position, or one of five
/// positions up the neck.
public enum ScalePosition: Hashable, Sendable {
    /// Frets 0 to 4, with open strings: the first position.
    case open
    /// Positions 1 to 5: the pentatonic's five boxes, position 1 from the
    /// root on the low E string and each next one from the next note of
    /// the pentatonic; a seven-note scale's are its major or minor
    /// pentatonic's, with the two other notes added.
    case number(Int)

    /// Every scale's numbered positions, 1 to 5.
    public static let numbered = (1...5).map(ScalePosition.number)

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

    /// `scale`'s shapes up the neck, lowest first: the open position and
    /// the five numbered ones, the open position left out where a numbered
    /// one plays the same notes (F♯ major pentatonic's, which is its
    /// position 1), so no two are one shape.
    public static func shapes(of scale: Scale) -> [ScalePosition] {
        let open = places(of: scale, in: .open)
        let openIsABox = ScalePosition.numbered.contains { places(of: scale, in: $0) == open }
        return ((openIsABox ? [] : [.open]) + ScalePosition.numbered)
            .sorted { frets(of: scale, in: $0).lowerBound < frets(of: scale, in: $1).lowerBound }
    }

    /// Where `scale`'s notes in `position` are, string and fret.
    private static func places(of scale: Scale, in position: ScalePosition) -> Set<[Int]> {
        Set(notes(of: scale, in: position).inPosition.map { [$0.string, $0.fret] })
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
        let fingers =
            switch position {
            // One finger a fret from fret 1, whatever the scale has there.
            case .open:
                Dictionary(
                    uniqueKeysWithValues: fretted.filter { $0.fret > 0 }.map {
                        ([$0.string, $0.fret], $0.fret)
                    })
            case .number: handFingering(fretted)
            }
        let inPosition = fretted.map { note in
            FretNote(
                string: note.string, fret: note.fret, finger: fingers[[note.string, note.fret]],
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

    /// Which finger plays each note of a box, by string and fret: one
    /// finger a fret from where the hand is. The hand starts at the box's
    /// lowest fret and carries from string to string, low to high, moving
    /// back when a string's lowest note is behind the first finger and up
    /// when its highest is past the little finger, as box 3's B string
    /// asks. A string spanning two whole steps stretches from its lowest
    /// note: fingers 1, 2 and 4.
    private static func handFingering(_ notes: Set<FretNote>) -> [[Int]: Int] {
        var hand = notes.map(\.fret).min() ?? 1
        var fingers: [[Int]: Int] = [:]
        for string in (1...6).reversed() {
            let frets = notes.filter { $0.string == string }.map(\.fret).sorted()
            guard let lowest = frets.first, let highest = frets.last else { continue }
            let stretches = highest - lowest >= 4
            if stretches || lowest < hand {
                hand = lowest
            } else if highest > hand + 3 {
                hand = highest - 3
            }
            for fret in frets {
                fingers[[string, fret]] =
                    !stretches
                    ? fret - hand + 1
                    : fret == lowest ? 1 : fret == highest ? 4 : min(max(fret - lowest, 2), 3)
            }
        }
        return fingers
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

    /// Position `number`: box `number` of a pentatonic, from its
    /// `number`th note on the low E string, two notes a string. The blues
    /// is its minor pentatonic box with the flat fifth added; a seven-note
    /// scale is its major or minor pentatonic box with its two other notes.
    private static func box(_ scale: Scale, number: Int) -> [FretNote] {
        switch scale.type {
        case .majorPentatonic, .minorPentatonic: pentatonicBox(scale, number: number)
        case .blues: bluesBox(scale, number: number)
        case .major, .naturalMinor, .lydian, .mixolydian, .dorian, .phrygian:
            sevenNoteBox(scale, number: number)
        }
    }

    private static func pentatonicBox(_ scale: Scale, number: Int) -> [FretNote] {
        let degree = scale.pitchClasses[(number - 1) % scale.pitchClasses.count]
        let start = PitchClass(degree.value - openStrings[5]).value
        // The lowest octave the whole box fits in without an open string,
        // which belongs to the open position; a box starting at fret 12
        // reaches past fret 15, as it does on any real neck.
        let low = twoAString(from: start, scale: scale)
        return low.allSatisfy { $0.fret >= 1 } ? low : twoAString(from: start + 12, scale: scale)
    }

    private static func twoAString(from start: Int, scale: Scale) -> [FretNote] {
        var midi = openStrings[5] + start
        var notes: [FretNote] = []
        for string in (1...6).reversed() {
            for _ in 0..<2 {
                notes.append(
                    FretNote(string: string, fret: midi - openStrings[string - 1], finger: nil))
                midi = nextNote(of: scale, above: midi)
            }
        }
        return notes
    }

    private static func bluesBox(_ scale: Scale, number: Int) -> [FretNote] {
        let pentatonic = pentatonicBox(
            Scale(key: scale.key, type: .minorPentatonic), number: number)
        let frets = pentatonic.map(\.fret)
        let range = (frets.min() ?? 0)...((frets.max() ?? 0) + 1)
        let blueNote = PitchClass(scale.key.value + 6)
        let added = (1...6).flatMap { string in
            range.filter { pitch(string: string, fret: $0) == blueNote }
                .map { FretNote(string: string, fret: $0, finger: nil) }
        }
        return pentatonic + added
    }

    /// The pentatonic box with the scale's two other notes, every one from
    /// the box's lowest note to its highest, one finger a fret: in the box
    /// where it fits; else, for a mode, on the string where its major or
    /// minor has the note it changes, so one dot moves a fret; else the
    /// first finger reaching back a fret, or the little finger one up;
    /// never where it would stretch a string across five frets near the
    /// nut. A box at the nut that would still stretch there is played an
    /// octave up, in its shape, as box 4 of A minor is.
    private static func sevenNoteBox(_ scale: Scale, number: Int) -> [FretNote] {
        let low = sevenNoteBox(scale, number: number, raisedBy: 0)
        return low.contains(where: { stretchesNearTheNut($0, with: low) })
            ? sevenNoteBox(scale, number: number, raisedBy: 12) : low
    }

    private static func sevenNoteBox(
        _ scale: Scale, number: Int, raisedBy raise: Int
    )
        -> [FretNote]
    {
        let family: ScaleType = scale.type.isMinor ? .minorPentatonic : .majorPentatonic
        let box = pentatonicBox(Scale(key: scale.key, type: family), number: number).map {
            FretNote(string: $0.string, fret: $0.fret + raise, finger: nil)
        }
        let frets = box.map(\.fret)
        let pitches = Set(box.map { midi(string: $0.string, fret: $0.fret) })
        guard let lowest = frets.min(), let highest = frets.max(), let low = pitches.min(),
            let high = pitches.max()
        else { return box }
        let yardstick = scale.type.mode?.yardstick.scaleType.map {
            sevenNoteBox(Scale(key: scale.key, type: $0), number: number)
        }
        let missing = (low...high).filter {
            scale.contains(PitchClass($0)) && !pitches.contains($0)
        }
        return missing.reduce(into: box) { notes, note in
            let parent = yardstick.flatMap { parentString(of: note, in: $0, scale: scale) }
            let placed = notes
            let rank = { (place: FretNote) in
                (
                    stretchesNearTheNut(place, with: placed) ? 1 : 0,
                    preference(place, box: lowest...highest, parent: parent)
                )
            }
            let best = (1...6).map {
                FretNote(string: $0, fret: note - openStrings[$0 - 1], finger: nil)
            }
            .filter { (max(lowest - 1, 1)...highest + 1).contains($0.fret) }
            .min { rank($0) < rank($1) }
            if let best { notes.append(best) }
        }
    }

    /// Whether `place`, with `notes` on its string, spans five frets from
    /// below fret 5: frets 1 to 5 under one hand.
    private static func stretchesNearTheNut(_ place: FretNote, with notes: [FretNote]) -> Bool {
        let frets = notes.filter { $0.string == place.string }.map(\.fret) + [place.fret]
        guard let low = frets.min(), let high = frets.max() else { return false }
        return high - low >= 4 && low < 5
    }

    /// Where an added note sits best, lowest first: in the box, on the
    /// mode's parent string, a fret behind the box, a fret past it.
    private static func preference(
        _ place: FretNote, box: ClosedRange<Int>, parent: Int?
    ) -> Int {
        if box.contains(place.fret) {
            0
        } else if place.string == parent {
            1
        } else if place.fret < box.lowerBound {
            2
        } else {
            3
        }
    }

    /// The string where a mode's major or minor, `yardstick`, plays `note`
    /// or the note the mode changes into it: F for A Dorian's F♯.
    private static func parentString(of note: Int, in yardstick: [FretNote], scale: Scale) -> Int? {
        yardstick.first { place in
            let pitch = midi(string: place.string, fret: place.fret)
            return pitch == note || (abs(pitch - note) == 1 && !scale.contains(PitchClass(pitch)))
        }?.string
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

extension ScalePosition {
    /// The minor pentatonic box whose shape a major pentatonic plays in
    /// this position: position 1 is box 2's, as the major's home is its
    /// relative minor's second note. Nil for the open position.
    public var minorPentatonicBoxShape: Int? {
        guard case .number(let number) = self else { return nil }
        return number % 5 + 1
    }
}
