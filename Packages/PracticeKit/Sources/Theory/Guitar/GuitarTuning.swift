/// The tunings a song can be recorded in.
public enum GuitarTuning: String, CaseIterable, Sendable, Codable {
    case standard
    case halfStepDown
    case wholeStepDown
    case cSharpStandard
    case bStandard
    case dropD
    case dropCSharp
    case dropC
    case openG
    case openD
    case openE
    case openA
    case openC
    case dadgad

    /// How the tuning is named on screen.
    public var name: String {
        switch self {
        case .standard: "Standard"
        case .halfStepDown: "E♭ standard (half step down)"
        case .wholeStepDown: "D standard (whole step down)"
        case .cSharpStandard: "C♯ standard (step and a half down)"
        case .bStandard: "B standard (two and a half steps down)"
        case .dropD: "Drop D"
        case .dropCSharp: "Drop C♯ (D♭)"
        case .dropC: "Drop C"
        case .openG: "Open G"
        case .openD: "Open D"
        case .openE: "Open E"
        case .openA: "Open A"
        case .openC: "Open C"
        case .dadgad: "DADGAD"
        }
    }

    /// Each string's note as a MIDI number, low string first.
    public var midi: [Int] {
        switch self {
        case .standard: [40, 45, 50, 55, 59, 64]
        case .halfStepDown: [39, 44, 49, 54, 58, 63]
        case .wholeStepDown: [38, 43, 48, 53, 57, 62]
        case .cSharpStandard: [37, 42, 47, 52, 56, 61]
        case .bStandard: [35, 40, 45, 50, 54, 59]
        case .dropD: [38, 45, 50, 55, 59, 64]
        case .dropCSharp: [37, 44, 49, 54, 58, 63]
        case .dropC: [36, 43, 48, 53, 57, 62]
        case .openG: [38, 43, 50, 55, 59, 62]
        case .openD: [38, 45, 50, 54, 57, 62]
        case .openE: [40, 47, 52, 56, 59, 64]
        case .openA: [40, 45, 52, 57, 61, 64]
        case .openC: [36, 43, 48, 55, 60, 64]
        case .dadgad: [38, 45, 50, 55, 57, 62]
        }
    }

    /// Whether the tuning's notes are written in flats, as E♭ standard's
    /// are ("E♭ A♭ D♭ G♭ B♭ E♭"), and Drop C♯'s, which is E♭ standard with
    /// its low string dropped; in sharps otherwise.
    public var isWrittenInFlats: Bool {
        switch self {
        case .halfStepDown, .dropCSharp: true
        case .standard, .wholeStepDown, .cSharpStandard, .bStandard, .dropD, .dropC, .openG,
            .openD, .openE, .openA, .openC, .dadgad:
            false
        }
    }

    /// Each string's note name, low string first, spelled as the tuning
    /// is written.
    public var stringNames: [String] {
        midi.map { PitchClass($0).name(flats: isWrittenInFlats) }
    }

    /// Each string's name as tab writes it, low string first: its note,
    /// the top string's in lowercase when a lower string shares it, so the
    /// two E strings differ ("E A D G B e"), and when it is E, the high e
    /// of chord boxes, which Drop D keeps ("D A D G B e").
    public var tabNames: [String] {
        let notes = stringNames
        return notes.indices.map { index in
            let isTop = index == notes.count - 1
            let sharesName = notes[..<index].contains(notes[index])
            return isTop && (sharesName || notes[index] == "E")
                ? notes[index].lowercased() : notes[index]
        }
    }

    /// Semitones the whole guitar sits below standard when every string
    /// moves together, so that shifting the song makes standard tuning
    /// match; nil for drop and open tunings, which only retuning matches.
    public var offsetFromStandard: Int? {
        switch self {
        case .standard: 0
        case .halfStepDown: -1
        case .wholeStepDown: -2
        case .cSharpStandard: -3
        case .bStandard: -5
        default: nil
        }
    }

    /// How far a chord shape sounds from its name, in semitones: as far as
    /// the strings above the lowest sit from standard, the same on each
    /// (E♭ standard and Drop C♯ -1, Drop D 0). Nil for an open tuning,
    /// whose shapes are its own.
    public var shapesOffset: Int? { Self.shapesOffset(ofStrings: midi) }

    /// ``shapesOffset`` for six strings tuned to `midi`, low first, as a
    /// tab gives them; nil for another count of strings.
    public static func shapesOffset(ofStrings midi: [Int]) -> Int? {
        let standard = GuitarTuning.standard.midi
        guard midi.count == standard.count else { return nil }
        let offsets = Set(zip(midi.dropFirst(), standard.dropFirst()).map { $0 - $1 })
        return offsets.count == 1 ? offsets.first : nil
    }
}

/// Which capo fret makes a key easiest to play in open shapes, every fret
/// weighed alike, no capo among them.
public enum Capo {
    /// Open-shape keys, easiest first, by where each one's barre chords
    /// fall: G's only one, Bm, is its iii, which few songs play; D's, Bm,
    /// is its vi; C's, F, is its IV, which nearly every song plays; A's
    /// ii, iii and vi are barres; and E's V is one, with three more.
    private static let openMajors: [Int] = [7, 2, 0, 9, 4]  // G D C A E
    // Not Dm: its Gm and B♭ are barres, and capo 5 with Am shapes is the
    // teacher's advice for it.
    private static let openMinors: [Int] = [4, 9]  // Em Am
    /// The frets advice puts a capo on: none, and up to the 7th, past
    /// which a capo cramps the frets too much to help.
    public static let advisedFrets = 0...7

    /// The highest fret a move of the person's capo on `fret` asks for:
    /// the 7th (``advisedFrets``), or theirs where it sits higher, as
    /// they play up there already.
    public static func highestFret(withYoursOn fret: Int) -> Int {
        max(advisedFrets.upperBound, fret)
    }

    /// The capo fret (0 to 7) and shapes that make a song in `tonic` (major
    /// or minor) easiest, weighed as ``cost(ofFret:tonic:isMinor:)`` says;
    /// of two as easy, the lower. An open key needs no capo: one at best
    /// ties with it. A song in B♭ plays as G shapes with capo 3. Nil when
    /// no fret to 7 helps.
    public static func easiest(
        tonic: PitchClass, isMinor: Bool
    ) -> (fret: Int, shapes: PitchClass)? {
        let weighed = advisedFrets.compactMap { fret in
            cost(ofFret: fret, tonic: tonic, isMinor: isMinor).map { (fret: fret, cost: $0) }
        }
        return weighed.min { ($0.cost, $0.fret) < ($1.cost, $1.fret) }.map {
            ($0.fret, PitchClass(tonic.value - $0.fret))
        }
    }

    /// The capo fret to move to from `current`, the person's (0 for none),
    /// and its shapes, for a song in `tonic`. One rule for every move, on,
    /// off or along the neck: a move is offered only where its shapes rank
    /// as easy as the ones `current` gives or easier (any open ones, where
    /// those aren't), and it costs less (``cost(ofFret:tonic:isMinor:)``);
    /// of those, the easiest, and of two as easy, the lower. Shapes rank
    /// as easy only 12 frets apart, so a capo on 12 comes off. Up to the
    /// 7th fret, a teacher never moves a capo whose shapes rank easier:
    /// nil where no move is offered there. A song in A behind capo 2 plays
    /// G shapes, and a song in C behind capo 5 plays G shapes too, easier
    /// than C's with none. Past the 7th (``advisedFrets``), where a capo
    /// cramps the frets too much to help, a capo with no move offered goes
    /// to the easiest (``easiest(tonic:isMinor:)``): a song in F behind
    /// capo 10 plays G shapes, and is offered capo 3's D shapes. A song in
    /// C behind capo 10 plays D shapes: capo 5's G shapes are offered, as
    /// no capo's C shapes rank no easier.
    public static func easier(
        than current: Int, tonic: PitchClass, isMinor: Bool
    ) -> (fret: Int, shapes: PitchClass)? {
        let currentCost = cost(ofFret: current, tonic: tonic, isMinor: isMinor) ?? .max
        let moves = advisedFrets.compactMap { fret -> (fret: Int, cost: Int)? in
            guard shapes(onFret: fret, rankAsEasyAsOn: current, tonic: tonic, isMinor: isMinor),
                let cost = cost(ofFret: fret, tonic: tonic, isMinor: isMinor), cost < currentCost
            else { return nil }
            return (fret, cost)
        }
        let move = moves.min { ($0.cost, $0.fret) < ($1.cost, $1.fret) }.map {
            (fret: $0.fret, shapes: PitchClass(tonic.value - $0.fret))
        }
        guard move == nil, current > advisedFrets.upperBound else { return move }
        return easiest(tonic: tonic, isMinor: isMinor)
    }

    /// Whether a song in `tonic` plays shapes behind a capo on `fret` (0
    /// for none) that rank as easy as the ones a capo on `current` gives,
    /// or easier: open ones, no later among the open keys, or any open
    /// ones where those aren't.
    private static func shapes(
        onFret fret: Int, rankAsEasyAsOn current: Int, tonic: PitchClass, isMinor: Bool
    ) -> Bool {
        guard let moved = place(ofShapes: PitchClass(tonic.value - fret), isMinor: isMinor) else {
            return false
        }
        guard let kept = place(ofShapes: PitchClass(tonic.value - current), isMinor: isMinor)
        else { return true }
        return moved <= kept
    }

    /// How hard a song in `tonic` is to play behind a capo on `fret`, 0
    /// for none: its shapes' place among the open keys, easiest first,
    /// and for a capo, one to put it on and one for each fret up, where it
    /// cramps the frets more. Nil where the shapes aren't open ones.
    private static func cost(ofFret fret: Int, tonic: PitchClass, isMinor: Bool) -> Int? {
        guard let place = place(ofShapes: PitchClass(tonic.value - fret), isMinor: isMinor) else {
            return nil
        }
        return place + (fret == 0 ? 0 : 1 + fret)
    }

    /// The place of a key's shapes among the open keys, easiest first; nil
    /// where they aren't open ones.
    private static func place(ofShapes key: PitchClass, isMinor: Bool) -> Int? {
        (isMinor ? openMinors : openMajors).firstIndex(of: key.value)
    }
}

extension Capo {
    /// The capo fret to move to from `current`, the person's, and its open
    /// shapes named as a chord, for a song in `key` moved by `shift` on a
    /// guitar in `tuning`, as ``easier(than:tonic:isMinor:)`` offers it:
    /// nil where a capo up to the 7th fret is left where it is, or the
    /// tuning is an open one.
    public static func easier(
        than current: Int, for key: ModalScale, movedBy shift: KeyShift,
        in tuning: GuitarTuning = .standard
    ) -> (fret: Int, shapes: String)? {
        guard let tonic = shapesTonic(of: key, movedBy: shift, in: tuning),
            let advice = easier(than: current, tonic: tonic, isMinor: key.isMinor)
        else { return nil }
        return (advice.fret, advice.shapes.name(flats: false) + (key.isMinor ? "m" : ""))
    }

    /// The capo fret, and its open shapes named as a chord ("G", "Am"),
    /// that make a song in `key`, moved by `shift`, easiest on a guitar in
    /// `tuning`: a guitar tuned down plays shapes that sound lower. A mode
    /// is played as the major or minor of its home. Nil when no fret to 7
    /// helps, or on an open tuning, whose shapes are its own.
    public static func easiest(
        for key: ModalScale, movedBy shift: KeyShift, in tuning: GuitarTuning = .standard
    ) -> (fret: Int, shapes: String)? {
        guard let tonic = shapesTonic(of: key, movedBy: shift, in: tuning),
            let advice = easiest(tonic: tonic, isMinor: key.isMinor)
        else { return nil }
        return (advice.fret, advice.shapes.name(flats: false) + (key.isMinor ? "m" : ""))
    }

    /// The key whose standard shapes play a song in `key`, moved by
    /// `shift`, on a guitar in `tuning` with no capo; nil for an open
    /// tuning (``GuitarTuning/shapesOffset``).
    private static func shapesTonic(
        of key: ModalScale, movedBy shift: KeyShift, in tuning: GuitarTuning
    ) -> PitchClass? {
        tuning.shapesOffset.map { PitchClass(key.home.value + shift.semitones - $0) }
    }
}

extension GuitarTuning {
    /// Where `midi` is played lowest on the neck of a guitar so tuned, with
    /// a capo at `capo`, in words a novice can find: "the low E string,
    /// fret 3", "the open B string", "the B string at the capo", and
    /// behind a capo, counted from it too, as a player does: "the G
    /// string, fret 4 (2 above the capo)". The lower string wins a tie.
    /// Nil for a note below the lowest string or past 12 frets above the
    /// capo.
    public func place(ofNote midi: Int, capo: Int) -> String? {
        let places = self.midi.indices.compactMap { string -> (string: Int, fret: Int)? in
            let fret = midi - self.midi[string]
            return (capo...(capo + 12)).contains(fret) ? (string, fret) : nil
        }
        guard let lowest = places.min(by: { $0.fret < $1.fret }) else { return nil }
        let string = stringWords(lowest.string)
        if lowest.fret == 0 { return "the open \(string)" }
        if lowest.fret == capo { return "the \(string) at the capo" }
        let fromCapo = capo > 0 ? " (\(lowest.fret - capo) above the capo)" : ""
        return "the \(string), fret \(lowest.fret)\(fromCapo)"
    }

    /// What tuning a guitar from `start` to this tuning asks, string by
    /// string, in words a novice can follow: "tune your low E string down
    /// to D (2 frets lower)", or "tune every string down 1 fret" when all
    /// move alike. Nil when the two are the same.
    public func retuning(from start: GuitarTuning) -> String? {
        let moves = zip(midi, start.midi).map { $0 - $1 }
        guard moves.contains(where: { $0 != 0 }) else { return nil }
        if Set(moves).count == 1, let move = moves.first {
            return "tune every string \(move < 0 ? "down" : "up") \(Self.frets(abs(move)))"
        }
        let strings = moves.indices.filter { moves[$0] != 0 }.map { index in
            let move = moves[index]
            return "your \(start.stringWords(index)) \(move < 0 ? "down" : "up") to "
                + "\(stringNames[index]) (\(Self.frets(abs(move))) \(move < 0 ? "lower" : "higher"))"
        }
        let listed =
            strings.count > 1
            ? strings.dropLast().joined(separator: ", ") + " and " + (strings.last ?? "")
            : strings.joined()
        return "tune \(listed)"
    }

    /// "1 fret", "2 frets".
    private static func frets(_ count: Int) -> String {
        count == 1 ? "1 fret" : "\(count) frets"
    }

    /// "low E string", "A string", or "4th string (D)" for a string whose
    /// name another shares, low and high being the outer strings alone:
    /// open D's middle D, open G's second G.
    private func stringWords(_ index: Int) -> String {
        let names = stringNames
        let name = names[index]
        guard names.filter({ $0 == name }).count > 1 else { return "\(name) string" }
        if index == names.startIndex { return "low \(name) string" }
        if index == names.index(before: names.endIndex) { return "high \(name) string" }
        let ordinals = ["1st", "2nd", "3rd", "4th", "5th", "6th", "7th"]
        let number = names.count - index
        return "\(ordinals[min(number, ordinals.count) - 1]) string (\(name))"
    }
}
