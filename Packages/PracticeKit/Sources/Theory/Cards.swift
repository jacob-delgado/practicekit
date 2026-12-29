import Foundation

/// A flash card, generated from music theory, never copied from anywhere.
public struct Card: Hashable, Sendable, Identifiable {
    /// The decks, in the order a beginner meets them.
    public enum Deck: String, CaseIterable, Sendable {
        case fretboard = "Notes on the fretboard"
        case keySignatures = "Key signatures"
        case relativeMinors = "Relative minors"
        case primaryChords = "IV and V in each key"
        case minorChords = "ii, iii and vi in each key"
        case majorChordNotes = "Notes in major chords"
        case minorChordNotes = "Notes in minor chords"
        case seventhChordNotes = "Notes in seventh chords"
        case intervalsByEar = "Intervals by ear"
        case intervalSizes = "Interval sizes"
        case majorScales = "Major scales"
        case circle = "Around the circle of fifths"
        case modesByEar = "Modes by ear"
        case modeColors = "What makes each mode"
        case modesOnEveryHome = "Modes on every home"

        /// Whether its cards are answered by ear, so they play as they
        /// appear; the others are read, their sound an aid.
        public var isHeard: Bool {
            switch self {
            case .intervalsByEar, .modesByEar: true
            case .fretboard, .keySignatures, .relativeMinors, .primaryChords, .minorChords,
                .majorChordNotes, .minorChordNotes, .seventhChordNotes, .intervalSizes,
                .majorScales, .circle,
                .modeColors, .modesOnEveryHome:
                false
            }
        }
    }

    /// What *Play the sound* plays: notes one after another or at once, a
    /// scale over a drone, or chords in turn. Each note is a MIDI note
    /// number (60 is middle C).
    public enum Sound: Hashable, Sendable {
        case melody([Int])
        case chord([Int])
        /// A scale rising over a drone on its first note.
        case overDrone([Int])
        /// Chords strummed one after another.
        case progression([[Int]])
        /// A chord's notes one after another, then together.
        case notesThenChord([Int])
        /// A mode's backing chords, in time, over a bass and a drone on
        /// `homeMIDI`.
        case chordsOverDrone(homeMIDI: Int, [ModeGuide.BackingChord])
    }

    /// The name its reviews are kept under; stable as long as the card is.
    public let id: String
    /// The deck it belongs to.
    public let deck: Deck
    /// The question.
    public let prompt: String
    /// The answer, spelled as music is written.
    public let answer: String
    /// What *Play the sound* plays.
    public let sound: Sound?
    /// How a Fretboard card's answer is counted out, up from the nearest
    /// landmark: "From fret 7, B: C (8), C♯ (9), D (10)"; nil for an
    /// open string, and for every other card.
    public let counting: String?
}

/// The generated card set.
public enum Cards {
    /// Every card, deck by deck.
    public static let all: [Card] =
        fretboard + keySignatures + relativeMinors + chordsInKeys + chordNotes + intervals + scales
        + circle + modeCards

    /// Every card's ID: a review of a card no longer in the set, whose
    /// ID has changed, isn't one of them.
    public static let ids = Set(all.map(\.id))

    private static let stringNames = ["high E", "B", "G", "D", "A", "low E"]

    /// Open string `number` (1 the high E) by its number, the thinnest and
    /// thickest said so, for asking its note: its name would give it away.
    public static func openString(_ number: Int) -> String { openStrings[number - 1] }

    private static let openStrings = [
        "the open 1st string (the thinnest)", "the open 2nd string", "the open 3rd string",
        "the open 4th string", "the open 5th string", "the open 6th string (the thickest)",
    ]
    private static let intervalNames = [
        "minor second", "major second", "minor third", "major third", "perfect fourth", "tritone",
        "perfect fifth", "minor sixth", "major sixth", "minor seventh", "major seventh", "octave",
    ]

    static func card(
        _ deck: Card.Deck, _ id: String, _ prompt: String, _ answer: String, _ sound: Card.Sound?,
        counting: String? = nil
    ) -> Card {
        Card(
            id: "\(deck)-\(id)", deck: deck, prompt: prompt, answer: answer, sound: sound,
            counting: counting)
    }

    /// `cards` in an order of the day: the same all day, another tomorrow,
    /// never the order they were written in, where each answer follows from
    /// the one before (E, F, G… up a string). Each `pass` through a deck
    /// after the first, 0, has another, so a deck asked again isn't
    /// answered from where each card sits.
    public static func inDailyOrder(
        _ cards: [Card], on date: Date, pass: Int = 0, calendar: Calendar = .current
    ) -> [Card] {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let day = (parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
        let seed = pass == 0 ? "\(day)" : "\(day).\(pass)"
        return cards.sorted { mixed($0.id, seed) < mixed($1.id, seed) }
    }

    /// The Fretboard deck in an order of the day, string by string: the
    /// low E string's cards first and then the A string's, where a
    /// beginner learns root notes for barre and power chords; then the
    /// high e, the low E's notes again; then D and G together, where the
    /// octave shapes from the low strings land; then B, tuned apart. On
    /// each, its landmarks first, the open string, the dotted frets and the
    /// 12th, which the rest are counted from.
    public static func fretboardInDailyOrder(
        on date: Date, pass: Int = 0, calendar: Calendar = .current
    ) -> [Card] {
        let strings = [[6], [5], [1], [4, 3], [2]]
        return strings.flatMap { group in
            let cards = group.flatMap(fretboard(onString:))
            let landmarks = cards.filter(isAtALandmark)
            let rest = cards.filter { !isAtALandmark($0) }
            return [landmarks, rest].flatMap {
                inDailyOrder($0, on: date, pass: pass, calendar: calendar)
            }
        }
    }

    /// The frets a player finds without counting: the open string, the
    /// dotted frets and the 12th, an octave up.
    private static let landmarkFrets: Set = [0, 3, 5, 7, 9, 12]

    private static func isAtALandmark(_ card: Card) -> Bool {
        place(of: card).map { landmarkFrets.contains($0.fret) } == true
    }

    /// The Chord Notes decks in an order of the day, the open chords a
    /// beginner plays first (E, Em, A, Am, D, Dm, G, C), then the rest of
    /// the triads; then the open sevenths (E7, A7, D7, G7, C7, B7), then
    /// the rest.
    public static func chordNotesInDailyOrder(
        on date: Date, pass: Int = 0, calendar: Calendar = .current
    ) -> [Card] {
        let openChords: [(Int, ChordShape)] = [
            (4, .major), (4, .minor), (9, .major), (9, .minor), (2, .major), (2, .minor),
            (7, .major), (0, .major),
        ]
        let openSevenths: [(Int, ChordShape)] = [4, 9, 2, 7, 0, 11].map { ($0, .seventh) }
        let open = openChords.map { chordNotes(of: Key(PitchClass($0)), $1) }
        let openSeventhCards = openSevenths.map { chordNotes(of: Key(PitchClass($0)), $1) }
        let firstIDs = Set((open + openSeventhCards).map(\.id))
        let rest = triadNotes.filter { !firstIDs.contains($0.id) }
        let restSevenths = seventhNotes.filter { !firstIDs.contains($0.id) }
        return [open, rest, openSeventhCards, restSevenths].flatMap {
            inDailyOrder($0, on: date, pass: pass, calendar: calendar)
        }
    }

    /// FNV-1a over the day and pass, then the card's id: a scramble that
    /// is the same on every launch, as Swift's own hashing is not. The
    /// seed goes first, so every byte after it carries it through.
    private static func mixed(_ id: String, _ seed: String) -> UInt64 {
        "\(seed)|\(id)".utf8.reduce(UInt64(14_695_981_039_346_656_037)) { hash, byte in
            (hash ^ UInt64(byte)) &* 1_099_511_628_211
        }
    }

    /// Where on the neck a Fretboard card asks about; nil for another card.
    public static func place(of card: Card) -> FretNote? { fretboardPlaces[card.id] }

    /// Each Fretboard card's place on the neck, by its ID.
    private static let fretboardPlaces: [String: FretNote] = Dictionary(
        uniqueKeysWithValues: (1...6).flatMap { string in
            (0...12).compactMap { fret in
                fretboardCard(string: string, fret: fret).map {
                    ($0.id, FretNote(string: string, fret: fret, finger: nil))
                }
            }
        })

    /// The natural notes on each string, frets 0 to 12.
    private static var fretboard: [Card] { (1...6).flatMap(fretboard(onString:)) }

    /// The natural notes on string `string` (1 the high E), frets 0 to 12.
    private static func fretboard(onString string: Int) -> [Card] {
        (0...12).compactMap { fretboardCard(string: string, fret: $0) }
    }

    /// The card asking the note at `fret` on `string`; nil for a sharp or
    /// flat, which the deck leaves out.
    private static func fretboardCard(string: Int, fret: Int) -> Card? {
        let name = Fretboard.pitch(string: string, fret: fret).name()
        guard name.count == 1 else { return nil }
        let place =
            fret == 0
            ? openString(string)
            : "fret \(fret) on the \(stringNames[string - 1]) string"
        return card(
            .fretboard, "\(string)-\(fret)", "Which note is \(place)?", name,
            .melody([Fretboard.openStrings[string - 1] + fret]),
            counting: counting(string: string, fret: fret))
    }

    /// How the note at `fret` on `string` is counted out, a fret a half
    /// step, up from the nearest landmark below it whose note is natural,
    /// so known by name: "From fret 7, B: C (8), C♯ (9), D (10)". Fret 12
    /// is the open string's note again; an open string counts nothing.
    private static func counting(string: Int, fret: Int) -> String? {
        let open = Fretboard.pitch(string: string, fret: 0).name()
        guard fret != 12 else { return "Fret 12 is the open string's \(open), an octave up" }
        guard
            let from = landmarkFrets.filter({
                $0 < fret && Fretboard.pitch(string: string, fret: $0).name().count == 1
            }).max()
        else { return nil }
        let start =
            from == 0
            ? "the open string, \(open)"
            : "fret \(from), \(Fretboard.pitch(string: string, fret: from).name())"
        let steps = (from + 1...fret).map {
            "\(Fretboard.pitch(string: string, fret: $0).name()) (\($0))"
        }
        return "From \(start): \(steps.joined(separator: ", "))"
    }

    private static func tonic(_ key: Key) -> Int { 60 + key.tonic.value }

    private static var keySignatures: [Card] {
        Key.all.map { key in
            let answer = key.signature.isEmpty ? "None" : key.signatureNameAsPlayed
            return card(
                .keySignatures, key.name, "What is the key signature of \(key.name)?", answer,
                .melody(majorScale(key)))
        }
    }

    private static var relativeMinors: [Card] {
        Key.all.map { key in
            let minor = key.relativeMinorName
            return card(
                .relativeMinors, key.name, "What is the relative minor of \(key.name)?",
                "\(minor) minor",
                .chord(triad(key.relativeMinor, quality: .minor)))
        }
    }

    /// IV and V, ii, iii and vi in each key; never I, the key's own chord,
    /// whose card answered itself ("the I chord in D major?", "D").
    private static var chordsInKeys: [Card] {
        Key.circle.flatMap { key in
            [
                (3, Card.Deck.primaryChords), (4, .primaryChords),
                (1, .minorChords), (2, .minorChords), (5, .minorChords),
            ].map { degree, deck in
                let chord = key.chords[degree]
                return card(
                    deck, "\(key.name)-\(degree)",
                    "What is the \(Key.numerals[degree]) chord in \(key.name)?", key.symbol(chord),
                    .chord(triad(chord.root, quality: chord.quality)))
            }
        }
    }

    private static var chordNotes: [Card] { triadNotes + seventhNotes }

    private static var triadNotes: [Card] {
        Key.circle.flatMap { key in [chordNotes(of: key, .major), chordNotes(of: key, .minor)] }
    }

    private static var seventhNotes: [Card] { Key.circle.map { chordNotes(of: $0, .seventh) } }

    /// The chords whose notes the Chord Notes decks ask: a major or minor
    /// triad, or a seventh chord, the dominant seventh a beginner meets
    /// first (A7, E7).
    private enum ChordShape {
        case major, minor, seventh

        var quality: ChordQuality {
            switch self {
            case .major: .major
            case .minor: .minor
            case .seventh: .dominant7
            }
        }

        var deck: Card.Deck {
            switch self {
            case .major: .majorChordNotes
            case .minor: .minorChordNotes
            case .seventh: .seventhChordNotes
            }
        }

        /// What each note is to the root.
        var roles: String {
            switch self {
            case .major: "root, 3rd, 5th"
            case .minor: "root, ♭3rd, 5th"
            case .seventh: "root, 3rd, 5th, ♭7th"
            }
        }
    }

    /// The card asking the notes of `key`'s tonic chord of `shape`, naming
    /// what each note is to the root.
    private static func chordNotes(of key: Key, _ shape: ChordShape) -> Card {
        // Spelled as charts write it (C♯m, not D♭m); the id stays the
        // key's, so reviews from before carry over.
        let chord = Chord(root: key.tonic, quality: shape.quality)
        let notes = Spelling.chord(root: chord.rootName, quality: shape.quality)
        let aside = ([Spelling.playedNotes(in: notes)] + [shape.roles]).compactMap(\.self)
        return card(
            shape.deck, key.tonicName + shape.quality.rawValue,
            "Which notes are in the \(chord.symbol) chord?",
            "\(notes.joined(separator: " ")) (\(aside.joined(separator: "; ")))",
            .notesThenChord(chord.intervalsFromRoot.map { 60 + key.tonic.value + $0 }))
    }

    private static var intervals: [Card] {
        let byEar = (1...12).flatMap { size in
            [57, 64].map { low in
                card(
                    .intervalsByEar, "\(size)-\(low)", "Which interval do you hear?",
                    intervalNames[size - 1].capitalizedFirst, .melody([low, low + size]))
            }
        }
        let sizes = (1...12).map { size in
            card(
                .intervalSizes, "\(size)",
                "How many half steps (frets) are in \(article(intervalNames[size - 1])) \(intervalNames[size - 1])?",
                "\(size) (\(size) \(size == 1 ? "fret" : "frets"))", .melody([60, 60 + size]))
        }
        return byEar + sizes
    }

    private static var scales: [Card] {
        Key.all.map { key in
            let notes = key.spelledScale
            return card(
                .majorScales, key.name, "Which notes are in the \(key.name) scale?",
                listed(notes), .melody(majorScale(key)))
        }
    }

    private static var circle: [Card] {
        Key.circle.flatMap { key in
            [
                card(
                    .circle, "\(key.name)-up", "Which key is a fifth above \(key.name)?",
                    named(key.neighbors.dominant),
                    .chord(triad(key.neighbors.dominant.tonic, quality: .major))),
                card(
                    .circle, "\(key.name)-down", "Which key is a fifth below \(key.name)?",
                    named(key.neighbors.subdominant),
                    .chord(triad(key.neighbors.subdominant.tonic, quality: .major))),
            ]
        }
    }

    /// Notes in a row, then where any with no fret of its own is played:
    /// "C♭ D♭ E♭ F♭ G♭ A♭ B♭ (C♭ played as B, F♭ played as E)".
    static func listed(_ notes: [String]) -> String {
        let row = notes.joined(separator: " ")
        return Spelling.playedNotes(in: notes).map { "\(row) (\($0))" } ?? row
    }

    /// "an" before a vowel sound ("an octave"), otherwise "a".
    private static func article(_ word: String) -> String {
        "ao".contains(word.prefix(1)) ? "an" : "a"
    }

    /// A key's name, with the circle's spelling of the same notes when it
    /// is written the other way: "C♯ major (the same notes as D♭ major)".
    private static func named(_ key: Key) -> String {
        let circle = Key(key.tonic)
        return circle == key ? key.name : "\(key.name) (the same notes as \(circle.name))"
    }

    private static func majorScale(_ key: Key) -> [Int] {
        ScaleType.major.intervals.map { tonic(key) + $0 } + [tonic(key) + 12]
    }

    /// A close triad on `root` from middle C up.
    private static func triad(_ root: PitchClass, quality: ChordQuality) -> [Int] {
        let third = quality == .major ? 4 : 3
        let fifth = quality == .diminished ? 6 : 7
        return [0, third, fifth].map { 60 + root.value + $0 }
    }
}

extension String {
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
