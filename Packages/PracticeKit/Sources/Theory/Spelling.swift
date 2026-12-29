/// Spelling notes by letter, the way music is written: each scale degree
/// and chord tone takes the next letter name, then whatever sharp or flat
/// makes the pitch right. So F♯ major's seventh note is E♯, not F, and
/// F♯ minor is F♯ A C♯, not G♭ A B♭.
public enum Spelling {
    private static let letters = ["C", "D", "E", "F", "G", "A", "B"]
    private static let naturals = [0, 2, 4, 5, 7, 9, 11]

    /// `text` as VoiceOver should say it, its sharps, flats and naturals
    /// in words, which the symbols leave to however a voice reads them:
    /// "B♭ major" is "B flat major", "♭VII: F" is "flat VII: F".
    public static func spoken(_ text: String) -> String {
        let words: [Character: String] = [
            "♭": "flat", "♯": "sharp", "♮": "natural", "𝄫": "double flat", "𝄪": "double sharp",
        ]
        let spaced = text.map { words[$0].map { " \($0) " } ?? String($0) }.joined()
        let tidy = spaced.split(separator: " ").joined(separator: " ")
        return [",", ":", ".", ")", ";"].reduce(tidy) { $0.replacing(" " + $1, with: $1) }
            .replacing("( ", with: "(")
    }

    /// A chord as VoiceOver should say it, its root as `symbol` writes
    /// it: "A minor", "F sharp diminished", and a slash chord's bass after
    /// "over": "F major over G".
    public static func spoken(chord: Chord, as symbol: String) -> String {
        let parts = symbol.split(separator: "/", maxSplits: 1).map(String.init)
        let name = parts.first ?? symbol
        let root = String(name.dropLast(chord.quality.rawValue.count))
        let bass = parts.count == 2 ? " over \(parts[1])" : ""
        return spoken("\(root) \(chord.quality.spokenName)\(bass)")
    }

    /// A roman numeral as the degree said aloud: "♭VII" is "flat 7". Its
    /// quality is the chord's to say, so "vii°" is "7".
    public static func spoken(numeral: String) -> String {
        let accidental = numeral.prefix { "♭♯".contains($0) }
        let roman = numeral.dropFirst(accidental.count).prefix { "IViv".contains($0) }
        let degrees = ["I": 1, "II": 2, "III": 3, "IV": 4, "V": 5, "VI": 6, "VII": 7]
        guard let degree = degrees[roman.uppercased()] else { return spoken(numeral) }
        return spoken("\(accidental)\(degree)")
    }

    /// Whether `name` has a double sharp or flat: "F𝄪", "B𝄫".
    public static func isDouble(_ name: String) -> Bool {
        name.contains("𝄪") || name.contains("𝄫")
    }

    /// The letter index (C is 0) of a note name such as "F♯".
    static func letter(of name: String) -> Int {
        letters.firstIndex(of: String(name.prefix(1))) ?? 0
    }

    /// `pitch` written on the letter `steps` letters above `from`'s letter.
    public static func name(_ pitch: PitchClass, stepsAbove from: String, steps: Int) -> String {
        let letter = (Self.letter(of: from) + steps) % 7
        var offset = (pitch.value - naturals[letter]) % 12
        if offset > 6 { offset -= 12 }
        if offset < -6 { offset += 12 }
        let accidental =
            switch offset {
            case 1: "♯"
            case 2: "𝄪"
            case -1: "♭"
            case -2: "𝄫"
            default: ""
            }
        return letters[letter] + accidental
    }

    /// A note named by its degree against the major scale on `home`
    /// (written `homeName`): the scale's own letter where it has the note,
    /// G♯ in A minor; else ♭2, ♭3, ♭6 or ♭7, as rock's borrowed chords are
    /// written (B♭ in G, not A♯), or ♯4. Never C♭, F♭, E♯ or B♯, which only
    /// a key's own scale writes: B, not C♭, in E♭. Nil where that takes a
    /// double sharp or flat.
    public static func degreeName(
        _ pitch: PitchClass, home: PitchClass, homeName: String
    ) -> String? {
        degreeName(pitch, home: home, homeName: homeName, steps: flatDegreeSteps)
            .map(plainLetter)
    }

    /// The root of `chord` named by its degree, as ``degreeName(_:home:homeName:)``
    /// names a note, except on the flat fifth and for a diminished chord
    /// (``letterSteps(ofRootOf:home:homeName:)``): B♭ in E, not A♯; C♯dim,
    /// not D♭dim, in C; E♯dim, not Fdim, in B.
    public static func degreeName(
        ofRootOf chord: Chord, home: PitchClass, homeName: String
    ) -> String? {
        let steps = letterSteps(ofRootOf: chord, home: home, homeName: homeName)
        let written = name(chord.root, stepsAbove: homeName, steps: steps)
        guard !isDouble(written) else { return nil }
        return isDiminished(chord) ? written : plainLetter(written)
    }

    /// How many letters above home (written `homeName`) the root of
    /// `chord`, off the major scale on home, is written: ♭2, ♭3, ♭6 or ♭7
    /// as rock's borrowed chords are; on the tritone ♯4 for a minor chord,
    /// which leads up to the 5th, else ♭5, as the blues writes its
    /// dominants (B♭7 into A in E); and a diminished chord raised, as it
    /// leads up to the note above: ♯1, ♯2, ♯4, ♯5, ♯6. Where that takes a
    /// double sharp or flat, the other way; for any but a minor chord,
    /// also where it takes C♭ or F♭: G, not A𝄫, in D♭; F♯7, not G♭7, in C;
    /// D, not C𝄪, for a diminished chord in E.
    static func letterSteps(ofRootOf chord: Chord, home: PitchClass, homeName: String) -> Int {
        let offset = PitchClass(chord.root.value - home.value).value
        if offset == 6, [.minor, .minor7].contains(chord.quality) {
            let raised = Spelling.chord(
                root: name(chord.root, stepsAbove: homeName, steps: 3), quality: chord.quality)
            return raised.contains(where: isDouble) ? 4 : 3
        }
        let choices =
            if isDiminished(chord) {
                [sharpDegreeSteps[offset], flatDegreeSteps[offset]]
            } else if offset == 6 {
                [4, 3]
            } else {
                [flatDegreeSteps[offset]]
            }
        return leastAwkward(choices, for: chord, homeName: homeName) ?? flatDegreeSteps[offset]
    }

    /// Of `choices`, letters above home (written `homeName`), the one that
    /// writes `chord` easiest to read, the first of equals: fewest double
    /// sharps or flats, counted two each, and notes of `odd`, one each, by
    /// default C♭ and F♭, and for any but a diminished chord, which keeps
    /// them, E♯ and B♯. Never one whose letter can't reach the root with a
    /// sharp or flat or two; nil without one.
    static func leastAwkward(
        _ choices: [Int], for chord: Chord, homeName: String, odd: Set<String>? = nil
    ) -> Int? {
        let odd = odd ?? (isDiminished(chord) ? ["C♭", "F♭"] : ["C♭", "F♭", "E♯", "B♯"])
        let readable = choices.filter { steps in
            var offset = (chord.root.value - naturals[(letter(of: homeName) + steps) % 7]) % 12
            if offset > 6 { offset -= 12 }
            if offset < -6 { offset += 12 }
            return abs(offset) <= 2
        }
        let awkwardness = { (steps: Int) in
            let root = name(chord.root, stepsAbove: homeName, steps: steps)
            return Spelling.chord(root: root, quality: chord.quality).reduce(0) { count, note in
                count + (isDouble(note) ? 2 : odd.contains(note) ? 1 : 0)
            }
        }
        return readable.min { awkwardness($0) < awkwardness($1) }
    }

    private static func isDiminished(_ chord: Chord) -> Bool {
        [.diminished, .minor7Flat5].contains(chord.quality)
    }

    /// `written` as a guitarist reads it: C♭, F♭, E♯, B♯ and a double
    /// sharp or flat as the note it sounds ("B" for C♭, "G" for F𝄪), any
    /// other as written.
    public static func sounding(_ written: String) -> String {
        guard isDouble(written) || ["C♭", "F♭", "E♯", "B♯"].contains(written),
            let pitch = PitchClass(name: written)
        else { return written }
        return pitch.name(flats: written.contains("♭") || written.contains("𝄫"))
    }

    /// The note or chord a guitarist plays for `written`, whose root is on
    /// a letter with no fret of its own: C♭, F♭, E♯, B♯, or a double sharp
    /// or flat. "F" for "E♯", "Bm" for "C♭m", "F♯" for "E𝄪"; nil for any
    /// other, "B♭" or "F♯m", which a guitarist finds as written.
    public static func playedAs(_ written: String) -> String? {
        let root = written.prefix(1) + written.dropFirst().prefix { "♯♭𝄪𝄫".contains($0) }
        let plain = sounding(String(root))
        return plain == root ? nil : plain + written.dropFirst(root.count)
    }

    /// `written`, a note or a chord, with where it is played after it when
    /// its root has no fret of its own (``playedAs(_:)``): "E♯ (played as
    /// F)", "F𝄪 (played as G)", "C♭m (played as Bm)"; any other as written.
    /// Lesson 1 teaches that nothing sits between E and F, so a novice
    /// reading E♯ looks for a fret that isn't there.
    public static func played(_ written: String) -> String {
        playedAs(written).map { "\(written) (played as \($0))" } ?? written
    }

    /// The chord `symbol` as a sentence names it, where it is played after
    /// it: "C♭ chord (played as B)", "Am chord".
    public static func played(chord symbol: String) -> String {
        playedAs(symbol).map { "\(symbol) chord (played as \($0))" } ?? "\(symbol) chord"
    }

    /// Where each of `notes` with no fret of its own is played, for after a
    /// list of them, as a gloss on each would break the list up: "C♭
    /// played as B, F♭ played as E"; nil when each has its own.
    public static func playedNotes(in notes: [String]) -> String? {
        let odd = notes.compactMap { note in playedAs(note).map { "\(note) played as \($0)" } }
        return odd.isEmpty ? nil : odd.joined(separator: ", ")
    }

    /// The letters above home each semitone is written on: ♭2, ♭3, ♯4,
    /// ♭6, ♭7 between the major scale's notes.
    private static let flatDegreeSteps = [0, 1, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6]
    /// The same, raised: ♯1, ♯2, ♯4, ♯5, ♯6.
    private static let sharpDegreeSteps = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6]

    private static func degreeName(
        _ pitch: PitchClass, home: PitchClass, homeName: String, steps: [Int]
    ) -> String? {
        let offset = PitchClass(pitch.value - home.value).value
        let written = name(pitch, stepsAbove: homeName, steps: steps[offset])
        return isDouble(written) ? nil : written
    }

    /// C♭, F♭, E♯ and B♯ as the white keys they sound.
    private static func plainLetter(_ written: String) -> String {
        ["C♭": "B", "F♭": "E", "E♯": "F", "B♯": "C"][written] ?? written
    }

    /// The notes of `quality` on the root named `root`, by letter: a second
    /// (or ninth) is one letter up, a third two, a fourth three, a fifth
    /// four, a sixth five, a seventh six.
    public static func chord(root: String, quality: ChordQuality) -> [String] {
        guard let pitch = PitchClass(name: root) else { return [] }
        let chord = Chord(root: pitch, quality: quality)
        let steps: [Int: Int] = [0: 0, 2: 1, 3: 2, 4: 2, 5: 3, 6: 4, 7: 4, 9: 5, 10: 6, 11: 6]
        return chord.intervals.sorted().map { interval in
            name(PitchClass(pitch.value + interval), stepsAbove: root, steps: steps[interval] ?? 0)
        }
    }
}

extension Key {
    /// The tonic's name as the key is written: F♯ in F♯ major, D♭ in D♭,
    /// G♭ in G♭.
    public var tonicName: String {
        spelling ?? tonic.name(flats: [1, 3, 5, 8, 10].contains(tonic.value))
    }

    /// The seven notes of the scale, spelled by letter.
    public var spelledScale: [String] {
        Scale(key: tonic, type: .major).pitchClasses.enumerated().map { degree, pitch in
            Spelling.name(pitch, stepsAbove: tonicName, steps: degree)
        }
    }
}

extension Key {
    /// The sharps or flats of its signature, in the order they are written:
    /// F♯ C♯ G♯ D♯ A♯ E♯ B♯, or B♭ E♭ A♭ D♭ G♭ C♭ F♭.
    public var signature: [String] {
        let marked = spelledScale.filter { $0.contains("♯") || $0.contains("♭") }
        let order = Array(marked.contains { $0.contains("♯") } ? "FCGDAEB" : "BEADGCF")
        let rank = { (note: String) in order.firstIndex(of: note.first ?? "C") ?? 0 }
        return marked.sorted { rank($0) < rank($1) }
    }
}

extension Key {
    /// Its signature in words, its sharps or flats named in order: "1 sharp:
    /// F♯", "2 flats: B♭, E♭", "No sharps or flats".
    public var signatureName: String {
        let marks = signature
        guard let first = marks.first else { return "No sharps or flats" }
        let kind = first.contains("♭") ? "flat" : "sharp"
        return
            "\(marks.count) \(kind)\(marks.count == 1 ? "" : "s"): \(marks.joined(separator: ", "))"
    }

    /// ``signatureName`` with each sharp or flat on a letter with no fret
    /// of its own saying where it is played: "6 sharps: F♯, C♯, G♯, D♯,
    /// A♯, E♯ (played as F)".
    public var signatureNameAsPlayed: String {
        guard let first = signature.first else { return signatureName }
        let kind = first.contains("♭") ? "flat" : "sharp"
        let marks = signature.map { Spelling.played($0) }.joined(separator: ", ")
        return "\(signature.count) \(kind)\(signature.count == 1 ? "" : "s"): \(marks)"
    }
}

extension Scale {
    /// Its notes spelled by letter, home first as its name writes it. The
    /// blues' blue note is the flat fifth (E♭ in A) unless that needs C♭,
    /// F♭ or a double flat; then it is the sharp fourth (B in F).
    public var notes: [String] {
        if let mode = type.mode { return ModalScale(home: key, mode: mode).notes }
        let home = key.name(flats: type.flatRoots.contains(key.value))
        let seven = (type.isMinor ? ScaleType.naturalMinor : .major).intervals.enumerated().map {
            Spelling.name(PitchClass(key.value + $1), stepsAbove: home, steps: $0)
        }
        switch type {
        case .majorPentatonic: return [0, 1, 2, 4, 5].map { seven[$0] }
        case .minorPentatonic: return [0, 2, 3, 4, 6].map { seven[$0] }
        case .blues:
            return [seven[0], seven[2], seven[3], blueNote(home: home), seven[4], seven[6]]
        default: return seven
        }
    }

    /// Each note's degree against major on the same home, read from its
    /// letter: "♭3" in minor, "♭5" for A blues' E♭ but "♯4" for F blues' B.
    public var degrees: [String] {
        let home = notes.first.map(Spelling.letter) ?? 0
        let major = ScaleType.major.intervals
        return zip(notes, type.intervals).map { note, interval in
            let steps = (Spelling.letter(of: note) - home + 7) % 7
            let offset = (interval - major[steps] + 18) % 12 - 6
            let mark =
                switch offset {
                case 1: "♯"
                case 2: "𝄪"
                case -1: "♭"
                case -2: "𝄫"
                default: ""
                }
            return mark + String(steps + 1)
        }
    }

    private func blueNote(home: String) -> String {
        let pitch = PitchClass(key.value + 6)
        let flatFifth = Spelling.name(pitch, stepsAbove: home, steps: 4)
        let awkward = ["C♭", "F♭"].contains(flatFifth) || flatFifth.contains("𝄫")
        return awkward ? Spelling.name(pitch, stepsAbove: home, steps: 3) : flatFifth
    }
}

extension Scale {
    /// Why a scale on a black key is written as it is, by its key's sharps
    /// or flats, as a mode says it (``ModeGuide/respelling(of:)``): "Written
    /// C♯, not D♭: D♭ minor would need a double flat.", "Written G♯, not
    /// A♭: G♯ minor has 5 sharps, A♭ minor 7 flats." When both need as
    /// many, the other name is offered. None on a white key.
    public var respelling: String? {
        if let mode = type.mode {
            return ModeGuide.respelling(of: ModalScale(home: key, mode: mode))
        }
        let quality = type.isMinor ? "minor" : "major"
        return ModeGuide.respelling(
            of: ModalScale(home: key, mode: type.isMinor ? .aeolian : .ionian),
            named: { "\($0) \(type.name)" }, counted: { "\($0) \(quality)" })
    }
}
