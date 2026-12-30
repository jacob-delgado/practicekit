/// A chord named against a key, with its numeral counted from the major
/// scale on the key's home note in every mode, as musicians count: C is
/// ♭VII in D major and D minor alike. Its root is written on the letter
/// the numeral counts, so its notes pair with the key's by letter.
public struct NamedChord: Equatable, Sendable {
    /// The chord.
    public let chord: Chord
    /// Its symbol, its root written on its numeral's letter: "B♭" (♭VI in
    /// D, never A♯), "E♭" (♭II), "D♯dim" (leading up to E); or as it
    /// sounds where that takes C♭, F♭, a double sharp or flat, or E♯ or B♯
    /// outside a diminished chord: "B" for ♭VI in E♭, which is C♭.
    public let name: String
    /// Its numeral: upper case for major, lower for minor, ° diminished,
    /// ø half-diminished, then any seventh: "♭VII", "V7", "iiø7".
    public let numeral: String
    /// Its notes, root first, by letter: "C♭", "E♭", "G♭".
    let notes: [String]
    /// How many letters above home its root is written.
    let steps: Int

    /// `chord` as `key` names it.
    public init(_ chord: Chord, in key: ModalScale) {
        self.init(chord, in: key, steps: key.letterSteps(ofRootOf: chord))
    }

    /// `chord` with its root written `steps` letters above `key`'s home.
    init(_ chord: Chord, in key: ModalScale, steps: Int) {
        self.chord = chord
        self.steps = steps
        let root = Spelling.name(chord.root, stepsAbove: key.notes[0], steps: steps)
        notes = Spelling.chord(root: root, quality: chord.quality)
        let keepsLetter = Self.isDiminished(chord) && ["E♯", "B♯"].contains(root)
        name = (keepsLetter ? root : Spelling.sounding(root)) + chord.quality.rawValue
        numeral = Self.numeral(chord, steps: steps, home: key.home)
    }

    /// The numeral without its seventh or added note: "V" for V7, the
    /// chord a "V of …" leads to.
    public var degreeNumeral: String { String(numeral.filter { "♭♯IViv°ø".contains($0) }) }

    private static func isDiminished(_ chord: Chord) -> Bool {
        [.diminished, .minor7Flat5].contains(chord.quality)
    }

    private static func numeral(_ chord: Chord, steps: Int, home: PitchClass) -> String {
        var offset = PitchClass(chord.root.value - home.value - major[steps]).value
        if offset > 6 { offset -= 12 }
        let accidental = String(repeating: offset < 0 ? "♭" : "♯", count: abs(offset))
        let roman = ["I", "II", "III", "IV", "V", "VI", "VII"][steps]
        let quality = chord.quality
        let isMinor = [.minor, .minor7, .diminished, .minor7Flat5].contains(quality)
        let mark: [ChordQuality: String] = [.diminished: "°", .minor7Flat5: "ø"]
        let added: [ChordQuality: String] = [
            .dominant7: "7", .minor7: "7", .minor7Flat5: "7", .major7: "maj7", .sixth: "6",
            .add9: "add9", .sus2: "sus2", .sus4: "sus4", .power: "5",
        ]
        return accidental + (isMinor ? roman.lowercased() : roman) + (mark[quality] ?? "")
            + (added[quality] ?? "")
    }

    /// The major scale's steps above home.
    static let major = [0, 2, 4, 5, 7, 9, 11]
}

/// A note a chord plays in place of the key's note on the same letter:
/// C for C♯ when a D major song plays C.
public struct NoteChange: Equatable, Sendable {
    /// The chord's note, with the note it sounds after one a guitarist
    /// reads otherwise: "C", "C♭ (played as B)".
    public let played: String
    /// The key's note it replaces: "C♯".
    public let instead: String
    /// How many frets higher it is than the key's: -1 a fret lower.
    public let frets: Int
    /// The chord's note as written: "C♭".
    let note: String
}

/// A chord of a song its key doesn't hold, and what it does there, as a
/// musician says it (docs/design.md, *The song's key*).
public struct OutsideChord: Equatable, Sendable {
    /// What an outside chord does in the song.
    public enum Role: Equatable, Sendable {
        /// A dominant leading a fifth down into a chord of the key, one a
        /// parallel mode lends it, or another that leads on: "V of V".
        case leads(to: NamedChord)
        /// A diminished chord a half step below or above the chord it
        /// passes into.
        case passing(into: NamedChord)
        /// Taken from a mode on the same home note: one a note from the
        /// key's, else the parallel major or minor, else the nearest that
        /// holds it. C from D Mixolydian in D major, F from D minor.
        case borrowed(from: Mode)
        /// None of those.
        case outside
    }

    /// The chord, named against the key.
    public let named: NamedChord
    /// What it does.
    public let role: Role
    /// Its notes the key doesn't have, each with the key's note it
    /// replaces, root first.
    public let changes: [NoteChange]
    let key: ModalScale

    init(named: NamedChord, role: Role, key: ModalScale) {
        self.named = named
        self.role = role
        self.key = key
        changes = named.notes.compactMap { note in
            guard let pitch = PitchClass(name: note), !key.pitches.contains(pitch),
                let instead = key.notes.first(where: {
                    Spelling.letter(of: $0) == Spelling.letter(of: note)
                }),
                let replaced = PitchClass(name: instead)
            else { return nil }
            var frets = PitchClass(pitch.value - replaced.value).value
            if frets > 6 { frets -= 12 }
            return NoteChange(
                played: Spelling.played(note), instead: instead, frets: frets, note: note)
        }
    }

    /// Its symbol, spelled from its numeral: "E♭".
    public var name: String { named.name }

    /// What it is, short: "C (♭VII), borrowed", "E7 (V of V)", "D♯dim
    /// (passing)", "E♭ (♭II), outside the key".
    public var label: String {
        switch role {
        case .leads(let target): "\(name) (V of \(target.degreeNumeral))"
        case .borrowed: "\(name) (\(named.numeral)), borrowed"
        case .passing: "\(name) (passing)"
        case .outside: "\(name) (\(named.numeral)), outside the key"
        }
    }
}

extension ModalScale {
    /// The chords of `progression`, in the order played and repeating
    /// from its end to its start, that the key doesn't hold, each once in
    /// the order it first sounds. Each is the first of these that fits:
    /// a dominant seventh, or a major chord on home or that no everyday
    /// mode on home holds, a fifth above the next chord, which isn't home
    /// or diminished and which the key or a parallel mode holds or which
    /// leads on itself ("V of V"); a diminished chord a half step from the
    /// next ("passing"); a chord a parallel mode holds ("borrowed"); else
    /// outside the key.
    public func outsideChords(of progression: [Chord]) -> [OutsideChord] {
        var found: [OutsideChord] = []
        for chord in progression
        where !holds(chord) && !found.contains(where: { $0.named.chord == chord }) {
            found.append(outsideChord(chord, in: progression))
        }
        return found
    }

    /// The modes a song's key is guessed among, brightest first, which
    /// lend it chords.
    private static let everydayModes: [Mode] = [.ionian, .mixolydian, .dorian, .aeolian]

    /// The chords that follow `chord`, skipping repeats of it, each once in
    /// the order first heard, so a long song's chain of dominants is
    /// followed once per chord, not once per bar.
    private static func chords(after chord: Chord, in progression: [Chord]) -> [Chord] {
        var next: [Chord] = []
        for index in progression.indices where progression[index] == chord {
            let following = (1..<progression.count).lazy
                .map { progression[(index + $0) % progression.count] }.first { $0 != chord }
            if let following, !next.contains(following) { next.append(following) }
        }
        return next
    }

    private func outsideChord(_ chord: Chord, in progression: [Chord]) -> OutsideChord {
        let next = Self.chords(after: chord, in: progression)
        if let target = next.first(where: { leads(chord, into: $0, in: progression) }) {
            return leading(chord, into: NamedChord(target, in: self))
        }
        if [.diminished, .minor7Flat5].contains(chord.quality),
            let target = next.first(where: { abs(halfSteps(from: chord, to: $0)) == 1 })
        {
            return passing(chord, into: NamedChord(target, in: self))
        }
        let role = borrowingMode(for: chord).map(OutsideChord.Role.borrowed)
        return OutsideChord(named: NamedChord(chord, in: self), role: role ?? .outside, key: self)
    }

    /// `chord` leading into `target`, its root on the key's letter where
    /// the key has the note (G♭7 into B in D♭), else written a fifth above
    /// `target`'s as shown: F♯7 into Bm, and into B, not C♭, in E♭.
    private func leading(_ chord: Chord, into target: NamedChord) -> OutsideChord {
        let shown = (Spelling.letter(of: target.name) - Spelling.letter(of: notes[0]) + 7) % 7
        let steps = pitches.firstIndex(of: chord.root) ?? (shown + 4) % 7
        return OutsideChord(
            named: NamedChord(chord, in: self, steps: steps), role: .leads(to: target), key: self)
    }

    /// `chord` passing into `target`, on the key's letter where the key has
    /// the note, the letter next to `target`'s, or `target`'s own, whichever
    /// reads easiest, E♯ and B♯ counted, the first of equals: Bdim into B♭
    /// in D, D♯dim into Em and Fdim into Em, F♯m7♭5 into F in A minor.
    private func passing(_ chord: Chord, into target: NamedChord) -> OutsideChord {
        let beside = (target.steps - halfSteps(from: chord, to: target.chord) + 7) % 7
        let choices = [pitches.firstIndex(of: chord.root), beside, target.steps].compactMap(\.self)
        let steps =
            Spelling.leastAwkward(
                choices, for: chord, homeName: notes[0], odd: ["C♭", "F♭", "E♯", "B♯"]) ?? beside
        return OutsideChord(
            named: NamedChord(chord, in: self, steps: steps), role: .passing(into: target),
            key: self)
    }

    /// Whether `chord` resolves down a fifth into `target`, a chord of
    /// `progression` other than home or a diminished one, which the key or
    /// a parallel mode holds or which leads on itself, as dominants chain
    /// (E7 A7 D7 G7 in C). `visited` stops a ring of them.
    private func leads(
        _ chord: Chord, into target: Chord, in progression: [Chord], visited: Set<Chord> = []
    ) -> Bool {
        let leadsDown =
            chord.quality == .dominant7
            || (chord.quality == .major
                && (chord.root == home
                    || nearestMode(holding: chord, among: Self.everydayModes) == nil))
        guard leadsDown, chord.root == PitchClass(target.root.value + 7), target.root != home,
            ![.diminished, .minor7Flat5].contains(target.quality), !visited.contains(target)
        else { return false }
        return holds(target) || nearestMode(holding: target, among: lendingModes) != nil
            || Self.chords(after: target, in: progression).contains {
                leads(target, into: $0, in: progression, visited: visited.union([chord]))
            }
    }

    /// The half steps from `chord`'s root up to `target`'s, -6 to 5.
    private func halfSteps(from chord: Chord, to target: Chord) -> Int {
        let up = PitchClass(target.root.value - chord.root.value).value
        return up > 5 ? up - 12 : up
    }

    /// The modes on the same home note that lend the key chords, brightest
    /// first: the everyday four, and any other a note from it, as Lydian is
    /// from major and Phrygian from minor.
    private var lendingModes: [Mode] {
        Mode.allCases.filter {
            $0 != .locrian && (Self.everydayModes.contains($0) || notesChanged(to: $0) == 1)
        }
    }

    /// The mode a teacher would say lends `chord`: of those that hold it,
    /// one a note from the key's, the brighter on a tie; else the parallel
    /// major or minor; else the nearest.
    private func borrowingMode(for chord: Chord) -> Mode? {
        let lending = lendingModes.filter {
            $0 != mode && ModalScale(home: home, mode: $0).hasEveryNote(of: chord)
        }
        let parallel: Mode = mode.yardstick == .ionian ? .aeolian : .ionian
        return lending.first { notesChanged(to: $0) == 1 }
            ?? (lending.contains(parallel) ? parallel : nil)
            ?? nearestMode(holding: chord, among: lending)
    }

    /// The mode of `modes` other than this one, differing from it in
    /// fewest notes, whose scale has every note of `chord`; the brighter
    /// on a tie.
    private func nearestMode(holding chord: Chord, among modes: [Mode]) -> Mode? {
        modes.filter { $0 != mode && ModalScale(home: home, mode: $0).hasEveryNote(of: chord) }
            .min { notesChanged(to: $0) < notesChanged(to: $1) }
    }

    /// Whether the scale has every note of `chord`, with none of
    /// ``holds(_:)``'s allowance for minor's raised seventh.
    func hasEveryNote(of chord: Chord) -> Bool {
        Set(pitches).isSuperset(of: chord.pitches)
    }

    /// How many of its notes the mode on the same home note changes.
    func notesChanged(to other: Mode) -> Int {
        Set(pitches).subtracting(ModalScale(home: home, mode: other).pitches).count
    }

    /// How many letters above home the root of `chord` is written: its
    /// own letter where the scale has it, else by its degree.
    func letterSteps(ofRootOf chord: Chord) -> Int {
        pitches.firstIndex(of: chord.root)
            ?? Spelling.letterSteps(ofRootOf: chord, home: home, homeName: notes[0])
    }
}
