/// A mode on a home note, spelled the way it is written: one letter a
/// note, and the spelling with fewer sharps and flats when a home can be
/// written two ways (G♭ Lydian, not F♯ Lydian's seven sharps); a tie is
/// written as the mode's own major or minor key is (G♯ Dorian, as G♯ minor).
/// A mode on a home is written one way however it is reached, so along the
/// row of modes home is renamed only where that spelling changes (D♭
/// Mixolydian, then C♯ Dorian).
public struct ModalScale: Hashable, Sendable {
    /// What makes a mode differ from major or minor on its home.
    public struct Change: Hashable, Sendable {
        /// The degree as written against major: "♭7", "♯4", or "♮6" where
        /// minor would flatten it.
        public let degree: String
        /// The note the mode has.
        public let note: String
        /// The note major or minor has there instead.
        public let instead: String

        /// The change to `note` at `degree`, where the yardstick has `instead`.
        public init(degree: String, note: String, instead: String) {
            self.degree = degree
            self.note = note
            self.instead = instead
        }

        /// The degree as a sentence says it: "♭7", "♯4", but "raised 6th"
        /// for Dorian's "♮6", whose natural sign beside a sharp note (F♯
        /// Dorian's D♯) would read as a contradiction.
        public var said: String {
            degree.hasPrefix("♮") ? Self.words(for: degree) : degree
        }

        /// A degree in words: "♭7" is the "flat 7th", and Lydian's "♯4"
        /// and Dorian's "♮6" the "raised 4th" and "raised 6th", as each is
        /// a note of major or minor raised a half step.
        public static func words(for degree: String) -> String {
            let accidentals: [Character: String] = ["♭": "flat", "♯": "raised", "♮": "raised"]
            guard let sign = degree.first, let accidental = accidentals[sign],
                let number = Int(degree.dropFirst())
            else { return degree }
            let ordinal = [1: "1st", 2: "2nd", 3: "3rd"][number] ?? "\(number)th"
            return "\(accidental) \(ordinal)"
        }
    }

    /// How one step darker changes things: one note lowered a half step,
    /// written as the brighter mode was.
    public struct DarkerStep: Hashable, Sendable {
        /// The brighter mode on the same home, as it is written.
        public let brighter: String
        /// The note lowered, as the brighter mode writes it.
        public let from: String
        /// The note it becomes, as this mode writes it.
        public let to: String
        /// The degree lowered, as this mode labels it.
        public let degree: String
        /// Whether home is written another way from here (G♭ to F♯).
        public let rewritesHome: Bool

        /// The step from `brighter`, `from` becoming `to` at `degree`.
        public init(brighter: String, from: String, to: String, degree: String, rewritesHome: Bool)
        {
            self.brighter = brighter
            self.from = from
            self.to = to
            self.degree = degree
            self.rewritesHome = rewritesHome
        }
    }

    /// The home note's pitch.
    public let home: PitchClass
    /// The mode.
    public let mode: Mode
    /// The seven notes, home first, spelled.
    public let notes: [String]

    /// `mode` on `home`.
    public init(home: PitchClass, mode: Mode) {
        self.home = home
        self.mode = mode
        notes = Self.spell(home: home, mode: mode)
    }

    /// "G Mixolydian".
    public var name: String { "\(notes[0]) \(mode.name)" }

    /// The same mode moved by `shift`, spelled as any scale is: a song in
    /// G played up 2 is in A, up 1 in A♭.
    public func shifted(by shift: KeyShift) -> ModalScale {
        ModalScale(home: PitchClass(home.value + shift.semitones), mode: mode)
    }

    /// The pitches, home first.
    public var pitches: [PitchClass] { mode.intervals.map { PitchClass(home.value + $0) } }

    /// `pitch` as the scale writes it: one of its notes as spelled, any
    /// other by its degree (``Spelling/degreeName(_:home:homeName:)``).
    public func spell(_ pitch: PitchClass) -> String {
        pitches.firstIndex(of: pitch).map { notes[$0] }
            ?? Spelling.degreeName(pitch, home: home, homeName: notes[0])
            ?? pitch.name(flats: parent.usesFlats)
    }

    /// The root of `chord` as the scale writes it: one of its notes as
    /// spelled, any other by its degree, a diminished chord's raised
    /// (``Spelling/degreeName(ofRootOf:home:homeName:)``).
    public func spell(rootOf chord: Chord) -> String {
        pitches.firstIndex(of: chord.root).map { notes[$0] }
            ?? Spelling.degreeName(ofRootOf: chord, home: home, homeName: notes[0])
            ?? chord.root.name(flats: parent.usesFlats)
    }

    /// `pitch` as the mode circle writes it: as this scale writes it when
    /// it is one of its notes, so the family on the arc reads as its key
    /// does (C♯ and G♯ beside C♯ Phrygian, never D♭ and A♭); any other as
    /// the circle of fifths writes its key, which the note shows.
    public func circleName(_ pitch: PitchClass) -> String {
        pitches.firstIndex(of: pitch).map { notes[$0] } ?? Key(pitch).tonicName
    }

    /// The major key whose modes the note `pitch` on the mode circle
    /// shows: the key written as the note is (``circleName(_:)``), G♭ beside
    /// G♭ Lydian; else the circle of fifths' key there, so a note written C♯
    /// shows D♭ major's, never C♯ major's seven sharps.
    public func familyKey(at pitch: PitchClass) -> Key {
        let name = circleName(pitch)
        return Key.all.first { $0.tonicName == name && $0.signature.count < 7 } ?? Key(pitch)
    }

    /// Whether its third is minor: Dorian, Aeolian, Phrygian, Locrian.
    public var isMinor: Bool { mode.intervals.contains(3) }

    /// Each note's degree against major: 1, 2, ♭3 and so on.
    public var degrees: [String] {
        let major = ScaleType.major.intervals
        return zip(mode.intervals, major).enumerated().map { index, pair in
            let offset = pair.0 - pair.1
            return (offset < 0 ? "♭" : offset > 0 ? "♯" : "") + "\(index + 1)"
        }
    }

    /// The major key with the same notes, written to match them (G♭, not
    /// F♯, for D♭ Mixolydian).
    public var parent: Key {
        let name = notes[(7 - mode.degreeInParent) % 7]
        return Key(named: name) ?? Key(PitchClass(home.value - mode.intervals[0]))
    }

    /// Whether it plays `key`'s notes, as G Mixolydian plays C major's.
    public func playsTheNotes(of key: Key) -> Bool { parent.tonic == key.tonic }

    /// Whether it's at home on `key`'s home with other notes, as G
    /// Mixolydian and G minor are beside G major, and E Dorian beside E
    /// minor.
    public func sharesOnlyTheHome(of key: ModalScale) -> Bool {
        home == key.home && !playsTheNotes(of: key.parent)
    }

    /// Its everyday name and what it plays where `key`, a major or minor
    /// on the same home, has other notes, as the key's list of songs says
    /// it after one: "G Mixolydian: F, not F♯" beside G major. Written from
    /// the key's home where that needs no double sharp or flat, so it
    /// reads against the key's notes. Nil for a scale on another home, or
    /// with the key's own notes.
    public func named(beside key: ModalScale) -> String? {
        guard home == key.home else { return nil }
        let keys = key.notes
        let respelled = ModalScale(home: home, mode: mode, writtenAs: keys[0])
        let written = respelled.notes.contains(where: Spelling.isDouble) ? self : respelled
        let differ = zip(written.notes, keys).filter {
            PitchClass(name: $0) != PitchClass(name: $1)
        }
        guard !differ.isEmpty else { return nil }
        let these = Self.listed(differ.map { Spelling.played($0.0) })
        let those = Self.listed(differ.map { Spelling.played($0.1) })
        return "\(written.everydayName): \(these), not \(those)"
    }

    /// Its everyday name as `key`'s list of songs in its notes says it
    /// after one, with what its home asks of a player when it isn't the
    /// key's: "D Mixolydian: end phrases on D" under G major, "E♯ Locrian:
    /// end phrases on E♯ (played as F)" under F♯ major, "G major" under
    /// itself.
    public func listed(under key: ModalScale) -> String {
        home == key.home
            ? everydayName : "\(everydayName): end phrases on \(Spelling.played(notes[0]))"
    }

    /// The heading over the person's songs on its home in other notes:
    /// "Your other songs on G", "Your other songs on C♭ (played as B)".
    public var otherSongsOnItsHomeHeading: String {
        "Your other songs on \(Spelling.played(notes[0]))"
    }

    /// "B♭, E♭ and F". Joined by hand, not by the locale's list format:
    /// the app is in English.
    private static func listed(_ notes: [String]) -> String {
        guard let last = notes.last, notes.count > 1 else { return notes.first ?? "" }
        return notes.dropLast().joined(separator: ", ") + " and " + last
    }

    /// What makes it differ from major or minor on the same home; none for
    /// major and minor themselves.
    public var changes: [Change] {
        let yardstick = ModalScale(home: home, mode: mode.yardstick, writtenAs: notes[0])
        let yardstickDegrees = yardstick.degrees
        return zip(mode.intervals, mode.yardstick.intervals).enumerated()
            .filter { $0.element.0 != $0.element.1 }
            .map { index, _ in
                let degree = degrees[index]
                let written =
                    yardstickDegrees[index].hasPrefix("♭") && degree.first?.isNumber == true
                return Change(
                    degree: written ? "♮" + degree : degree, note: notes[index],
                    instead: yardstick.notes[index])
            }
    }

    /// The notes that make it a mode, as the fretboard's key names its
    /// diamonds: "F (♭7): the note that turns G major into G Mixolydian".
    /// Where its major or minor would need a double sharp or flat, the
    /// notes are set against it by their step alone: "F♯ (♭2) and B (♭5):
    /// the notes that make E♯ Locrian, each a half step under minor’s". Nil
    /// for major and minor themselves.
    public var whatMakesIt: String? {
        let changes = changes
        guard !changes.isEmpty else { return nil }
        // At most two: Locrian's ♭2 and ♭5. Joined by hand, not by the
        // locale's list format: the app is in English.
        let notes = changes.map(Self.saidWithItsFret).joined(separator: " and ")
        let plain = mode.yardstick.plainName ?? mode.yardstick.name
        if yardstickNeedsADouble {
            let these = changes.count == 1 ? "the note that makes" : "the notes that make"
            let step = "\(changes.count == 1 ? "" : "each ")a half step"
            let side = raises.first == true ? "above" : "under"
            return "\(notes): \(these) \(name), \(step) \(side) \(plain)’s"
        }
        let these = changes.count == 1 ? "the note that turns" : "the notes that turn"
        return "\(notes): \(these) \(self.notes[0]) \(plain) into \(name)"
    }

    /// "F (♭7)", or "C♭ (♭7, played as B)" where the note has no fret of
    /// its own.
    private static func saidWithItsFret(_ change: Change) -> String {
        let played = Spelling.playedAs(change.note).map { ", played as \($0)" } ?? ""
        return "\(change.note) (\(change.said)\(played))"
    }

    /// Whether each change raises a note of major or minor, in the order
    /// ``changes`` lists them; else it lowers one.
    var raises: [Bool] {
        zip(mode.intervals, mode.yardstick.intervals).filter { $0 != $1 }.map { $0 > $1 }
    }

    /// Whether its major or minor, spelled from home as it writes home,
    /// needs a double sharp or flat: E♯ minor's F𝄪 beside E♯ Locrian.
    var yardstickNeedsADouble: Bool {
        ModalScale(home: home, mode: mode.yardstick, writtenAs: notes[0]).notes.contains(
            where: Spelling.isDouble)
    }

    /// The step from the next brighter mode on this home, as any mode is
    /// written; nil for Lydian.
    public var darkerStep: DarkerStep? {
        guard mode.brightness > 0 else { return nil }
        return darkerStep(from: ModalScale(home: home, mode: Mode.allCases[mode.brightness - 1]))
    }

    /// The step from `brighter`, the next brighter mode on this home as it
    /// is written; nil if it isn't that mode.
    public func darkerStep(from brighter: ModalScale) -> DarkerStep? {
        guard brighter.home == home, brighter.mode.brightness == mode.brightness - 1 else {
            return nil
        }
        let brighterPitches = brighter.pitches
        guard let index = pitches.indices.first(where: { pitches[$0] != brighterPitches[$0] })
        else { return nil }
        return DarkerStep(
            brighter: brighter.name, from: brighter.notes[index], to: notes[index],
            degree: degrees[index], rewritesHome: brighter.notes[0] != notes[0])
    }

    /// The pentatonic it grows from and the notes it adds: major's for the
    /// bright modes, minor's for the dark ones; nil for Locrian, whose flat
    /// fifth is in neither.
    public var fromPentatonic: PentatonicBase? {
        let type: ScaleType = mode.isMajor ? .majorPentatonic : .minorPentatonic
        let pentatonic = Scale(key: home, type: type)
        guard pentatonic.pitchClasses.allSatisfy(pitches.contains) else { return nil }
        let added = zip(notes, pitches).filter { !pentatonic.contains($0.1) }.map(\.0)
        return PentatonicBase(
            pentatonic: pentatonic, name: "\(notes[0]) \(type.name)", added: added)
    }

    /// The chord on each degree, with its numeral: triads, or sevenths.
    public func chords(sevenths: Bool = false) -> [ModeChord] {
        (0..<7).map { ModeChord(scale: self, degree: $0, sevenths: sevenths) }
    }

    /// Home, away and home again: I, IV, V, I; a minor key's i, iv, V7,
    /// i, its V the major's on its home, as most songs in it play it, the
    /// leading tone pulling home.
    public var cadence: [ModeChord] {
        let chords = chords()
        let five = mode == .aeolian ? homeMajor.chords(sevenths: true)[4] : chords[4]
        return [chords[0], chords[3], five, chords[0]]
    }

    /// The loop of four chords so many songs ride, home first: a major's
    /// I, V, vi, IV ("G", "D", "Em", "C"), a minor's the same four from
    /// its home, i, ♭VI, ♭III, ♭VII. Nil for the other modes.
    public var fourChordLoop: [ModeChord]? {
        let degrees: [Int]
        switch mode {
        case .ionian: degrees = [0, 4, 5, 3]
        case .aeolian: degrees = [0, 5, 2, 6]
        case .lydian, .mixolydian, .dorian, .phrygian, .locrian: return nil
        }
        let chords = chords()
        return degrees.map { chords[$0] }
    }

    /// The major on this scale's home, home written as it is here.
    var homeMajor: ModalScale { ModalScale(home: home, mode: .ionian, writtenAs: notes[0]) }
}

/// A pentatonic box and the two notes a mode adds to it.
public struct PentatonicBase: Hashable, Sendable {
    /// The pentatonic on the same home.
    public let pentatonic: Scale
    /// Its name, home written as the mode writes it: "G♭ major pentatonic".
    public let name: String
    /// The mode's two other notes, in scale order.
    public let added: [String]
}

extension ModalScale {
    /// `mode` on `home`, home written `name`: for comparing against major or
    /// minor on the same written home.
    init(home: PitchClass, mode: Mode, writtenAs name: String) {
        self.home = home
        self.mode = mode
        notes = Self.notes(from: name, mode: mode)
    }

    /// Each note on the next letter from `homeName`.
    static func notes(from homeName: String, mode: Mode) -> [String] {
        guard let home = PitchClass(name: homeName) else { return [] }
        return mode.intervals.enumerated().map { degree, interval in
            Spelling.name(PitchClass(home.value + interval), stepsAbove: homeName, steps: degree)
        }
    }

    /// The spelling with the fewest sharps and flats and no double ones; a
    /// tie takes the name of the mode's own key: the major key's for the
    /// bright modes, the minor key's for the dark ones. A teacher and a
    /// musician agree that "A♭ minor with F", seven flats and an F♭ beside
    /// "G♯ minor", is a key nobody writes.
    static func spell(home: PitchClass, mode: Mode) -> [String] {
        let circleName = Key(home).tonicName
        let keyName =
            mode.isMajor
            ? circleName : home.name(flats: ScaleType.naturalMinor.flatRoots.contains(home.value))
        let candidates = [
            circleName, Key(home).enharmonic?.tonicName, home.name(flats: true),
            home.name(flats: false),
        ]
        .compactMap { $0 }
        let spellings = candidates.map { notes(from: $0, mode: mode) }
            .filter { !$0.contains(where: Spelling.isDouble) }
        let marks = { (notes: [String]) in
            notes.filter { $0.contains("♯") || $0.contains("♭") }.count
        }
        return spellings.min {
            marks($0) < marks($1)
                || (marks($0) == marks($1) && $0[0] == keyName && $1[0] != keyName)
        }
            ?? notes(from: circleName, mode: mode)
    }
}
