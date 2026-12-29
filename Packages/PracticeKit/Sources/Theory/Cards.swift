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
        case seventhChordNotes = "Notes in 7 chords (E7, A7…)"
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
    /// How the answer is found, shown under it: a Fretboard card's count
    /// up from the nearest landmark, "From fret 7, B: C (fret 8)"; a
    /// chord's count up its key's scale, "D E F♯ G: the 4th note of D
    /// major"; an interval's size and tune, "5 frets: the first two notes
    /// of “Here Comes the Bride”". Nil where the answer says it all.
    public let explanation: String?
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

    private static let intervalNames = [
        "minor second", "major second", "minor third", "major third", "perfect fourth", "tritone",
        "perfect fifth", "minor sixth", "major sixth", "minor seventh", "major seventh", "octave",
    ]

    static func card(
        _ deck: Card.Deck, _ id: String, _ prompt: String, _ answer: String, _ sound: Card.Sound?,
        explanation: String? = nil
    ) -> Card {
        Card(
            id: "\(deck)-\(id)", deck: deck, prompt: prompt, answer: answer, sound: sound,
            explanation: explanation)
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
                    .chord(triad(chord.root, quality: chord.quality)),
                    explanation: countedUp(key, to: degree))
            }
        }
    }

    /// A chord's root counted up `key`'s scale, as a chord in a key is
    /// found: "D E F♯ G: the 4th note of D major".
    private static func countedUp(_ key: Key, to degree: Int) -> String {
        let notes = Array(key.spelledScale.prefix(degree + 1))
        return "\(listed(notes)): the \(ordinal(degree + 1)) note of \(key.name)"
    }

    /// "2nd", "3rd", "4th".
    private static func ordinal(_ number: Int) -> String {
        switch number {
        case 1: "1st"
        case 2: "2nd"
        case 3: "3rd"
        default: "\(number)th"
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
                    intervalNames[size - 1].capitalizedFirst, .melody([low, low + size]),
                    explanation: heard(size))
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

    /// An interval's size in frets, and the start of the tune lesson 3
    /// gives it: "5 frets: the first two notes of “Here Comes the Bride”".
    private static func heard(_ size: Int) -> String {
        let frets = size == 1 ? "1 fret" : "\(size) frets"
        return tunes[size].map { "\(frets): \($0)" } ?? frets
    }

    /// Keys lesson 3's tune for each interval it names, by size.
    private static let tunes = [
        7: "the leap that starts “Twinkle, Twinkle, Little Star”",
        5: "the first two notes of “Here Comes the Bride”",
        4: "the first two notes of “When the Saints Go Marching In”",
        3: "the first two notes of “Greensleeves”",
    ]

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
