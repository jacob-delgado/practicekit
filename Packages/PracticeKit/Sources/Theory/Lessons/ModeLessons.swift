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
            songByOneChord(home: home),
            brightestAndDarkest(home: home),
            TheoryLesson(
                id: "modes.locrian", chapter: .modes, title: "Locrian, explained",
                text:
                    "Locrian is minor with its 2nd and 5th lowered, so its home chord is diminished and rarely feels like home. You meet it over the second chord of a minor key, written m7♭5 in a chord chart. It isn’t one of the scales to drill.",
                hear: nil),
            family(mixolydian),
        ]
    }

    /// The chord that gives each mode away, named on `home` as its major or
    /// minor writes it: Dorian and Phrygian have a ♭VII too, so plain minor
    /// is told by its ♭VI and minor iv.
    private static func songByOneChord(home: PitchClass) -> TheoryLesson {
        let major = ModalScale(home: home, mode: .ionian).notes[0]
        let minor = ModalScale(home: home, mode: .aeolian).notes
        func chord(_ mode: Mode, _ degree: Int) -> String {
            let written = mode.isMajor ? major : minor[0]
            let name = ModalScale(home: home, mode: mode, writtenAs: written).chords()[degree].name
            return "\(["A", "E", "F"].contains(name.prefix(1)) ? "an" : "a") \(name) chord"
        }
        return TheoryLesson(
            id: "modes.song-by-one-chord", chapter: .modes,
            title: "Find a song’s mode by one chord",
            text:
                "Find home first: the chord the song keeps coming back to, and whether it’s major or minor. Then look for the chord that holds the note that makes the mode. In a major song on \(major), \(chord(.mixolydian, 6)) (♭VII, a whole step below home) means Mixolydian, and \(chord(.lydian, 1)) (II, a whole step above) means Lydian. In a minor song on \(minor[0]), \(chord(.dorian, 3)) (IV) means Dorian, and \(chord(.phrygian, 1)) (♭II, a half step above) means Phrygian; \(chord(.aeolian, 5)) (♭VI) beside \(minor[3]) minor (iv), with neither of those, is plain minor. Many songs mix; “mostly Mixolydian” is a fine answer.",
            hear: nil)
    }

    private static func oneNoteChanged(_ mixolydian: ModalScale) -> TheoryLesson {
        let home = mixolydian.notes[0]
        return TheoryLesson(
            id: "modes.one-note-changed", chapter: .modes, title: "Same home, one note changed",
            text:
                "Over a drone on \(home), play \(home) major, then \(home) major with its 7th lowered: \(mixolydian.name). Same home, one note changed, a different color. Without the drone your ear picks its own home.",
            hear: Hear(
                label: "Hear \(home) Major, Then \(mixolydian.name)", scale: mixolydian,
                sound: .comparison))
    }

    private static func mixolydianLesson(_ mixolydian: ModalScale) -> TheoryLesson {
        let home = mixolydian.notes[0]
        let change = mixolydian.changes.first
        let bridge = ModeGuide.bridge(of: mixolydian) ?? ""
        let chords = ModeGuide.backing(of: mixolydian).map(\.explained)
        return TheoryLesson(
            id: "modes.mixolydian", chapter: .modes, title: "Mixolydian: major with a flat 7th",
            text:
                "\(bridge) Without major's leading tone, \(change?.instead ?? ""), a half step under \(home) and pulling up to it, it sounds relaxed and bluesy: rock, blues and folk. Play the backing chords (\(chords.joined(separator: " – "))) and land on \(change?.note ?? "") over the \(home) chord.",
            hear: Hear(
                label: "Hear \(mixolydian.name) Over Its Chords", scale: mixolydian, sound: .chords)
        )
    }

    private static func dorianLesson(_ dorian: ModalScale) -> TheoryLesson {
        let home = dorian.notes[0]
        let bridge = ModeGuide.bridge(of: dorian) ?? ""
        let chords = ModeGuide.backing(of: dorian).map(\.explained)
        return TheoryLesson(
            id: "modes.dorian", chapter: .modes, title: "Dorian: minor with a raised 6th",
            text:
                "\(bridge) Its raised 6th keeps it minor but warmer: funk and soul grooves between i and IV (\(chords.joined(separator: " – "))).",
            hear: Hear(
                label: "Hear \(home) Natural Minor, Then \(dorian.name)", scale: dorian,
                sound: .comparison)
        )
    }

    private static func brightestAndDarkest(home: PitchClass) -> TheoryLesson {
        let lydian = ModalScale(home: home, mode: .lydian)
        let phrygian = ModalScale(home: home, mode: .phrygian)
        return TheoryLesson(
            id: "modes.lydian-and-phrygian", chapter: .modes,
            title: "Lydian and Phrygian: the brightest and darkest you’ll drill",
            text:
                "Lydian raises major’s 4th: bright and floating (\(lydian.name) has \(lydian.changes.first?.note ?? "")). Phrygian lowers minor’s 2nd: dark and tense (\(phrygian.name) has \(phrygian.changes.first?.note ?? "")). Locrian, darker still, comes next.",
            hear: nil)
    }

    private static func family(_ mixolydian: ModalScale) -> TheoryLesson {
        let parent = mixolydian.parent
        let dorian = parent.modes.first { $0.mode == .dorian } ?? mixolydian
        let dorianHome = dorian.notes[0]
        return TheoryLesson(
            id: "modes.family", chapter: .modes, title: "The family on the circle",
            text:
                "A shortcut for spelling, not for the sound: \(mixolydian.name) has the same notes as \(parent.name), so the modes sharing them sit side by side on the arc. Around the arc the notes stay and home moves: one place clockwise is one mode darker. Along the row of modes home stays and one note moves: each step darker lowers one note, so it shares its notes with the key one step counterclockwise, which has one sharp fewer or one flat more. The sound comes from home: over a drone on \(dorianHome), \(parent.name)’s notes from \(dorianHome) sound like \(dorian.name); without it you hear \(parent.name).",
            hear: nil)
    }
}
