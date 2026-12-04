import Theory

/// Chords: naming a chord from its shape, its dots on the neck or its
/// notes; the notes in a chord; and the chords that live in a key.
///
/// - Beginner: open C, G, D, A, E, Am, Em and Dm; the notes of C, G and D.
/// - Novice: the other open chords, sevenths and power chords; I, IV and V in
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

    /// The rank a voicing's "What chord is this?" belongs to.
    static func rank(of entry: ChordVoicing) -> QuizRank {
        if entry.shape == .open {
            if firstChords.contains(entry.name) { return .beginner }
            let late: Set<ChordQuality> = [.sixth, .add9]
            return entry.bass != nil || late.contains(entry.chord.quality) ? .expert : .novice
        }
        if entry.highestFret > 12 || entry.shape == .cShape || entry.shape == .dShape {
            return .expert
        }
        switch entry.chord.quality {
        case .major, .minor, .diminished, .power: return .intermediate
        case .sixth, .add9: return .expert
        default: return .advanced
        }
    }

    /// Pitch classes a chord name stands for, its slash bass included.
    private static func sound(_ chord: Chord, bass: PitchClass? = nil) -> Set<Int> {
        var notes = Set(chord.intervalsFromRoot.map { (chord.root.value + $0) % 12 })
        if let bass { notes.insert(bass.value) }
        return notes
    }

    /// Plausible wrong names: the same root with a near quality, the root a
    /// fret either side, and the root a fourth away (an E-shape read as an
    /// A-shape). Never a name for the same notes.
    static func wrongNames(for chord: Chord, bass: PitchClass? = nil) -> [String] {
        let near: [ChordQuality: [ChordQuality]] = [
            .major: [.minor, .dominant7], .minor: [.major, .minor7],
            .dominant7: [.major7, .minor7],
            .minor7: [.dominant7, .minor], .major7: [.dominant7, .major],
            .minor7Flat5: [.minor7, .diminished],
            .diminished: [.minor, .minor7Flat5], .sus2: [.sus4, .major], .sus4: [.sus2, .major],
            .power: [.major, .minor], .sixth: [.major7, .dominant7], .add9: [.major, .sus2],
        ]
        let qualities = (near[chord.quality] ?? [.major]).map {
            Chord(root: chord.root, quality: $0)
        }
        let roots = [1, -1, 5].map {
            Chord(root: PitchClass(chord.root.value + $0), quality: chord.quality)
        }
        let right = sound(chord, bass: bass)
        return [qualities[0], roots[0], qualities[1], roots[2], roots[1]]
            .filter { sound($0) != right }
            .map(\.symbol)
    }

    private static func dots(_ voicing: Voicing) -> [FretNote] {
        voicing.frets.enumerated().compactMap { index, fret in
            fret.map { FretNote(string: 6 - index, fret: $0, finger: voicing.fingers[index]) }
        }
    }

    /// The notes of a chord as written: "C E G".
    static func spelled(_ chord: Chord) -> String {
        Spelling.chord(root: chord.rootName, quality: chord.quality).joined(separator: " ")
    }

    private static var namedFromShapes: [QuizQuestion] {
        ChordLibrary.all.enumerated().map { index, entry in
            let asDots = index % 2 == 1
            let wrong = entry.bass == nil ? wrongNames(for: entry.chord) : slashWrongNames(entry)
            let shownAs = asDots ? "the dots on the neck" : "the chord box"
            return QuizQuestion(
                id: "chords.shape.\(entry.id)", topic: .chords, rank: rank(of: entry),
                prompt: "What chord is this?",
                presentation: asDots ? .fretboard(dots(entry.voicing)) : .chordDiagram(entry),
                answer: entry.name, others: others(entry.name, from: wrong),
                explanation: "Reading \(shownAs) low string to high: \(soundingNames(entry)). "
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
        let notes = spelled(entry.chord)
        guard let bass = entry.bass else {
            return
                "Those are the notes of \(entry.name) (\(notes)), with \(entry.chord.rootName) lowest."
        }
        return
            "Those are the notes of \(entry.chord.symbol) (\(notes)), with \(noteName(bass)) in the bass: \(entry.name)."
    }

    private static func slashWrongNames(_ entry: ChordVoicing) -> [String] {
        ChordLibrary.all.filter { $0.bass != nil && $0.name != entry.name }.map(\.name)
            + [entry.chord.symbol]
    }

    /// "Which chord has the notes …?", once for each chord name.
    private static var namedFromNotes: [QuizQuestion] {
        var seen = Set<String>()
        return ChordLibrary.all.compactMap { entry -> QuizQuestion? in
            guard entry.bass == nil, entry.chord.quality != .power, seen.insert(entry.name).inserted
            else { return nil }
            let notes = spelled(entry.chord)
            return QuizQuestion(
                id: "chords.notes.\(entry.name)", topic: .chords, rank: rank(of: entry),
                prompt: "Which chord has the notes \(notes)?", answer: entry.name,
                others: others(entry.name, from: wrongNames(for: entry.chord)),
                explanation:
                    "\(notes) is \(entry.name): \(qualityRecipe(entry.chord.quality)) above \(entry.chord.rootName)."
            )
        }
    }

    /// How a quality is built, in semitones above the root.
    static func qualityRecipe(_ quality: ChordQuality) -> String {
        let recipes: [ChordQuality: String] = [
            .major: "a major third (4 semitones) and a perfect fifth (7)",
            .minor: "a minor third (3 semitones) and a perfect fifth (7)",
            .dominant7: "a major triad with a minor seventh (10 semitones)",
            .minor7: "a minor triad with a minor seventh (10 semitones)",
            .major7: "a major triad with a major seventh (11 semitones)",
            .minor7Flat5: "a minor third, a flat fifth (6 semitones) and a minor seventh",
            .diminished: "a minor third (3 semitones) and a flat fifth (6)",
            .sus2: "a major second (2 semitones) in place of the third, and a fifth",
            .sus4: "a perfect fourth (5 semitones) in place of the third, and a fifth",
            .power: "the root and fifth only",
            .sixth: "a major triad with a major sixth (9 semitones)",
            .add9: "a major triad with the ninth (the second, an octave up) added",
        ]
        return recipes[quality] ?? ""
    }
}
