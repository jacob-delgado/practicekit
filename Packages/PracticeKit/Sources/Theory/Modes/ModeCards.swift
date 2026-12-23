/// The modes' flash cards: telling them apart by ear, what makes each one,
/// and each mode on every home. A mode's own cards ask about it on a home
/// other than the one the page shows, so the answer is never on screen.
extension Cards {
    /// Every mode card, deck by deck.
    static let modeCards: [Card] = modesByEar + modeColors + modesOnEveryHome

    /// Telling the modes apart: by ear, and by what makes each one.
    public static let modes: [Card] = modesByEar + modeColors

    /// The decks the mode cards are in.
    private static let modeDecks = Set(modeCards.map(\.deck))

    /// The cards about `key`, leaving out the modes made of its notes. A
    /// key the circle writes the other way (C♯ major, D♭ on the circle)
    /// gets the circle spelling's cards too, as the chord and circle cards
    /// are written for the circle's twelve.
    public static func about(_ key: Key) -> [Card] {
        let names = Set([key.name, Key(key.tonic).name])
        return all.filter { card in
            !modeDecks.contains(card.deck)
                && names.contains { card.prompt.contains($0) || card.answer == $0 }
        }
    }

    /// The cards about `key` for a page showing `shown` on `ring`, leaving
    /// out any card that names `shown` or whose answer is the home chord
    /// shown: the page answers it, as G major's neighbors line answers "a
    /// fifth above G major?", its own key "a fifth below D major?" and its
    /// I chord "the IV chord in D major?"; E minor's, at G's place, its i
    /// chord "the ii chord in D major?".
    public static func about(_ key: Key, besides shown: Key, on ring: Key.Ring = .major) -> [Card] {
        let names = Set([shown.name, Key(shown.tonic).name])
        let homeChord = shown.scale(on: ring).chords()[0].chord
        return about(key).filter { card in
            !names.contains { card.prompt.contains($0) || card.answer.contains($0) }
                && Chord(symbol: card.answer) != homeChord
        }
    }

    /// The cards about `modal` itself: what changes, whose notes, which
    /// chords give it away.
    public static func about(_ modal: ModalScale) -> [Card] {
        let id = "\(modal.home.value)-\(modal.mode.rawValue)"
        return modesOnEveryHome.filter { $0.id.hasPrefix("\(Card.Deck.modesOnEveryHome)-\(id)-") }
    }

    /// The scale from home in the guitar's middle octave to the octave above.
    private static func rising(_ modal: ModalScale) -> [Int] {
        let start = 48 + modal.home.value
        return modal.mode.intervals.map { start + $0 } + [start + 12]
    }

    /// "minor with F♯, the raised 6th", or "plain major".
    private static func color(of modal: ModalScale) -> String {
        let yardstick = modal.mode.isMajor ? "major" : "minor"
        guard !modal.changes.isEmpty else {
            return "plain \(modal.mode.isMajor ? "major" : "natural minor")"
        }
        return "\(yardstick) with "
            + modal.changes.map { "\($0.note), the \($0.said)" }.joined(separator: " and ")
    }

    /// The modes a beginner drills or measures against, heard by ear.
    private static let heardModes: [Mode] = [
        .dorian, .mixolydian, .phrygian, .lydian, .ionian, .aeolian,
    ]

    /// A drone, then a scale over it: which mode? One for each heard mode,
    /// written on A, and heard on a home drawn for each showing
    /// (``heard(_:as:)``): on a home of its own, a mode would be named by
    /// its drone's note before a note of it was heard.
    private static var modesByEar: [Card] {
        heardModes.map { mode in
            earCard(mode, as: ModeHearing(home: PitchClass(9), sound: .scale))
        }
    }

    /// `card` as heard through `hearing`: a Which Mode card on its home and
    /// sound, with the answer named there ("D Dorian: minor with B, the
    /// raised 6th"); any other card as it is. Its reviews stay its own.
    public static func heard(_ card: Card, as hearing: ModeHearing) -> Card {
        guard let mode = heardModes.first(where: { card.id == earCardID($0) }) else { return card }
        return earCard(mode, as: hearing)
    }

    /// Which Mode's cards keep the IDs they had when each was heard on A
    /// alone (A is pitch 9), so the reviews saved then still count.
    private static let earCardHome = 9

    private static func earCardID(_ mode: Mode) -> String {
        "\(Card.Deck.modesByEar)-\(earCardHome)-\(mode.rawValue)"
    }

    private static func earCard(_ mode: Mode, as hearing: ModeHearing) -> Card {
        let modal = ModalScale(home: hearing.home, mode: mode)
        let (over, sound): (String, Card.Sound) =
            switch hearing.sound {
            case .scale: ("a scale", .overDrone(rising(modal)))
            case .chords:
                (
                    "chords",
                    .chordsOverDrone(
                        homeMIDI: 36 + hearing.home.value,
                        ModeGuide.backing(of: ModalScale(home: hearing.home, mode: mode)))
                )
            }
        return Card(
            id: earCardID(mode), deck: .modesByEar,
            // Both names: each mode spells its home as its parent key does,
            // so one spelling (G♭ only in Lydian) would give it away.
            prompt:
                "Listen: a drone on \(hearing.home.bothNames), then \(over) over it. Which mode?",
            answer: "\(modal.name): \(color(of: modal))", sound: sound)
    }

    /// Which mode is major with a flat 7th (♭7)? One for each mode that
    /// differs from major or minor, heard on the home C major's notes give
    /// it, in the words and signs the mode's summary uses.
    private static var modeColors: [Card] {
        Key(PitchClass(0)).modes.filter { !$0.mode.isYardstick }.map { modal in
            let changes = modal.changes.map {
                "a \(ModalScale.Change.words(for: $0.degree)) (\($0.degree))"
            }
            let yardstick = modal.mode.isMajor ? "major" : "minor"
            return card(
                .modeColors, modal.mode.rawValue,
                "Which mode is \(yardstick) with \(changes.joined(separator: " and "))?",
                modal.mode.name, .overDrone(rising(modal)))
        }
    }

    /// Each mode on each of the twelve homes: what changes from major or
    /// minor, whose notes it has (but Ionian's are its own), and which mode
    /// a home and chords make.
    private static var modesOnEveryHome: [Card] {
        (0..<12).flatMap { home in
            Mode.allCases.flatMap { mode in
                cards(on: ModalScale(home: PitchClass(home), mode: mode))
            }
        }
    }

    private static func cards(on modal: ModalScale) -> [Card] {
        let id = "\(modal.home.value)-\(modal.mode.rawValue)"
        let home = modal.notes[0]
        let sound = Card.Sound.overDrone(rising(modal))
        let changes =
            modal.changes.isEmpty
            ? card(
                .modesOnEveryHome, "\(id)-changes", "What is \(modal.name) better known as?",
                "\(home) \(modal.mode.isMajor ? "major" : "natural minor")", sound)
            : card(
                .modesOnEveryHome, "\(id)-changes",
                "Which \(modal.changes.count > 1 ? "notes make" : "note makes") \(modal.name) different from \(home) \(modal.mode.isMajor ? "major" : "minor")?",
                modal.changes.map { "\($0.note) instead of \($0.instead) (the \($0.said))" }
                    .joined(separator: " and "), sound)
        let parent = card(
            .modesOnEveryHome, "\(id)-parent",
            "\(modal.name) has the same notes as which major key?", modal.parent.name, sound)
        // Ionian's notes are its own key's: nothing to ask.
        let named =
            modal.mode == .ionian
            ? [changes, chordsCard(modal, id: id)] : [changes, parent, chordsCard(modal, id: id)]
        // The changed degrees, in the order `changes` lists them.
        let changed = zip(modal.mode.intervals, modal.mode.yardstick.intervals).enumerated()
            .filter { $0.element.0 != $0.element.1 }.map(\.offset)
        return named
            + zip(modal.changes, changed).map { change, degree in
                onTheNeck(change, at: modal.pitches[degree], of: modal, id: id)
            }
    }

    /// Where the note that makes `modal`, sounding `pitch`, sits on the
    /// low E string, from its home there: home and the note as near each
    /// other as frets 0 to 12 allow, as a shape the hand learns ("2 frets
    /// below G"). An E home is the open string or fret 12, whichever is
    /// nearer.
    private static func onTheNeck(
        _ change: ModalScale.Change, at pitch: PitchClass, of modal: ModalScale, id: String
    ) -> Card {
        let lowE = Fretboard.openStrings[5]
        let places = { (fret: Int) in [fret, fret + 12].filter { $0 <= 12 } }
        let pairs = places(fret(of: modal.home, on: lowE)).flatMap { home in
            places(fret(of: pitch, on: lowE)).map { (home: home, note: $0) }
        }
        let nearest = pairs.min { abs($0.note - $0.home) < abs($1.note - $1.home) } ?? pairs[0]
        let home = modal.notes[0]
        let homePlace = nearest.home == 0 ? "is the open string" : "is at fret \(nearest.home)"
        let distance = abs(nearest.note - nearest.home)
        return card(
            .modesOnEveryHome, "\(id)-neck-\(change.degree)",
            "On the low E string, \(home) \(homePlace). Where is \(change.note), the \(change.said) that makes \(modal.name)?",
            "Fret \(nearest.note), \(distance) \(distance == 1 ? "fret" : "frets") \(nearest.note < nearest.home ? "below" : "above") \(home)",
            .melody([lowE + nearest.home, lowE + nearest.note]))
    }

    /// The lowest fret, 0 to 11, sounding `pitch` on a string tuned to
    /// `open` (MIDI).
    private static func fret(of pitch: PitchClass, on open: Int) -> Int {
        (pitch.value - open % 12 + 12) % 12
    }

    /// Home and the backing chords: which mode, and what gives it away.
    private static func chordsCard(_ modal: ModalScale, id: String) -> Card {
        let backing = ModeGuide.backing(of: modal)
        let names = backing.map {
            $0.symbol.split(separator: "/").first.map(String.init) ?? $0.symbol
        }
        return card(
            .modesOnEveryHome, "\(id)-chords",
            "Home \(modal.notes[0]), chords \(names.joined(separator: " – ")). Which mode?",
            "\(modal.name): \(giveaway(modal, backing: backing, names: names))",
            .progression(backing.map(\.tonesMIDI)))
    }

    /// "the C chord holds C, the ♭7."; for Locrian, its diminished home
    /// chord; for major and minor, that they are plain.
    private static func giveaway(
        _ modal: ModalScale, backing: [ModeGuide.BackingChord], names: [String]
    ) -> String {
        if modal.mode == .locrian {
            return "its home chord, \(names.first ?? ""), is diminished."
        }
        guard let chord = backing.dropFirst().first, let name = names.dropFirst().first,
            !modal.changes.isEmpty
        else { return color(of: modal) + "." }
        let held = modal.changes.filter { change in
            chord.chord.pitches.contains { PitchClass(name: change.note) == $0 }
        }
        let notes = held.map { "\($0.note), the \($0.said)" }.joined(separator: " and ")
        return "the \(name) chord holds \(notes)."
    }
}
