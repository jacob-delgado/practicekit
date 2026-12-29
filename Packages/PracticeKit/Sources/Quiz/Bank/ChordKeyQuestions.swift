import PracticeVocabulary
import Theory

/// Chords' notes and the chords in a key.
extension QuizBank {
    /// The notes in a chord, the ranks rising with how common the chord is.
    static var chordNotes: [QuizQuestion] {
        let chords: [(String, QuizRank)] = [
            ("C", .beginner), ("G", .beginner), ("D", .beginner), ("A", .developing),
            ("E", .developing),
            ("Am", .developing), ("Em", .developing), ("Dm", .developing), ("F", .intermediate),
            ("B♭", .intermediate), ("Bm", .intermediate), ("F♯m", .intermediate),
            ("Bdim", .intermediate), ("G7", .advanced), ("D7", .advanced), ("Cmaj7", .advanced),
            ("Am7", .advanced), ("Bm7♭5", .advanced), ("Fmaj7", .advanced), ("E7", .advanced),
            ("C6", .expert), ("Gadd9", .expert), ("A6", .expert), ("Cadd9", .expert),
        ]
        return chords.compactMap { symbol, rank -> QuizQuestion? in
            guard let chord = Chord(symbol: symbol) else { return nil }
            let answer = spelled(chord)
            let pool = noteVariants(of: chord)
            return QuizQuestion(
                id: "chords.spell.\(symbol)", topic: .chords, rank: rank,
                prompt: chord.quality == .major
                    ? "Which notes are in \(article(symbol)) \(symbol) major chord?"
                    : "Which notes are in \(symbol)?",
                answer: answer, others: others(answer, from: pool),
                explanation:
                    "\(spokenName(chord)) stacks \(qualityRecipe(chord.quality)) above \(chord.rootName): \(spelledInLine(chord)).",
                cardID: cardID(forNotesOf: chord))
        }
    }

    /// The flash card asking the same chord's notes, for majors and minors
    /// on the circle's tonics.
    private static func cardID(forNotesOf chord: Chord) -> String? {
        guard chord.quality == .major || chord.quality == .minor else { return nil }
        let key = Key(chord.root)
        let deck = chord.quality == .major ? "majorChordNotes" : "minorChordNotes"
        return "\(deck)-\(key.tonicName)\(chord.quality.rawValue)"
    }

    /// Spellings a student might give: the same root with a near quality
    /// of the same size, so neither the letters nor the count give it away.
    private static func noteVariants(of chord: Chord) -> [String] {
        let near: [ChordQuality: [ChordQuality]] = [
            .major: [.minor, .sus4, .sus2], .minor: [.major, .diminished, .sus4],
            .diminished: [.minor, .major, .sus4], .dominant7: [.major7, .minor7, .sixth],
            .major7: [.dominant7, .sixth, .minor7], .minor7: [.dominant7, .minor7Flat5, .major7],
            .minor7Flat5: [.minor7, .dominant7, .major7], .sixth: [.major7, .dominant7, .add9],
            .add9: [.sixth, .major7, .dominant7],
        ]
        return (near[chord.quality] ?? []).map { spelled(Chord(root: chord.root, quality: $0)) }
    }

    /// "What are I, IV and V in A major?" for the guitar's own keys.
    static var primaryTriads: [QuizQuestion] {
        ["C", "G", "D", "A", "E"].compactMap(Key.init(named:)).map { key in
            let chords = key.chords
            func triple(_ degrees: [Int], minorAt: Int? = nil) -> String {
                degrees.enumerated().map { index, degree in
                    let chord = chords[degree]
                    let symbol = key.symbol(chord)
                    return index == minorAt ? symbol + "m" : symbol
                }
                .joined(separator: ", ")
            }
            let answer = triple([0, 3, 4])
            return QuizQuestion(
                id: "chords.primary.\(key.tonicName)", topic: .chords, rank: .developing,
                prompt: "What are the I, IV and V chords in \(key.name)?", answer: answer,
                others: [triple([0, 3, 4], minorAt: 2), triple([0, 4, 1]), triple([0, 2, 4])],
                explanation:
                    "Build a triad on the 1st, 4th and 5th notes of \(key.name) (\(key.spelledScale.joined(separator: " "))): all three are major, \(answer).",
                // The IV's card: no card asks the I, the key's own chord.
                cardID: "primaryChords-\(key.name)-3")
        }
    }

    /// "an" before a letter name said with a vowel sound (A, E, F), else "a".
    static func article(_ name: String) -> String {
        ["A", "E", "F"].contains(name.prefix(1)) ? "an" : "a"
    }

    /// Every key's triads by numeral.
    static var keyTriads: [QuizQuestion] {
        Key.circle.flatMap { key in
            [1, 2, 3, 4, 5, 6].map { degree in
                let chord = key.chords[degree]
                let answer = key.symbol(chord)
                let pool = [
                    key.symbol(
                        Chord(root: chord.root, quality: chord.quality == .major ? .minor : .major)),
                    key.symbol(key.chords[(degree + 1) % 7]),
                    key.symbol(key.chords[(degree + 6) % 7]),
                    key.symbol(key.chords[(degree + 2) % 7]),
                ]
                let deck = [3, 4].contains(degree) ? "primaryChords" : "minorChords"
                return QuizQuestion(
                    id: "chords.triad.\(key.tonicName).\(degree + 1)", topic: .chords,
                    rank: .intermediate,
                    prompt: "What is the \(Key.numerals[degree]) chord in \(key.name)?",
                    answer: answer,
                    others: others(answer, from: pool),
                    explanation:
                        "In a major key the chords run I ii iii IV V vi vii°: major, minor, minor, major, major, minor, diminished. The \(ordinal(degree + 1)) note of \(key.name) is \(key.spelledScale[degree]), so \(Key.numerals[degree]) is \(answer).",
                    cardID: degree == 6 ? nil : "\(deck)-\(key.name)-\(degree)")
            }
        }
    }

    private static let seventhQualities: [ChordQuality] = [
        .major7, .minor7, .minor7, .major7, .dominant7, .minor7, .minor7Flat5,
    ]
    private static let seventhNumerals = ["Imaj7", "ii7", "iii7", "IVmaj7", "V7", "vi7", "viiø7"]

    /// Every key's seventh chords, one degree per key in turn.
    static var keySevenths: [QuizQuestion] {
        Key.circle.enumerated().flatMap { index, key in
            [index % 7, (index + 4) % 7].map { degree in
                let root = key.chords[degree].root
                let answer = key.symbol(Chord(root: root, quality: seventhQualities[degree]))
                let pool = seventhQualities.filter { $0 != seventhQualities[degree] }.map {
                    key.symbol(Chord(root: root, quality: $0))
                }
                return QuizQuestion(
                    id: "chords.seventh.\(key.tonicName).\(degree + 1)", topic: .chords,
                    rank: .advanced,
                    prompt: "What is the \(seventhNumerals[degree]) chord in \(key.name)?",
                    answer: answer,
                    others: others(answer, from: pool),
                    explanation:
                        "Stacking the key's own notes four deep gives maj7, m7, m7, maj7, 7, m7 and m7♭5. On \(key.spelledScale[degree]), the \(ordinal(degree + 1)) note of \(key.name), that is \(answer)."
                )
            }
        }
    }
}
