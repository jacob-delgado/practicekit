/// One lesson of the Modes chapter (docs/design.md, *Theory and cards*),
/// told on the home the page shows, with a sound to hear where it helps.
public struct ModeLesson: Hashable, Sendable {
    /// What a lesson's button plays.
    public enum Sound: Hashable, Sendable {
        /// Home's major or minor, then the mode, over a drone.
        case comparison
        /// The mode's backing chords, looping.
        case chords
    }

    /// A lesson's button: what it says, which mode it shows, and what it
    /// plays.
    public struct Hear: Hashable, Sendable {
        /// "Hear G Major, Then G Mixolydian".
        public let label: String
        /// The mode it shows and plays.
        public let scale: ModalScale
        /// What it plays.
        public let sound: Sound
    }

    /// "Mixolydian: major with a flat 7th".
    public let title: String
    /// What the lesson says.
    public let text: String
    /// Its button, if it has one.
    public let hear: Hear?

    /// The seven lessons, from one note changed to the family on the circle,
    /// told on `home`.
    public static func chapter(home: PitchClass) -> [ModeLesson] {
        let mixolydian = ModalScale(home: home, mode: .mixolydian)
        let dorian = ModalScale(home: home, mode: .dorian)
        return [
            oneNoteChanged(mixolydian),
            mixolydianLesson(mixolydian),
            dorianLesson(dorian),
            ModeLesson(
                title: "Find a song’s mode by one chord",
                text:
                    "Find home first: the chord the song keeps coming back to. Then look for the chord that gives the mode away: a major ♭VII means Mixolydian, a major IV in a minor song means Dorian, a major II means Lydian, a ♭II means Phrygian. Many songs mix; “mostly Mixolydian” is a fine answer.",
                hear: nil),
            brightestAndDarkest(home: home),
            ModeLesson(
                title: "Locrian, explained",
                text:
                    "Locrian lowers both the 2nd and the 5th, so its home chord is diminished and rarely feels like home. You meet it over m7♭5 chords, the ii of a minor key. It isn’t one of the scales to drill.",
                hear: nil),
            family(mixolydian),
        ]
    }

    private static func oneNoteChanged(_ mixolydian: ModalScale) -> ModeLesson {
        let home = mixolydian.notes[0]
        return ModeLesson(
            title: "Same home, one note changed",
            text:
                "Over a drone on \(home), play \(home) major, then \(home) major with its 7th lowered: \(mixolydian.name). Same home, one note changed, a different color. Without the drone your ear picks its own home.",
            hear: Hear(
                label: "Hear \(home) Major, Then \(mixolydian.name)", scale: mixolydian,
                sound: .comparison))
    }

    private static func mixolydianLesson(_ mixolydian: ModalScale) -> ModeLesson {
        let home = mixolydian.notes[0]
        let change = mixolydian.changes.first
        let chords = ModeGuide.backing(home: mixolydian.home, mode: .mixolydian).map(\.symbol)
        return ModeLesson(
            title: "Mixolydian: major with a flat 7th",
            text:
                "\(mixolydian.name) is \(home) major with \(change?.note ?? "") instead of \(change?.instead ?? ""). With no leading note pulling up to \(home), it sounds relaxed and bluesy: rock, blues and folk. Loop the backing chords (\(chords.joined(separator: " – "))) and land on \(change?.note ?? "") over the \(home) chord.",
            hear: Hear(
                label: "Hear \(mixolydian.name) Over Its Chords", scale: mixolydian, sound: .chords)
        )
    }

    private static func dorianLesson(_ dorian: ModalScale) -> ModeLesson {
        let home = dorian.notes[0]
        let change = dorian.changes.first
        let chords = ModeGuide.backing(home: dorian.home, mode: .dorian).map(\.symbol)
        return ModeLesson(
            title: "Dorian: minor with a natural 6th",
            text:
                "\(dorian.name) is \(home) minor with \(change?.note ?? "") instead of \(change?.instead ?? ""), a natural 6th. Still minor, but warmer: funk and soul grooves between i and IV (\(chords.joined(separator: " – "))).",
            hear: Hear(
                label: "Hear \(home) Minor, Then \(dorian.name)", scale: dorian, sound: .comparison)
        )
    }

    private static func brightestAndDarkest(home: PitchClass) -> ModeLesson {
        let lydian = ModalScale(home: home, mode: .lydian)
        let phrygian = ModalScale(home: home, mode: .phrygian)
        return ModeLesson(
            title: "Lydian and Phrygian: the brightest and darkest you’ll drill",
            text:
                "Lydian raises major’s 4th: bright and floating (\(lydian.name) has \(lydian.changes.first?.note ?? "")). Phrygian lowers minor’s 2nd: dark and tense (\(phrygian.name) has \(phrygian.changes.first?.note ?? "")). Locrian, darker still, comes next.",
            hear: nil)
    }

    private static func family(_ mixolydian: ModalScale) -> ModeLesson {
        let parent = mixolydian.parent
        let dorian = parent.modes.first { $0.mode == .dorian } ?? mixolydian
        let dorianHome = dorian.notes[0]
        return ModeLesson(
            title: "The family on the circle",
            text:
                "A shortcut for spelling, not for the sound: \(mixolydian.name) has the same notes as \(parent.name), so the modes sharing them sit side by side on the arc. Around the arc the notes stay and home moves; on the ladder home stays and one note moves. The sound comes from home: over a drone on \(dorianHome), \(parent.name)’s notes from \(dorianHome) sound like \(dorian.name); without it you hear \(parent.name).",
            hear: nil)
    }
}
