import PracticeVocabulary
import Theory

/// Chords: naming a chord from its shape, its dots on the neck or its
/// notes; the notes in a chord; and the chords that live in a key.
///
/// - Beginner: open C, G, D, A, E, Am, Em and Dm; the notes of C, G and D.
/// - Developing: the other open chords, sevenths and power chords; I, IV and V in
///   C, G, D, A and E.
/// - Intermediate: E- and A-shape barre chords on every root, diminished
///   shapes; every key's triads.
/// - Advanced: 7th chords (maj7, m7, 7, m7♭5), sus2 and sus4 up the neck;
///   every key's seventh chords; the notes of 7th chords.
/// - Expert: sixths, add9s, slash chords, the C- and D-shapes, and every
///   shape past the 12th fret.
extension QuizBank {
    static var chordQuestions: [QuizQuestion] {
        namedFromShapes + namedFromNotes + chordNotes + primaryTriads + keyTriads + keySevenths
    }

    private static let firstChords = ["C", "G", "D", "A", "E", "Am", "Em", "Dm"]

    /// Each first chord's wrong names: the other first chords, the shapes
    /// it is mistaken for first. E and Em, D and Dm, A and Am are a finger
    /// apart; Am is C with one finger moved and E's shape a string over;
    /// G and Em share the low strings and a key.
    private static let firstChordsMistaken: [String: [String]] = [
        "C": ["Am", "G", "Dm", "A", "E"],
        "G": ["Em", "C", "D", "E", "A"],
        "D": ["Dm", "A", "G", "E", "Am"],
        "A": ["Am", "D", "E", "Dm", "C"],
        "E": ["Em", "Am", "A", "G", "C"],
        "Am": ["C", "E", "A", "Dm", "Em"],
        "Em": ["E", "G", "Am", "C", "D"],
        "Dm": ["D", "Am", "A", "C", "Em"],
    ]

    /// The rank a voicing's "What chord is this?" belongs to: by what the
    /// chord is, not how far up the neck it sits.
    static func rank(of entry: ChordVoicing) -> QuizRank {
        if entry.shape == .open {
            if firstChords.contains(entry.name) { return .beginner }
            let late: Set<ChordQuality> = [.sixth, .add9]
            return entry.bass != nil || late.contains(entry.chord.quality) ? .expert : .developing
        }
        if entry.shape == .cShape || entry.shape == .dShape { return .expert }
        let byQuality: QuizRank =
            switch entry.chord.quality {
            case .major, .minor, .diminished, .power: .intermediate
            case .sixth, .add9: .expert
            default: .advanced
            }
        // Past the 12th fret a shape is harder to read, though no harder a chord.
        return entry.highestFret > 12 ? max(byQuality, .advanced) : byQuality
    }

    /// The rank whose chord shapes first bring each kind of chord: major
    /// and minor at Beginner, sevenths and suspended chords at Developing.
    private static let firstMet: [ChordQuality: QuizRank] = Dictionary(
        ChordLibrary.all.map { ($0.chord.quality, rank(of: $0)) }, uniquingKeysWith: min)

    /// Pitch classes a chord name stands for, its slash bass included.
    private static func sound(_ chord: Chord, bass: PitchClass? = nil) -> Set<Int> {
        var notes = Set(chord.intervalsFromRoot.map { (chord.root.value + $0) % 12 })
        if let bass { notes.insert(bass.value) }
        return notes
    }

    /// Plausible wrong names: the same root with a near quality (spelled on
    /// the same root name, so spelling gives nothing away), the root a fret
    /// either side, and the root a fourth away (an E-shape read as an
    /// A-shape). Never a name for the same notes, nor a kind of chord the
    /// rank hasn't met yet: "Esus4" or "E7" beside a Beginner's E teaches
    /// nothing.
    static func wrongNames(for chord: Chord, at rank: QuizRank) -> [String] {
        let near: [ChordQuality: [ChordQuality]] = [
            .major: [.minor, .dominant7, .sus4], .minor: [.major, .minor7, .diminished],
            .dominant7: [.major7, .minor7, .major], .minor7: [.dominant7, .minor, .minor7Flat5],
            .major7: [.dominant7, .major, .minor7],
            .minor7Flat5: [.minor7, .diminished, .dominant7],
            .diminished: [.minor, .minor7Flat5, .major], .sus2: [.sus4, .major, .minor],
            .sus4: [.sus2, .major, .dominant7], .power: [.major, .minor, .sus4],
            .sixth: [.major7, .dominant7, .major], .add9: [.major, .sus2, .major7],
        ]
        let right = sound(chord)
        let sameRoot = (near[chord.quality] ?? [.major])
            .filter { (firstMet[$0] ?? .expert) <= rank }
            .filter { sound(Chord(root: chord.root, quality: $0)) != right }
            .map { chord.rootName + $0.rawValue }
        let roots = [1, -1, 5]
            .map { Chord(root: PitchClass(chord.root.value + $0), quality: chord.quality) }
            .filter { sound($0) != right }
            .map(\.symbol)
        return [sameRoot.first, roots.first, sameRoot.dropFirst().first, roots.last]
            .compactMap(\.self) + sameRoot.dropFirst(2) + roots.dropFirst().dropLast()
    }

    /// A chord as a sentence says it: "E major" and "A minor", which the
    /// symbols "E" and "Am" leave unsaid; any other chord by its symbol.
    static func spokenName(_ chord: Chord) -> String {
        switch chord.quality {
        case .major: "\(chord.rootName) major"
        case .minor: "\(chord.rootName) minor"
        default: chord.symbol
        }
    }

    /// The notes of a chord as written: "C E G", as an answer, which the
    /// journal keeps as the choice made.
    static func spelled(_ chord: Chord) -> String {
        Spelling.chord(root: chord.rootName, quality: chord.quality).joined(separator: " ")
    }

    /// The notes of a chord as a sentence says them: "C E G", joined by
    /// no-break spaces, so a line never ends inside them.
    static func spelledInLine(_ chord: Chord) -> String {
        Spelling.chord(root: chord.rootName, quality: chord.quality)
            .joined(separator: "\u{00A0}")
    }

    private static var namedFromShapes: [QuizQuestion] {
        ChordLibrary.all.enumerated().map { index, entry in
            let asDots = index % 2 == 1
            let level = rank(of: entry)
            let wrong =
                level == .beginner
                ? firstChordsMistaken[entry.name] ?? []
                : entry.bass == nil
                    ? wrongNames(for: entry.chord, at: level) : slashWrongNames(entry)
            let shownAs = asDots ? "the dots on the neck" : "the chord box"
            return QuizQuestion(
                id: "chords.shape.\(entry.id)", topic: .chords, rank: level,
                prompt: "What chord is this?",
                presentation: asDots ? .chordOnNeck(entry) : .chordDiagram(entry),
                answer: entry.name, others: others(entry.name, from: wrong, count: 5),
                explanation: "Reading \(shownAs), low string to high: \(soundingNames(entry)). "
                    + chordReason(entry))
        }
    }

    /// The sounding notes, low string first: "C, E, G, C, E".
    private static func soundingNames(_ entry: ChordVoicing) -> String {
        let letters = Spelling.chord(root: entry.chord.rootName, quality: entry.chord.quality)
        let byPitch = Dictionary(
            letters.compactMap { name in PitchClass(name: name).map { ($0.value, name) } },
            uniquingKeysWith: { first, _ in first })
        return entry.midiNotes.map { midi in
            byPitch[midi % 12] ?? noteName(PitchClass(midi))
        }
        .joined(separator: ", ")
    }

    private static func chordReason(_ entry: ChordVoicing) -> String {
        let notes = spelledInLine(entry.chord)
        let sounding = Set(entry.midiNotes.map { $0 % 12 })
        let fifth = (entry.chord.root.value + 7) % 12
        let dropped =
            entry.chord.intervalsFromRoot.contains(7) && !sounding.contains(fifth)
            ? " The 5th is left out, as guitarists usually do in this chord." : ""
        guard let bass = entry.bassName else {
            return
                "Those are the notes of \(spokenName(entry.chord)) (\(notes)), with \(entry.chord.rootName) lowest."
                + dropped + otherName(entry.chord)
        }
        return
            "Those are the notes of \(spokenName(entry.chord)) (\(notes)), with \(bass) in the bass: \(entry.name)."
    }

    /// Where the same notes make another chord with a different note
    /// lowest: C6 and Am7, Fsus2 and Csus4. Its root is spelled as this
    /// chord spells it: D♭sus4 (D♭ G♭ A♭) makes G♭sus2, not F♯sus2.
    static func otherName(_ chord: Chord) -> String {
        let other: (above: Int, quality: ChordQuality)? =
            switch chord.quality {
            case .sixth: (9, .minor7)
            case .sus2: (7, .sus4)
            case .sus4: (5, .sus2)
            default: nil
            }
        guard let other else { return "" }
        let root = PitchClass(chord.root.value + other.above)
        let name =
            Spelling.chord(root: chord.rootName, quality: chord.quality)
            .first { PitchClass(name: $0) == root }
            ?? Chord(root: root, quality: other.quality).rootName
        return " The same notes make \(name)\(other.quality.rawValue) when \(name) is lowest."
    }

    private static func slashWrongNames(_ entry: ChordVoicing) -> [String] {
        ChordLibrary.all.filter { $0.bass != nil && $0.name != entry.name }.map(\.name)
            + [entry.chord.symbol]
    }

    /// "Which chord has the notes …?", once for each chord name, at the
    /// rank of its easiest shape.
    private static var namedFromNotes: [QuizQuestion] {
        var ranks: [String: QuizRank] = [:]
        var order: [ChordVoicing] = []
        for entry in ChordLibrary.all where entry.bass == nil && entry.chord.quality != .power {
            if ranks[entry.name] == nil { order.append(entry) }
            ranks[entry.name] = min(ranks[entry.name] ?? .expert, rank(of: entry))
        }
        return order.map { entry in
            let notes = spelledInLine(entry.chord)
            let rank = ranks[entry.name] ?? .expert
            return QuizQuestion(
                id: "chords.notes.\(entry.name)", topic: .chords, rank: rank,
                prompt: "Which chord has the notes \(notes)?", answer: entry.name,
                others: others(entry.name, from: wrongNames(for: entry.chord, at: rank), count: 5),
                explanation:
                    "\(notes) is \(spokenName(entry.chord)): \(qualityRecipe(entry.chord.quality)) above \(entry.chord.rootName)."
                    + otherName(entry.chord))
        }
    }

    /// How a quality is built, in half steps above the root.
    static func qualityRecipe(_ quality: ChordQuality) -> String {
        let recipes: [ChordQuality: String] = [
            .major: "a major third (4 half steps) and a perfect fifth (7 half steps)",
            .minor: "a minor third (3 half steps) and a perfect fifth (7 half steps)",
            .dominant7: "a major triad with a minor seventh (10 half steps)",
            .minor7: "a minor triad with a minor seventh (10 half steps)",
            .major7: "a major triad with a major seventh (11 half steps)",
            .minor7Flat5:
                "a minor third (3 half steps), a flat fifth (6 half steps) and a minor seventh (10 half steps)",
            .diminished: "a minor third (3 half steps) and a flat fifth (6 half steps)",
            .sus2:
                "a major second (2 half steps) in place of the third, and a perfect fifth (7 half steps)",
            .sus4:
                "a perfect fourth (5 half steps) in place of the third, and a perfect fifth (7 half steps)",
            .power: "the root and a perfect fifth (7 half steps) only",
            .sixth: "a major triad with a major sixth (9 half steps)",
            .add9:
                "a major triad with a major ninth (14 half steps, an octave and a whole step) added",
        ]
        return recipes[quality] ?? ""
    }
}
