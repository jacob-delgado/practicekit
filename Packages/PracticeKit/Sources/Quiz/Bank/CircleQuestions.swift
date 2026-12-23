import PracticeVocabulary
import Theory

/// The circle of fifths: neighbors, relative minors and majors, the order
/// of sharps and flats, closely related keys, and at the top, enharmonic
/// keys, the V of V and distances around the circle.
///
/// - Beginner: C's neighbors; relative minors of C, G and F.
/// - Developing: neighbors and relative minors of keys with up to two
///   sharps or flats.
/// - Intermediate: every neighbor, relative minor and relative major; the
///   first four sharps and flats.
/// - Advanced: the full order of sharps and flats; closely related keys.
/// - Expert: keys written either way; the V of V; steps around the circle.
extension QuizBank {
    static var circleQuestions: [QuizQuestion] {
        neighbors + relativeMinors + relativeTrueFalse + relativeMajors + accidentalOrder
            + closelyRelated + enharmonicTrueFalse + fifthOfFifth + stepsApart
    }

    private static func circleRank(_ key: Key) -> QuizRank {
        switch abs(key.accidentals) {
        case 0: .beginner
        case 1...2: .developing
        default: .intermediate
        }
    }

    /// "C♯ major (the same notes as D♭ major)" where the circle writes it
    /// the other way.
    static func circleName(_ key: Key) -> String {
        let circle = Key(key.tonic)
        return circle == key ? key.name : "\(key.name) (the same notes as \(circle.name))"
    }

    private static var neighbors: [QuizQuestion] {
        Key.circle.flatMap { key in
            let up = key.neighbors.dominant
            let down = key.neighbors.subdominant
            let further = Key(PitchClass(up.tonic.value + 7))
            let back = Key(PitchClass(down.tonic.value + 5))
            return [
                QuizQuestion(
                    id: "circle.up.\(key.tonicName)", topic: .circleOfFifths, rank: circleRank(key),
                    prompt:
                        "Which key is a fifth above \(key.name), one step clockwise on the circle?",
                    answer: circleName(up), others: [circleName(down), further.name, back.name],
                    explanation:
                        "A perfect fifth above \(key.tonicName) is \(up.tonicName) (count five letters starting on \(key.tonicName)). Clockwise, each step adds a sharp or takes away a flat.",
                    cardID: "circle-\(key.name)-up"),
                QuizQuestion(
                    id: "circle.down.\(key.tonicName)", topic: .circleOfFifths,
                    rank: circleRank(key),
                    prompt:
                        "Which key is a fifth below \(key.name), one step counter-clockwise on the circle?",
                    answer: circleName(down), others: [circleName(up), back.name, further.name],
                    explanation:
                        "A perfect fifth below \(key.tonicName) is \(down.tonicName): \(key.tonicName) is the fifth above it. Counter-clockwise, each step adds a flat or takes away a sharp.",
                    cardID: "circle-\(key.name)-down"),
            ]
        }
    }

    private static var relativeMinors: [QuizQuestion] {
        Key.all.map { key in
            let minor = key.relativeMinorName
            let pool = realMinors(
                [
                    "\(key.tonicName) minor", "\(key.neighbors.dominant.relativeMinorName) minor",
                    "\(key.neighbors.subdominant.relativeMinorName) minor",
                    "\(key.spelledScale[2]) minor",
                    "\(key.spelledScale[1]) minor",
                ] + nearestMinors(to: key))
            let rank: QuizRank =
                ["C", "G", "F"].contains(key.tonicName) ? .beginner : circleRank(key)
            return QuizQuestion(
                id: "circle.relativeMinor.\(key.tonicName)", topic: .circleOfFifths, rank: rank,
                prompt: "What is the relative minor of \(key.name)?", answer: "\(minor) minor",
                others: others("\(minor) minor", from: pool),
                explanation:
                    "A relative minor shares its major key's notes and starts on its 6th: \(countingToTheSixth(of: key)).",
                cardID: "relativeMinors-\(key.name)")
        }
    }

    private static var relativeTrueFalse: [QuizQuestion] {
        let statements: [QuizRank: [(String, String)]] = [
            .beginner: [("C", "A"), ("C", "E"), ("F", "D"), ("G", "B")],
            .developing: [("D", "A"), ("D", "B"), ("B♭", "G"), ("B♭", "D")],
            .intermediate: [("A", "F♯"), ("E", "G♯"), ("E♭", "C"), ("A♭", "C")],
        ]
        let ranked = statements.sorted { $0.key < $1.key }.flatMap { rank, pairs in
            pairs.map { (rank, $0) }
        }
        return ranked.compactMap { rank, pair -> QuizQuestion? in
            let (tonic, minor) = pair
            guard let key = Key(named: tonic) else { return nil }
            let isTrue = key.relativeMinorName == minor
            return QuizQuestion(
                id: "circle.isRelative.\(tonic).\(minor)", topic: .circleOfFifths, rank: rank,
                statement: "\(minor) minor is the relative minor of \(key.name).", isTrue: isTrue,
                explanation:
                    "\(key.name)'s relative minor starts on its 6th: \(countingToTheSixth(of: key))."
                    + (isTrue
                        ? ""
                        : " \(minor) minor is the relative minor of \(relativeMajor(ofMinor: minor)) major.")
            )
        }
    }

    /// "count up F major, F G A B♭ C D, and the 6th is D, so D minor": a
    /// beginner may not know the major scale's notes to find its 6th.
    private static func countingToTheSixth(of key: Key) -> String {
        let upToTheSixth = key.spelledScale.prefix(6).joined(separator: " ")
        let sixth = key.relativeMinorName
        return "count up \(key.name), \(upToTheSixth), and the 6th is \(sixth), so \(sixth) minor"
    }

    /// Every real minor key, nearest to `key` on the circle first.
    static func nearestMinors(to key: Key) -> [String] {
        Key.all.sorted {
            abs($0.accidentals - key.accidentals) < abs($1.accidentals - key.accidentals)
        }
        .map { "\($0.relativeMinorName) minor" }
    }

    /// Those of `names` ("E♯ minor") that are real minor keys, the relative
    /// minor of one of the fifteen major keys.
    static func realMinors(_ names: [String]) -> [String] {
        let real = Set(Key.all.map { "\($0.relativeMinorName) minor" })
        return names.filter(real.contains)
    }

    /// The major key whose relative minor is `minor`: up a minor third.
    static func relativeMajor(ofMinor minor: String) -> String {
        let pitch = PitchClass((PitchClass(name: minor)?.value ?? 0) + 3)
        return Spelling.name(pitch, stepsAbove: minor, steps: 2)
    }

    private static var relativeMajors: [QuizQuestion] {
        Key.all.map { key in
            let minor = key.relativeMinorName
            let pool = realKeys(
                [Key(named: minor), key.neighbors.dominant, key.neighbors.subdominant].compactMap(
                    \.self)
                    + [Key(PitchClass(key.tonic.value - 1)), Key(PitchClass(key.tonic.value + 2))])
            return QuizQuestion(
                id: "circle.relativeMajor.\(minor)", topic: .circleOfFifths,
                rank: abs(key.accidentals) <= 4 ? .intermediate : .advanced,
                prompt: "What is the relative major of \(minor) minor?", answer: key.name,
                others: others(key.name, from: pool),
                explanation:
                    "Go up a minor third from the minor key's tonic: \(minor) up to \(key.tonicName). \(minor) minor and \(key.name) share the same notes."
            )
        }
    }

    private static var accidentalOrder: [QuizQuestion] {
        [("sharp", sharpOrder), ("flat", flatOrder)].flatMap { kind, order in
            (0..<7).map { index in
                QuizQuestion(
                    id: "circle.order.\(kind).\(index + 1)", topic: .circleOfFifths,
                    rank: index < 4 ? .intermediate : .advanced,
                    prompt: index == 0
                        ? "In a key signature, which \(kind) comes first?"
                        : "In a key signature, which \(kind) comes after \(order.prefix(index).joined(separator: ", "))?",
                    answer: order[index],
                    others: [
                        order[(index + 1) % 7], order[(index + 6) % 7], order[(index + 3) % 7],
                    ],
                    explanation:
                        "\(kind.capitalizedFirst)s are added in the order \(order.joined(separator: " ")): each is a fifth \(kind == "sharp" ? "above" : "below") the one before, just like the keys around the circle."
                )
            }
        }
    }

    /// The keys within one sharp or flat of `key`, and their relative minors.
    static func closelyRelated(to key: Key) -> [String] {
        [key.neighbors.subdominant, key.neighbors.dominant].map(\.name)
            + [key, key.neighbors.subdominant, key.neighbors.dominant].map {
                "\($0.relativeMinorName) minor"
            }
    }

    private static var closelyRelated: [QuizQuestion] {
        Key.circle.enumerated().map { index, key in
            let related = closelyRelated(to: key)
            let answer = related[index % related.count]
            // Two to five steps away, on the key's own side of the circle
            // where it can, so the spelling gives nothing away.
            let side = key.accidentals >= 0 ? 1 : -1
            let far = [2, 3, 4, 5].flatMap { [side * $0, -side * $0] }
                .map { Key(PitchClass(key.tonic.value + 7 * $0)) }
                .filter { $0.accidentals * side >= 0 }
                .map(\.name)
            return QuizQuestion(
                id: "circle.closelyRelated.\(key.tonicName)", topic: .circleOfFifths,
                rank: .advanced,
                prompt: "Which key is closely related to \(key.name)?", answer: answer,
                others: others(answer, from: rotated(far, by: index)),
                explanation:
                    "Closely related keys are at most one sharp or flat apart: \(key.name)'s are \(related.joined(separator: ", ")). The others are two or more steps away on the circle."
            )
        }
    }

    private static var enharmonicTrueFalse: [QuizQuestion] {
        let statements = [
            Claim("F♯", "G♭", true), Claim("C♯", "D♭", true), Claim("B", "C♭", true),
            Claim("C♯", "D", false), Claim("F♯", "G", false),
        ]
        return statements.compactMap { claim -> QuizQuestion? in
            let (one, other, isTrue) = (claim.first, claim.second, claim.isTrue)
            guard let first = Key(named: one), let second = Key(named: other) else { return nil }
            return QuizQuestion(
                id: "circle.sameNotes.\(one).\(other)", topic: .circleOfFifths, rank: .expert,
                statement: "\(first.name) and \(second.name) sound the same.",
                isTrue: isTrue,
                explanation:
                    "\(first.name): \(first.spelledScale.joined(separator: " ")). \(second.name): \(second.spelledScale.joined(separator: " ")). "
                    + (isTrue
                        ? "Every note sounds the same; only the spelling differs, so the circle shows both at one spot."
                        : "They are different keys a half step apart; they share only \(shared(first, second)).")
            )
        }
    }

    /// The notes two keys share, by sound: "B and F♯".
    private static func shared(_ first: Key, _ second: Key) -> String {
        let other = Set(second.spelledScale.compactMap { PitchClass(name: $0) })
        let common = first.spelledScale.filter { PitchClass(name: $0).map(other.contains) == true }
        return common.count > 1
            ? common.dropLast().joined(separator: ", ") + " and " + (common.last ?? "")
            : common.first ?? "no notes"
    }

    private static var fifthOfFifth: [QuizQuestion] {
        Key.circle.map { key in
            let five = key.neighbors.dominant
            let fiveOfFive = five.neighbors.dominant
            return QuizQuestion(
                id: "circle.fiveOfFive.\(key.tonicName)", topic: .circleOfFifths, rank: .expert,
                prompt: "In \(key.name), what is the V of V (the dominant's own dominant chord)?",
                answer: fiveOfFive.tonicName,
                others: [five.tonicName, key.spelledScale[5], key.neighbors.subdominant.tonicName],
                explanation:
                    "\(key.name)'s V is \(five.tonicName); a fifth above that is \(fiveOfFive.tonicName). As V of V it is played major (often \(fiveOfFive.tonicName)7), two steps clockwise from \(key.tonicName)."
            )
        }
    }

    /// The roots `steps` fifths up from `key`, spelled on its side of the
    /// circle, the last also named as `target` writes it if that differs.
    private static func fifths(from key: Key, steps: Int, to target: Key) -> String {
        let names = (1...steps).map {
            PitchClass(key.tonic.value + 7 * $0).name(flats: key.accidentals < 0)
        }
        let last = names.last ?? ""
        let suffix = last == target.tonicName ? "" : " (the same as \(target.tonicName))"
        return names.joined(separator: ", ") + suffix
    }

    private static var stepsApart: [QuizQuestion] {
        Key.circle.enumerated().map { index, key in
            let steps = [2, 3, 4, 5, 6][index % 5]
            let other = Key(PitchClass(key.tonic.value + 7 * steps))
            let answer = "\(steps)"
            return QuizQuestion(
                id: "circle.steps.\(key.tonicName).\(other.tonicName)", topic: .circleOfFifths,
                rank: .expert,
                prompt:
                    "What is the fewest steps between \(key.name) and \(other.name) on the circle of fifths?",
                answer: answer,
                others: others(
                    answer,
                    // The fewest steps is never more than 6.
                    from: [steps - 1, steps + 1, steps - 2, steps + 2, 1, 6].filter {
                        (1...6).contains($0)
                    }
                    .map(String.init)),
                explanation:
                    "Count fifths clockwise from \(key.tonicName): \(fifths(from: key, steps: steps, to: other)). That's \(steps) steps; going the other way round would take \(12 - steps)."
            )
        }
    }
}
