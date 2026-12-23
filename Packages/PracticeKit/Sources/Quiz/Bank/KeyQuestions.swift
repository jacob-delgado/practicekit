import PracticeVocabulary
import Theory

/// Keys and scales: which notes a key has, its signature, its degrees,
/// minor and pentatonic scales, and at the top, enharmonic keys, the blues
/// scale and the modes.
///
/// - Beginner: C, G and F major's notes.
/// - Developing: keys with up to two sharps or flats, their notes and signatures.
/// - Intermediate: keys with three or four; tonic and dominant of every key;
///   relative natural minors.
/// - Advanced: all fifteen signatures; degree names; minor keys; pentatonics.
/// - Expert: keys written either way; the blues scale; the modes.
extension QuizBank {
    static var keyQuestions: [QuizQuestion] {
        scaleNotes + inKey + signatures + tonicAndDominant + relativeMinorScales
            + degreeQuestions + pentatonics + enharmonicKeys + blues + modes
    }

    private static func rank(forAccidentals count: Int) -> QuizRank {
        switch abs(count) {
        case 0...2: .developing
        case 3...4: .intermediate
        default: .advanced
        }
    }

    /// `notes` with one degree moved a half step on its own letter, for
    /// each (degree, shift): the nearby scales a student might give.
    /// A major scale's are Mixolydian (♭7), Lydian (♯4) and a minor third;
    /// a natural minor's are harmonic minor (♯7), Dorian (♯6) and a major
    /// third. Where one would need a double sharp or flat, or name a pitch
    /// the scale already has, another note but home moves instead, as either
    /// is ruled out on sight: G♭ major's B♭ lowered is B𝄫, raised it is B,
    /// which C♭ already is.
    static func misspelled(_ notes: [String], moving changes: [(Int, Int)]) -> [String] {
        let pitches = Set(notes.compactMap { PitchClass(name: $0) })
        let instead = [1, 4, 5, 3, 2, 6].flatMap { [($0, -1), ($0, 1)] }
        var scales: [String] = []
        for (degree, shift) in changes + instead where scales.count < changes.count {
            let note = moved(notes[degree], by: shift)
            guard !Spelling.isDouble(note), let pitch = PitchClass(name: note),
                !pitches.contains(pitch)
            else { continue }
            var changed = notes
            changed[degree] = note
            let scale = changed.joined(separator: " ")
            if !scales.contains(scale) { scales.append(scale) }
        }
        return scales
    }

    /// `note` a half step up or down, on the same letter: "B♭" by -1 is
    /// "B𝄫", by 1 "B".
    private static func moved(_ note: String, by shift: Int) -> String {
        let pitch = PitchClass(name: note) ?? PitchClass(0)
        return Spelling.name(PitchClass(pitch.value + shift), stepsAbove: note, steps: 0)
    }

    static let majorNearby = [(6, -1), (3, 1), (2, -1)]
    static let minorNearby = [(6, 1), (5, 1), (2, 1)]

    private static var scaleNotes: [QuizQuestion] {
        Key.all.map { key in
            let notes = key.spelledScale
            let rank: QuizRank =
                ["C", "G", "F"].contains(key.tonicName)
                ? .beginner : rank(forAccidentals: key.accidentals)
            let answer = notes.joined(separator: " ")
            return QuizQuestion(
                id: "keys.scale.\(key.tonicName)", topic: .keysAndScales, rank: rank,
                prompt: "Which notes are in the \(key.name) scale?", answer: answer,
                others: misspelled(notes, moving: majorNearby),
                explanation:
                    "\(key.name) has \(signatureText(key)), so its notes are \(answer). Each letter appears once.",
                cardID: "majorScales-\(key.name)")
        }
    }

    /// "1 sharp: F♯", "No sharps or flats".
    static func signatureText(_ key: Key) -> String {
        let count = abs(key.accidentals)
        guard count > 0 else { return "no sharps or flats" }
        let order = key.usesFlats ? flatOrder : sharpOrder
        let kind = key.usesFlats ? "flat" : "sharp"
        return
            "\(count) \(kind)\(count == 1 ? "" : "s") (\(order.prefix(count).joined(separator: ", ")))"
    }

    /// Which order the key's sharps or flats are added in.
    static func orderNote(_ key: Key) -> String {
        switch key.accidentals {
        case 0: "It's the key at the top of the circle, with nothing added."
        case 1...: "Sharps are always added in the order F♯ C♯ G♯ D♯ A♯ E♯ B♯."
        default: "Flats are always added in the order B♭ E♭ A♭ D♭ G♭ C♭ F♭."
        }
    }

    static let sharpOrder = ["F♯", "C♯", "G♯", "D♯", "A♯", "E♯", "B♯"]
    static let flatOrder = ["B♭", "E♭", "A♭", "D♭", "G♭", "C♭", "F♭"]

    /// True/False: is this note in the C, G or F major scale? A note that
    /// isn't shares its letter with one that is: F♯ for C major's F.
    private static var inKey: [QuizQuestion] {
        let statements = [
            Claim("G", "F♯", true), Claim("G", "F", false), Claim("G", "C", true),
            Claim("F", "B♭", true), Claim("F", "B", false), Claim("F", "E", true),
            Claim("C", "C♯", false), Claim("C", "B", true), Claim("C", "F♯", false),
            Claim("G", "B♭", false),
        ]
        return statements.compactMap { claim -> QuizQuestion? in
            let (tonic, note, isTrue) = (claim.first, claim.second, claim.isTrue)
            guard let key = Key(named: tonic) else { return nil }
            let scale = key.spelledScale
            let sameLetter = scale.first { $0.first == note.first } ?? ""
            return QuizQuestion(
                id: "keys.inKey.\(tonic).\(note)", topic: .keysAndScales, rank: .beginner,
                statement: "\(note) is in the \(key.name) scale.", isTrue: isTrue,
                explanation: "The \(key.name) scale is \(scale.joined(separator: " "))"
                    + (isTrue ? ", so \(note) is in it." : ": it has \(sameLetter), not \(note).")
            )
        }
    }

    private static var signatures: [QuizQuestion] {
        Key.all.map { key in
            let answer = signatureText(key).capitalizedFirst
            let pool = Key.all.filter { $0 != key }.sorted {
                abs($0.accidentals - key.accidentals) < abs($1.accidentals - key.accidentals)
            }
            .map { signatureText($0).capitalizedFirst }
            return QuizQuestion(
                id: "keys.signature.\(key.tonicName)", topic: .keysAndScales,
                rank: rank(forAccidentals: key.accidentals),
                prompt: "What is the key signature of \(key.name)?", answer: answer,
                others: others(answer, from: pool),
                explanation: "\(key.name) has \(signatureText(key)). " + orderNote(key),
                cardID: "keySignatures-\(key.name)")
        }
    }

    private static var tonicAndDominant: [QuizQuestion] {
        Key.circle.map { key in
            let notes = key.spelledScale
            return QuizQuestion(
                id: "keys.dominant.\(key.tonicName)", topic: .keysAndScales, rank: .intermediate,
                prompt: "What is the dominant (the 5th note) of \(key.name)?", answer: notes[4],
                others: [notes[3], notes[5], notes[2]],
                explanation:
                    "Count up \(key.name): \(notes.joined(separator: " ")). The 5th note, \(notes[4]), is the dominant; it pulls back home to \(notes[0])."
            )
        }
    }

    /// A key's relative minor, spelled from the major scale's 6th note.
    static func naturalMinor(of key: Key) -> [String] {
        let notes = key.spelledScale
        return Array(notes[5...] + notes[..<5])
    }

    private static var relativeMinorScales: [QuizQuestion] {
        Key.all.map { key in
            let minor = naturalMinor(of: key)
            let answer = minor.joined(separator: " ")
            let rank: QuizRank = abs(key.accidentals) <= 4 ? .intermediate : .advanced
            return QuizQuestion(
                id: "keys.minorScale.\(minor[0])", topic: .keysAndScales, rank: rank,
                prompt: "Which notes are in \(minor[0]) natural minor?", answer: answer,
                others: misspelled(minor, moving: minorNearby),
                explanation:
                    "\(minor[0]) minor is the relative minor of \(key.name): the same notes, \(answer), starting on \(key.name)'s 6th note."
            )
        }
    }

    private static let degreeNames = [
        "tonic", "supertonic", "mediant", "subdominant", "dominant", "submediant", "leading tone",
    ]

    private static var degreeQuestions: [QuizQuestion] {
        Key.circle.enumerated().map { index, key in
            let degree = [1, 2, 3, 5, 6][index % 5]
            let notes = key.spelledScale
            let name = degreeNames[degree]
            return QuizQuestion(
                id: "keys.degree.\(key.tonicName).\(degree + 1)", topic: .keysAndScales,
                rank: .advanced, prompt: "In \(key.name), which note is the \(name)?",
                answer: notes[degree],
                others: [
                    notes[(degree + 1) % 7], notes[(degree + 6) % 7], notes[(degree + 2) % 7],
                ],
                explanation:
                    "The \(name) is degree \(degree + 1). In \(key.name) (\(notes.joined(separator: " "))) that is \(notes[degree])."
            )
        }
    }

    private static var pentatonics: [QuizQuestion] {
        ["C", "G", "D", "A", "E"].flatMap { tonic -> [QuizQuestion] in
            guard let key = Key(named: tonic) else { return [] }
            let notes = key.spelledScale
            let major = [0, 1, 2, 4, 5].map { notes[$0] }
            let minor = naturalMinor(of: key)
            let minorPentatonic = [0, 2, 3, 4, 6].map { minor[$0] }
            return [
                QuizQuestion(
                    id: "keys.majorPentatonic.\(tonic)", topic: .keysAndScales, rank: .advanced,
                    prompt: "Which notes are in \(tonic) major pentatonic?",
                    answer: major.joined(separator: " "),
                    others: [
                        [0, 1, 2, 3, 4].map { notes[$0] }, [0, 2, 3, 4, 6].map { notes[$0] },
                        [0, 1, 3, 4, 5].map { notes[$0] },
                    ].map { $0.joined(separator: " ") },
                    explanation:
                        "The major pentatonic is the major scale without its 4th and 7th: \(major.joined(separator: " "))."
                )
            ] + [
                QuizQuestion(
                    id: "keys.minorPentatonic.\(minor[0])", topic: .keysAndScales, rank: .advanced,
                    prompt: "Which notes are in \(minor[0]) minor pentatonic?",
                    answer: minorPentatonic.joined(separator: " "),
                    others: [
                        [0, 1, 2, 4, 6].map { minor[$0] }, [0, 2, 3, 4, 5].map { minor[$0] },
                        [0, 2, 4, 5, 6].map { minor[$0] },
                    ].map { $0.joined(separator: " ") },
                    explanation:
                        "The minor pentatonic is the natural minor without its 2nd and 6th: \(minorPentatonic.joined(separator: " "))."
                )
            ]
        }
    }

    private static var enharmonicKeys: [QuizQuestion] {
        Key.all.compactMap { key -> QuizQuestion? in
            guard let other = key.enharmonic else { return nil }
            let pool = [
                key.neighbors.dominant, key.neighbors.subdominant,
                Key(PitchClass(key.tonic.value + 1)),
            ]
            .map(\.name)
            return QuizQuestion(
                id: "keys.enharmonic.\(key.tonicName)", topic: .keysAndScales, rank: .expert,
                prompt:
                    "Which key has the same notes as \(key.name), spelled with \(key.usesFlats ? "sharps" : "flats") instead?",
                answer: other.name, others: others(other.name, from: pool),
                explanation:
                    "\(key.name) (\(signatureText(key))) and \(other.name) (\(signatureText(other))) sound the same; only the spelling differs: \(key.spelledScale.joined(separator: " ")) and \(other.spelledScale.joined(separator: " "))."
            )
        }
    }

    private static var blues: [QuizQuestion] {
        ["C", "G", "D", "F", "B♭"].compactMap { tonic -> QuizQuestion? in
            // The relative major of the blues key gives the minor letters.
            guard let key = Key(named: tonic) else { return nil }
            let minor = naturalMinor(of: key)
            let root = minor[0]
            let flatFive = Spelling.name(
                PitchClass((PitchClass(name: root)?.value ?? 0) + 6), stepsAbove: root, steps: 4)
            let scale = [minor[0], minor[2], minor[3], flatFive, minor[4], minor[6]]
            let answer = scale.joined(separator: " ")
            let pentatonic = [0, 2, 3, 4, 6].map { minor[$0] }.joined(separator: " ")
            return QuizQuestion(
                id: "keys.blues.\(root)", topic: .keysAndScales, rank: .expert,
                prompt: "Which notes are in the \(root) blues scale?", answer: answer,
                others: [
                    pentatonic, minor.joined(separator: " "),
                    [minor[0], minor[2], minor[3], minor[4], minor[5], minor[6]].joined(
                        separator: " "),
                ],
                explanation:
                    "The blues scale is the minor pentatonic (\(pentatonic)) with the flat fifth, \(flatFive), added: \(answer)."
            )
        }
    }

    private static let modeNames = [
        "Ionian", "Dorian", "Phrygian", "Lydian", "Mixolydian", "Aeolian", "Locrian",
    ]

    private static var modes: [QuizQuestion] {
        ["C", "G", "F", "D"].compactMap(Key.init(named:)).flatMap { key in
            (1...6).map { degree in
                let note = key.spelledScale[degree]
                let own = Key(named: note) ?? key
                let pool = realKeys([
                    key.neighbors.dominant, key.neighbors.subdominant, own, own.neighbors.dominant,
                    own.neighbors.subdominant,
                ])
                return QuizQuestion(
                    id: "keys.mode.\(note).\(modeNames[degree])", topic: .keysAndScales,
                    rank: .expert,
                    prompt: "\(note) \(modeNames[degree]) uses the notes of which major scale?",
                    answer: key.name, others: others(key.name, from: pool),
                    explanation:
                        "\(modeNames[degree]) starts on the \(ordinal(degree + 1)) note of a major scale. \(note) is the \(ordinal(degree + 1)) note of \(key.name), so \(note) \(modeNames[degree]) uses its notes: \(key.spelledScale.joined(separator: " "))."
                )
            }
        }
    }

    /// The names of those of `keys` that are real keys (no more than seven
    /// sharps or flats): wrong choices nobody could rule out on sight.
    static func realKeys(_ keys: [Key]) -> [String] {
        keys.filter { abs($0.accidentals) <= 7 }.map(\.name)
    }

    /// "2nd", "3rd", "7th".
    static func ordinal(_ number: Int) -> String {
        switch number {
        case 1: "1st"
        case 2: "2nd"
        case 3: "3rd"
        default: "\(number)th"
        }
    }
}

/// A True/False statement about two names: "F♯ is in G major".
struct Claim {
    let first: String
    let second: String
    let isTrue: Bool

    init(_ first: String, _ second: String, _ isTrue: Bool) {
        self.first = first
        self.second = second
        self.isTrue = isTrue
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
