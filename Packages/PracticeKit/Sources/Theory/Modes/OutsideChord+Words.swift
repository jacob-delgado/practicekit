extension OutsideChord {
    /// The part of a song an outside chord sounds in alone, and the chords
    /// played there.
    public struct Section: Equatable, Sendable {
        /// Its name: "Verse".
        public let name: String
        /// The chords played in it, in the key heard.
        public let chords: [Chord]

        /// The section called `name`, where `chords` are played.
        public init(name: String, chords: [Chord]) {
            self.name = name
            self.chords = chords
        }
    }

    /// What it does and what to play while it sounds, naming `section`
    /// when it sounds only there: "C (♭VII) is borrowed. While C plays,
    /// play the note C in place of C♯, a fret lower." A section is said to
    /// sound in the borrowing mode when that mode changes one note of the
    /// key's and has every chord played there, and the chord isn't a
    /// diminished one, which colors a moment but sets no mode.
    public func sentence(in section: Section?) -> String {
        words(in: section, say: .written)
    }

    /// ``sentence(in:)`` as VoiceOver should say it: "C major (flat 7)",
    /// "in place of C sharp", "E seven (5 of 5)".
    public func spokenSentence(in section: Section?) -> String {
        Spelling.spoken(words(in: section, say: .spoken))
    }

    /// Why it fits, for someone new to keys: what its numeral counts, and
    /// where it comes from. "♭VII is built on C, a fret below C♯, the 7th
    /// note of the D major scale. It's borrowed from D Mixolydian, which
    /// has the same home note. Songs do this often: strum it as written."
    public var explanation: String { explanation(say: .written) }

    /// ``explanation`` as VoiceOver should say it.
    public var spokenExplanation: String { Spelling.spoken(explanation(say: .spoken)) }

    private func words(in section: Section?, say: Say) -> String {
        [summary(in: section, say: say), playing(say: say), resolution].compactMap { $0 }
            .joined(separator: " ")
    }

    /// What it does: "The verse borrows C (♭VII), so it sounds
    /// Mixolydian.", "E7 (V of V) leads to A."
    private func summary(in section: Section?, say: Say) -> String {
        let place = section.map { Self.place($0.name) }
        let chord = say.chord(named)
        let numbered = "\(chord) (\(say.numeral(named.numeral)))"
        switch role {
        case .borrowed(let mode):
            guard let place, let section else { return "\(numbered) is borrowed." }
            let sounds =
                sounds(in: mode, all: section.chords)
                ? ", so it sounds \(mode.plainName ?? mode.name)" : ""
            return "\(Self.capitalized(place)) borrows \(numbered)\(sounds)."
        case .leads(let target):
            let five = say.numeral("V")
            let into = "\(say.numeral(target.degreeNumeral))"
            return Self.said(
                in: place, "\(chord) (\(five) of \(into)) leads to \(say.chord(target)).")
        case .passing(let target):
            let way = isBelow(target) ? "up" : "down"
            return Self.said(
                in: place, "\(chord) (passing) steps \(way) into \(say.chord(target)).")
        case .outside:
            return Self.said(in: place, "\(numbered) is outside the key.")
        }
    }

    /// Whether a section of `chords` sounds in `mode`: it changes one note
    /// of the key's, has every chord played there, and lends more than a
    /// diminished chord.
    private func sounds(in mode: Mode, all chords: [Chord]) -> Bool {
        let borrowing = ModalScale(home: key.home, mode: mode)
        return ![.diminished, .minor7Flat5].contains(named.chord.quality)
            && key.notesChanged(to: mode) == 1 && chords.allSatisfy(borrowing.hasEveryNote(of:))
    }

    /// What to play while it sounds: "While C plays, play the note C in
    /// place of C♯, a fret lower."
    private func playing(say: Say) -> String? {
        guard !changes.isEmpty else { return nil }
        let notes = changes.count == 1 ? "the note" : "the notes"
        let frets = Set(changes.map(\.frets))
        let hint = frets.count == 1 ? frets.first.map(Self.fretHint) ?? "" : ""
        let played = Self.list(changes.map(\.played))
        return "While \(say.chord(named)) plays, play \(notes) \(played) in place of "
            + "\(Self.list(changes.map(\.instead)))\(hint)."
    }

    /// Where a leading or passing chord's changed note goes: "G♯ steps up
    /// to A."
    private var resolution: String? {
        let target: NamedChord
        switch role {
        case .leads(let into), .passing(let into): target = into
        case .borrowed, .outside: return nil
        }
        for change in changes {
            guard let played = PitchClass(name: change.note) else { continue }
            for step in [1, -1] {
                let landing = target.notes.first {
                    PitchClass(name: $0) == PitchClass(played.value + step)
                }
                if let landing {
                    return
                        "\(change.played) steps \(step > 0 ? "up" : "down") to \(Spelling.glossed(landing))."
                }
            }
        }
        return nil
    }

    private func explanation(say: Say) -> String {
        let chord = say.chord(named)
        let home = key.notes[0]
        switch role {
        case .leads(let target):
            let five = key.spell(PitchClass(key.home.value + 7))
            return "\(chord) is \(say.chord(target))'s own \(say.numeral("V")): it pulls to "
                + "\(say.chord(target)) as \(five) pulls home to \(home)."
        case .passing(let target):
            let below = isBelow(target)
            return "\(chord) is a diminished chord a fret \(below ? "below" : "above") "
                + "\(say.chord(target)): it sounds tense, then slides \(below ? "up" : "down") into it."
        case .borrowed(let mode):
            let lender = ModalScale(home: key.home, mode: mode).everydayName
            return "\(builtOn(say: say)) It's borrowed from \(lender), which has the same home "
                + "note. Songs do this often: strum it as written."
        case .outside:
            return "\(builtOn(say: say)) It's outside \(key.everydayName) and the modes it "
                + "usually borrows from, but songs use such chords now and then: strum it as "
                + "written."
        }
    }

    /// What its numeral counts: "♭VII is built on C, a fret below C♯, the
    /// 7th note of the D major scale."
    private func builtOn(say: Say) -> String {
        let steps = named.steps
        let home = key.notes[0]
        let scaleNote = Spelling.name(
            PitchClass(key.home.value + NamedChord.major[steps]), stepsAbove: home, steps: steps)
        let ordinal = ["1st", "2nd", "3rd", "4th", "5th", "6th", "7th"][steps]
        let degree = "the \(ordinal) note of the \(home) major scale"
        let root = named.notes.first ?? named.name
        let numeral = say.numeral(named.numeral)
        guard let rootPitch = PitchClass(name: root), let notePitch = PitchClass(name: scaleNote),
            rootPitch != notePitch
        else { return "\(numeral) is built on \(Spelling.glossed(root)), \(degree)." }
        let below = PitchClass(notePitch.value - rootPitch.value).value < 6
        return "\(numeral) is built on \(Spelling.glossed(root)), a fret "
            + "\(below ? "below" : "above") \(Spelling.glossed(scaleNote)), \(degree)."
    }

    /// Whether its root is below `target`'s, which it passes into.
    private func isBelow(_ target: NamedChord) -> Bool {
        target.chord.root == PitchClass(named.chord.root.value + 1)
    }

    /// "the verse", "part 2".
    private static func place(_ section: String) -> String {
        let lower = section.lowercased()
        return lower.hasPrefix("part ") ? lower : "the \(lower)"
    }

    /// `sentence`, after "In the bridge, " when it sounds only there.
    private static func said(in place: String?, _ sentence: String) -> String {
        place.map { "In \($0), \(sentence)" } ?? sentence
    }

    private static func capitalized(_ text: String) -> String {
        text.prefix(1).uppercased() + text.dropFirst()
    }

    /// ", a fret lower", ", 2 frets higher".
    private static func fretHint(_ frets: Int) -> String {
        let count = abs(frets) == 1 ? "a fret" : "\(abs(frets)) frets"
        return ", \(count) \(frets < 0 ? "lower" : "higher")"
    }

    /// "C", "E♭ and B♭", "A, B and C".
    private static func list(_ items: [String]) -> String {
        guard let last = items.last, items.count > 1 else { return items.last ?? "" }
        return items.dropLast().joined(separator: ", ") + " and " + last
    }
}

/// How a line names chords and numerals: as written, or as VoiceOver
/// should say them.
private enum Say {
    case written
    case spoken

    func chord(_ named: NamedChord) -> String {
        switch self {
        case .written: named.name
        case .spoken: Spelling.spoken(chord: named.chord, as: named.name)
        }
    }

    func numeral(_ numeral: String) -> String {
        switch self {
        case .written: numeral
        case .spoken: Spelling.spoken(numeral: numeral)
        }
    }
}
