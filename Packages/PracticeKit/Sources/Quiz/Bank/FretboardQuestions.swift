import PracticeVocabulary
import Theory

/// Fretboard questions: naming the note under a dot, and the interval
/// between two dots.
///
/// - Beginner: natural notes on the low E and A strings, frets 0–5.
/// - Developing: natural notes on every string, frets 0–7.
/// - Intermediate: every note to fret 12, sharps and flats included;
///   octave and fifth shapes.
/// - Advanced: thirds, fourths, fifths and octaves between strings to fret
///   12, the G–B offset included; every note from fret 13 to 20.
/// - Expert: every interval, to fret 20.
extension QuizBank {
    static var fretboardQuestions: [QuizQuestion] {
        notes + octaveShapes + fifthShapes + intervalShapes
    }

    /// The rank a note's question belongs to.
    private static func noteRank(string: Int, fret: Int, natural: Bool) -> QuizRank? {
        switch fret {
        case ...5 where natural && string >= 5: .beginner
        case ...7 where natural: .developing
        case ...12: .intermediate
        case ...ChordLibrary.lastFret: .advanced
        default: nil
        }
    }

    private static var notes: [QuizQuestion] {
        (1...6).reversed().flatMap { string in
            (0...ChordLibrary.lastFret).compactMap { fret -> QuizQuestion? in
                let pitch = Fretboard.pitch(string: string, fret: fret)
                let natural = pitch.name(flats: false).count == 1
                guard let rank = noteRank(string: string, fret: fret, natural: natural)
                else { return nil }
                let answer = noteName(pitch)
                let pool =
                    natural && rank <= .developing
                    ? [1, -1, 2, -2].map { letterNeighbor(of: pitch, by: $0) }
                    : [1, -1, 2, -2, 3].map { noteName(PitchClass(pitch.value + $0)) }
                // The neck names its strings, so an open string is asked
                // by its number, with no neck to read its name from.
                let isOpen = fret == 0
                return QuizQuestion(
                    id: "fretboard.note.\(string)-\(fret)", topic: .fretboard, rank: rank,
                    prompt: isOpen
                        ? "Which note is \(Cards.openString(string))?"
                        : "Which note is marked on the neck?",
                    presentation: isOpen
                        ? .text : .fretboard([FretNote(string: string, fret: fret, finger: nil)]),
                    answer: answer, others: others(answer, from: rotated(pool, by: fret), count: 5),
                    explanation: walk(string: string, fret: fret),
                    cardID: natural && fret <= 11 ? "fretboard-\(string)-\(fret)" : nil)
            }
        }
    }

    /// The natural note `letters` letter names away: D's neighbors are C
    /// and E.
    private static func letterNeighbor(of pitch: PitchClass, by letters: Int) -> String {
        let order = ["C", "D", "E", "F", "G", "A", "B"]
        let index = order.firstIndex(of: pitch.name()) ?? 0
        return order[((index + letters) % 7 + 7) % 7]
    }

    /// How to find the note: counted in half steps from the open string,
    /// or from fret 12, where the open note comes round again.
    static func walk(string: Int, fret: Int) -> String {
        let open = Fretboard.pitch(string: string, fret: 0)
        let name = noteName(Fretboard.pitch(string: string, fret: fret))
        if fret == 0 { return "The open \(stringNames[string - 1]) string is \(open.name())." }
        if fret == 12 {
            return "Fret 12 is the open string's note an octave up: \(open.name())."
        }
        let start = fret <= 6 ? 0 : 12
        let step = fret > start ? 1 : -1
        let steps = stride(from: start + step, through: fret, by: step).map {
            "\(noteName(Fretboard.pitch(string: string, fret: $0))) (fret \($0))"
        }
        let from =
            start == 0
            ? "The open \(stringNames[string - 1]) string is \(open.name())"
            : "Fret 12 on \(stringPhrase(string)) is \(open.name()) again, an octave up"
        let count = step > 0 ? "count up a half step a fret" : "count down a half step a fret"
        return "\(from); \(count): \(steps.joined(separator: ", ")). So it's \(name)."
    }

    /// Two dots, a lower string first, as the neck shows them.
    private static func pair(_ low: (Int, Int), _ high: (Int, Int)) -> [FretNote] {
        [
            FretNote(string: low.0, fret: low.1, finger: nil, isRoot: true),
            FretNote(string: high.0, fret: high.1, finger: nil),
        ]
    }

    /// Why two dots make the interval they do, the upper note spelled by
    /// the interval (G up to E♭ is a minor sixth; D♯ would make it a fifth).
    static func intervalExplanation(_ low: (Int, Int), _ high: (Int, Int)) -> String {
        let semitones =
            Fretboard.midi(string: high.0, fret: high.1)
            - Fretboard.midi(string: low.0, fret: low.1)
        let (lowName, highName) = spelledPair(
            Fretboard.pitch(string: low.0, fret: low.1), up: semitones)
        let gb =
            low.0 >= 3 && high.0 <= 2
            ? " Crossing from the G string to the B string moves a shape up a fret: those two strings are a major third apart, not a fourth."
            : ""
        return
            "\(lowName) (\(stringPhrase(low.0)), fret \(low.1)) up to \(highName) (\(stringPhrase(high.0)), fret \(high.1)) is \(halfSteps(semitones)): \(intervalName(semitones).lowercased()).\(gb)"
    }

    /// A note and the note `semitones` above it, spelled so the letters
    /// make the interval: sharps for the lower note unless that needs a
    /// double sharp above.
    static func spelledPair(_ low: PitchClass, up semitones: Int) -> (String, String) {
        let letters = [0, 1, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6, 0, 1, 1][min(max(semitones, 0), 14)]
        let high = PitchClass(low.value + semitones)
        for flats in [false, true] {
            let lowName = low.name(flats: flats)
            let highName = Spelling.name(high, stepsAbove: lowName, steps: letters)
            if !Spelling.isDouble(highName) { return (lowName, highName) }
        }
        return (low.name(), high.name())
    }

    /// The fret on `upper` that is `semitones` above `fret` on `lower`.
    private static func fret(
        above fret: Int, on lower: Int, to upper: Int, by semitones: Int
    ) -> Int {
        Fretboard.midi(string: lower, fret: fret) + semitones
            - Fretboard.midi(string: upper, fret: 0)
    }

    /// Octave shapes two strings apart, true and one fret off.
    private static var octaveShapes: [QuizQuestion] {
        [(6, 4), (5, 3), (4, 2), (3, 1)].flatMap { lower, upper in
            [3, 5, 7].flatMap { base -> [QuizQuestion] in
                let octave = fret(above: base, on: lower, to: upper, by: 12)
                return [octave, octave + 1, octave - 1].map { top in
                    let low = (lower, base)
                    let high = (upper, top)
                    return QuizQuestion(
                        id: "fretboard.octave.\(lower)-\(base).\(upper)-\(top)", topic: .fretboard,
                        rank: .intermediate, statement: "These two notes are an octave apart.",
                        presentation: .fretboard(pair(low, high)), isTrue: top == octave,
                        explanation: intervalExplanation(low, high))
                }
            }
        }
    }

    /// Fifth (power chord) shapes on neighboring strings, true and false.
    private static var fifthShapes: [QuizQuestion] {
        [(6, 5), (5, 4), (4, 3), (3, 2)].flatMap { lower, upper in
            [1, 5, 8].flatMap { base -> [QuizQuestion] in
                let fifth = fret(above: base, on: lower, to: upper, by: 7)
                return [fifth, fifth - 2, fifth + 1].map { top in
                    let low = (lower, base)
                    let high = (upper, top)
                    return QuizQuestion(
                        id: "fretboard.fifth.\(lower)-\(base).\(upper)-\(top)", topic: .fretboard,
                        rank: .intermediate,
                        statement: "These two notes are a perfect fifth apart.",
                        presentation: .fretboard(pair(low, high)), isTrue: top == fifth,
                        explanation: intervalExplanation(low, high))
                }
            }
        }
    }

    /// "What interval is this?": the common intervals to fret 12 at
    /// Advanced; every interval, to fret 20, at Expert.
    private static var intervalShapes: [QuizQuestion] {
        let common = [3, 4, 5, 7, 12]
        let rest = [1, 2, 6, 8, 9, 10, 11]
        // Each rank's intervals and the frets its shapes start from.
        let levels: [QuizRank: ([Int], [Int])] = [
            .advanced: (common, [2, 5, 7]), .expert: (rest, [3, 10, 14]),
        ]
        return levels.sorted { $0.key < $1.key }.flatMap { rank, level in
            let (semitones, bases) = level
            let pairs = [(6, 5), (5, 4), (4, 3), (3, 2), (2, 1), (6, 4), (4, 2)]
            return pairs.flatMap { lower, upper in
                bases.flatMap { base in
                    semitones.compactMap { size -> QuizQuestion? in
                        let top = fret(above: base, on: lower, to: upper, by: size)
                        guard top >= 0, abs(top - base) <= 4, top <= ChordLibrary.lastFret else {
                            return nil
                        }
                        let answer = intervalName(size)
                        // Nearby intervals first; the quiz draws three of them.
                        let pool = (rank == .advanced ? common + [2, 6] : Array(1...12))
                            .sorted { abs($0 - size) < abs($1 - size) }.map(intervalName)
                        return QuizQuestion(
                            id: "fretboard.interval.\(lower)-\(base).\(upper)-\(top)",
                            topic: .fretboard, rank: rank, prompt: "What interval is this?",
                            presentation: .fretboard(pair((lower, base), (upper, top))),
                            answer: answer, others: others(answer, from: pool, count: 6),
                            explanation: intervalExplanation((lower, base), (upper, top)))
                    }
                }
            }
        }
    }
}
