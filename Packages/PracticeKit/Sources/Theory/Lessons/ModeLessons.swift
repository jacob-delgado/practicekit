extension TheoryLesson {
    /// The Modes chapter, from one note changed to the family on the
    /// circle, told on `home`.
    public static func modes(home: PitchClass) -> [TheoryLesson] {
        let mixolydian = ModalScale(home: home, mode: .mixolydian)
        let dorian = ModalScale(home: home, mode: .dorian)
        return [
            oneNoteChanged(mixolydian),
            mixolydianLesson(mixolydian),
            dorianLesson(dorian),
            lydianLesson(ModalScale(home: home, mode: .lydian)),
            phrygianLesson(ModalScale(home: home, mode: .phrygian)),
            songByOneChord(home: home),
            TheoryLesson(
                id: "modes.locrian", chapter: .modes, title: "Locrian, explained",
                text:
                    "Locrian is minor with its 2nd and 5th lowered, so its home chord is diminished and rarely feels like home. You meet it over the second chord of a minor key, written m7♭5 or ø7 (half-diminished) in a chord chart. It isn’t one of the scales to drill.",
                hear: nil),
            family(mixolydian),
        ]
    }

    /// The chord that gives each mode away, named on `home` as its major or
    /// minor writes it: Dorian and Phrygian have a ♭VII too, so plain minor
    /// is told by its ♭VI and minor iv. Each is said to be major, and the
    /// II and IV against the minor chords major and minor have there, as
    /// "an A chord" in G read to a student as G major's Am; and a minor
    /// song's major V is said to be no mode, as it holds a note minor
    /// doesn't. A root with no fret of its own says where it is played:
    /// "a C♭ major chord, played as B".
    private static func songByOneChord(home: PitchClass) -> TheoryLesson {
        let major = ModalScale(home: home, mode: .ionian)
        let minor = ModalScale(home: home, mode: .aeolian)
        let (majorHome, minorHome) = (major.notes[0], minor.notes[0])
        let fifth = major.chords()[4].name
        // A gloss before the parentheses closes with a comma after them:
        // "a C♭ major chord, played as B (♭VII, …), means Mixolydian".
        func chord(_ mode: Mode, _ degree: Int, _ role: String) -> String {
            let written = mode.isMajor ? majorHome : minorHome
            let chord = ModalScale(home: home, mode: mode, writtenAs: written).chords()[degree]
            let closed = Spelling.playedAs(chord.name) == nil ? "" : ","
            return "\(named(chord)) (\(role))\(closed)"
        }
        func named(_ chord: ModeChord) -> String {
            let article = ["A", "E", "F"].contains(chord.name.prefix(1)) ? "an" : "a"
            let major = chord.chord.quality == .major ? " major" : ""
            let played = Spelling.playedAs(chord.name).map { ", played as \($0)" } ?? ""
            return "\(article) \(chord.name)\(major) chord\(played)"
        }
        return TheoryLesson(
            id: "modes.song-by-one-chord", chapter: .modes,
            title: "Find a song’s mode by one chord",
            text:
                "Find home first: the chord the song keeps coming back to, and whether it’s major or minor. Then look for the chord that holds the note that makes the mode. In a major song on \(majorHome), \(chord(.mixolydian, 6, "♭VII, a whole step below home")) means Mixolydian, and \(chord(.lydian, 1, "II, a whole step above, where major has \(major.chords()[1].name)")) means Lydian when it rocks back to \(majorHome); if it moves on to \(fifth), it’s only leading to V. In a minor song on \(minorHome), \(chord(.dorian, 3, "IV, where minor has \(minor.chords()[3].name)")) means Dorian, and \(chord(.phrygian, 1, "♭II, a half step above")) means Phrygian; \(chord(.aeolian, 5, "♭VI")) beside \(named(minor.chords()[3])) (iv), with neither of those, is plain minor. A major V in a minor song, \(named(minor.homeMajor.chords()[4])), is only minor’s pull home, not a mode. Many songs mix; “mostly Mixolydian” is a fine answer.",
            hear: nil)
    }

    private static func oneNoteChanged(_ mixolydian: ModalScale) -> TheoryLesson {
        let home = mixolydian.notes[0]
        return TheoryLesson(
            id: "modes.one-note-changed", chapter: .modes, title: "Same home, one note changed",
            text:
                "Turn on A steady \(home) (a drone) and play \(home) major, then \(home) major with its 7th lowered: \(mixolydian.name). Same home, one note changed, a different color. Without the drone your ear picks its own home.",
            hear: Hear(
                label: "Hear \(home) Major, Then \(mixolydian.name)",
                sound: .comparison(mixolydian)))
    }

    private static func mixolydianLesson(_ mixolydian: ModalScale) -> TheoryLesson {
        let home = mixolydian.notes[0]
        let change = mixolydian.changes.first
        let bridge = ModeGuide.bridge(of: mixolydian) ?? ""
        let along = playOver(
            mixolydian,
            "lean on \(change?.note ?? "") over the \(home) chord; end each phrase on \(home)")
        return TheoryLesson(
            id: "modes.mixolydian", chapter: .modes, title: "Mixolydian: major with a flat 7th",
            text:
                "\(bridge) Without major’s leading tone, \(change?.instead ?? ""), a half step under \(home) and pulling up to it, it sounds relaxed and bluesy: rock, blues and folk, as in Lynyrd Skynyrd’s “Sweet Home Alabama”, often heard as D Mixolydian. \(along)",
            hear: Hear(
                label: "Hear \(mixolydian.name) over Its Chords", sound: .chords(mixolydian))
        )
    }

    private static func dorianLesson(_ dorian: ModalScale) -> TheoryLesson {
        let home = dorian.notes[0]
        let change = dorian.changes.first
        let fourth = dorian.chords()[3].name
        let bridge = ModeGuide.bridge(of: dorian) ?? ""
        let chords = ModeGuide.backing(of: dorian).map(\.explained)
        return TheoryLesson(
            id: "modes.dorian", chapter: .modes, title: "Dorian: minor with a raised 6th",
            text:
                "\(bridge) Its raised 6th keeps it minor but warmer: Latin, funk and soul grooves between i and IV (\(chords.joined(separator: " – "))), as in Santana’s “Oye Como Va”, in A Dorian. Turn on Backing chords (Space), play \(dorian.name) over them, and land on \(change?.note ?? "") over the \(fourth) chord, where the raised 6th is the chord’s 3rd.",
            hear: Hear(
                label: "Hear \(home) Natural Minor, Then \(dorian.name)",
                sound: .comparison(dorian))
        )
    }

    private static func lydianLesson(_ lydian: ModalScale) -> TheoryLesson {
        let home = lydian.notes[0]
        let change = lydian.changes.first
        let bridge = ModeGuide.bridge(of: lydian) ?? ""
        let along = playOver(lydian, "lean on \(change?.note ?? "") over the \(home) chord")
        return TheoryLesson(
            id: "modes.lydian", chapter: .modes, title: "Lydian: major with a raised 4th",
            text:
                "\(bridge) Major’s 4th, \(change?.instead ?? ""), rubs a half step above \(lydian.notes[2]), the \(home) chord’s 3rd; raised to \(change?.note ?? ""), it rings over the \(home) chord instead, bright and floating: the brightest of the seven modes, heard in dreamy film themes; Fleetwood Mac’s “Dreams” is often heard as F Lydian. \(along)",
            hear: Hear(
                label: "Hear \(home) Major, Then \(lydian.name)", sound: .comparison(lydian)))
    }

    /// Spanish through its ♭II chord, the Andalusian cadence's, as
    /// flamenco's own scale is Phrygian dominant, not Phrygian.
    private static func phrygianLesson(_ phrygian: ModalScale) -> TheoryLesson {
        let home = phrygian.notes[0]
        let change = phrygian.changes.first
        let bridge = ModeGuide.bridge(of: phrygian) ?? ""
        let along = playOver(phrygian, "let \(change?.note ?? "") fall to \(home)")
        return TheoryLesson(
            id: "modes.phrygian", chapter: .modes, title: "Phrygian: minor with a flat 2nd",
            text:
                "\(bridge) Its lowered 2nd, \(change?.note ?? ""), a half step above \(home), leans down onto home: the darkest mode you’ll drill, tense, heard in metal, as in Metallica’s “Wherever I May Roam”, in E Phrygian, and in Spanish-flavored guitar, from the \(phrygian.chords()[1].name) chord a half step above home. \(along)",
            hear: Hear(
                label: "Hear \(home) Natural Minor, Then \(phrygian.name)",
                sound: .comparison(phrygian)))
    }

    /// What to play over the mode's backing chords, naming the Modes
    /// view's checkbox and its key, as "play the backing chords" reads to
    /// a novice as strumming them: "Turn on Backing chords (Space): G –
    /// F/G, an F chord over G in the bass. Play G Mixolydian over them and
    /// lean on F over the G chord; end each phrase on G."
    private static func playOver(_ scale: ModalScale, _ landing: String) -> String {
        let chords = ModeGuide.backing(of: scale).map(\.explained).joined(separator: " – ")
        return
            "Turn on Backing chords (Space): \(chords). Play \(scale.name) over them and \(landing)."
    }

    /// The arc and the row, a paragraph each, as their two moves read as
    /// one in a single paragraph: around the arc the notes stay and home
    /// moves; along the row home stays and a note moves.
    private static func family(_ mixolydian: ModalScale) -> TheoryLesson {
        let parent = mixolydian.parent
        let dorian = parent.modes.first { $0.mode == .dorian } ?? mixolydian
        let dorianHome = dorian.notes[0]
        return TheoryLesson(
            id: "modes.family", chapter: .modes, title: "The family on the circle",
            text:
                "The key a mode shares its notes with is a shortcut for spelling, not for the sound: \(mixolydian.name) has the same notes as \(parent.name), so the modes sharing them sit side by side on the arc. Around the arc the notes stay and home moves: one place clockwise is one mode darker. The sound comes from home: over a drone on \(dorianHome), \(parent.name)’s notes from \(dorianHome) sound like \(dorian.name); without it you hear \(parent.name).\n\nAlong the row of modes home stays and one note moves: each step darker lowers one note, so it shares its notes with the key one step counterclockwise, which has one sharp fewer or one flat more.",
            hear: nil)
    }
}
