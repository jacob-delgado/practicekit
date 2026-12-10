extension ModeGuide {
    /// How the mode turns major or minor on its home into its parent key's
    /// notes: "G Mixolydian is G major with F♯ lowered to F: the notes of C
    /// major, with G as home." None for major and minor themselves.
    public static func bridge(of scale: ModalScale) -> String? {
        let mode = scale.mode
        guard !mode.isYardstick else { return nil }
        let raises = zip(mode.intervals, mode.yardstick.intervals).filter { $0 != $1 }.map {
            $0 > $1
        }
        let moves = zip(scale.changes, raises).map { change, raised in
            "\(played(change.instead)) \(raised ? "raised" : "lowered") to \(played(change.note))"
        }
        let yardstick = yardstick(of: scale)
        return
            "\(scale.name) is \(yardstick) with \(moves.joined(separator: " and ")): the notes of \(scale.parent.name), with \(scale.notes[0]) as home."
    }

    /// The mode in one line, as a chooser lists it under its name: "G major
    /// with F, not F♯." Major and minor are the everyday bright and dark
    /// scales.
    public static func brief(of scale: ModalScale) -> String {
        switch scale.mode {
        case .ionian: return "The everyday bright scale."
        case .aeolian: return "The everyday dark scale."
        default:
            let yardstick = yardstick(of: scale)
            let changes = scale.changes.map { "\(played($0.note)), not \(played($0.instead))" }
            return "\(yardstick) with \(changes.joined(separator: " and "))."
        }
    }

    /// A note as written, with the white key it is played on where it is
    /// written with a sharp or flat: "E♯ (played as F)", "C♭ (played as B)".
    static func played(_ note: String) -> String {
        guard note.count > 1, let pitch = PitchClass(name: note) else { return note }
        let plain = pitch.name(flats: false)
        return plain.count == 1 ? "\(note) (played as \(plain))" : note
    }

    /// The mode's major or minor, spelled as the mode spells home: "D♯
    /// minor", and "(the same as E♭ minor)" after it where the scale
    /// chooser writes that major or minor the other way, so the line never
    /// names a key the chooser doesn't show without saying which it is.
    private static func yardstick(of scale: ModalScale) -> String {
        let quality = scale.mode.isMajor ? "major" : "minor"
        let spelled = "\(scale.notes[0]) \(quality)"
        let written = Scale(key: scale.home, type: scale.mode.isMajor ? .major : .naturalMinor)
        guard let tonic = written.notes.first, tonic != scale.notes[0] else { return spelled }
        return "\(spelled) (the same as \(tonic) \(quality))"
    }

    /// Why a mode on a black key is written as it is, against its other
    /// name: "Written C♯, not D♭: 5 sharps instead of 7 flats." When both
    /// need as many the other is offered, as it is for a white key written
    /// with a flat or sharp (C♭ Lydian, also written B Lydian). None for a
    /// white key written plainly.
    public static func respelling(of scale: ModalScale) -> String? {
        let sharpName = scale.home.name(flats: false)
        let flatName = scale.home.name(flats: true)
        let written = scale.notes[0]
        guard let other = [sharpName, flatName].first(where: { $0 != written }) else {
            return nil
        }
        let otherNotes = ModalScale(home: scale.home, mode: scale.mode, writtenAs: other).notes
        if otherNotes.contains(where: Spelling.isDouble) {
            let double = other == sharpName ? "sharp" : "flat"
            return
                "Written \(written), not \(other): \(other) \(scale.mode.name) would need a double \(double)."
        }
        let these = Accidentals(scale.notes)
        let those = Accidentals(otherNotes)
        return these.count < those.count
            ? "Written \(written), not \(other): \(these) instead of \(those)."
            : "Also written \(other) \(scale.mode.name), with \(those) instead of \(these)."
    }
}

/// How many sharps or flats a spelled scale has, in words: "5 sharps".
struct Accidentals: CustomStringConvertible {
    let count: Int
    let kind: String

    init(_ notes: [String]) {
        count = notes.filter { $0.contains("♯") || $0.contains("♭") }.count
        kind = notes.contains { $0.contains("♯") } ? "sharp" : "flat"
    }

    var description: String { "\(count) \(kind)\(count == 1 ? "" : "s")" }
}

extension ModeGuide {
    /// The mode on the brightness ladder: Lydian as the brightest, the rest
    /// by the note their step lowers ("♭7"), under the mode's feel, which
    /// names major and minor.
    public static func ladderLabel(_ mode: Mode) -> String {
        guard let step = ModalScale(home: PitchClass(0), mode: mode).darkerStep else {
            return "brightest"
        }
        // Ionian's 4 was Lydian's ♯4: lowered to natural.
        return step.degree.first?.isNumber == true ? "♮" + step.degree : step.degree
    }

    /// The step from the next brighter mode on the same home: "One step
    /// darker than G Ionian: F♯ becomes F."
    public static func darkerStep(of scale: ModalScale) -> String {
        guard let step = scale.darkerStep else {
            return "The brightest of the seven: each step darker lowers one note."
        }
        let rewrite =
            step.rewritesHome ? " Same home note, written \(scale.notes[0]) from here." : ""
        return
            "One step darker than \(step.brighter): \(played(step.from)) becomes \(played(step.to)).\(rewrite)"
    }

    /// The chord in the mode's backing that gives it away, and which of its
    /// changed notes that chord holds; for major and minor, that they are
    /// the yardsticks.
    public static func giveaway(of scale: ModalScale) -> String? {
        if scale.mode.isYardstick {
            return
                "The \(scale.mode.isMajor ? "major" : "natural minor") scale: the yardstick the other modes are heard against."
        }
        guard let chord = backing(home: scale.home, mode: scale.mode).dropFirst().first else {
            return nil
        }
        let held = scale.changes.filter { change in
            chord.chord.pitches.contains { PitchClass(name: change.note) == $0 }
        }
        guard !held.isEmpty else { return nil }
        let name = chord.symbol.split(separator: "/").first.map(String.init) ?? chord.symbol
        // Other chords of the mode hold its notes too (Dm holds Mixolydian's
        // F): what gives it away is the backing playing this one against
        // home, so the sentence says that, not that only it holds them.
        let notes = held.map(\.note).joined(separator: " and ")
        let role =
            switch (held.count == scale.changes.count, held.count == 1) {
            case (true, true): "the note that makes the mode"
            case (true, false): "the notes that make the mode"
            case (false, true): "one of the notes that make the mode"
            case (false, false): "notes that make the mode"
            }
        // The chord and the note can share a name (F and F): "the F chord"
        // keeps them apart.
        return
            "The diamond marks the \(name) chord: the backing plays it against home because it holds \(notes), \(role)."
    }
}

extension Key {
    /// The seven modes made of this key's notes, brightest first: for C
    /// major, F Lydian, C Ionian, G Mixolydian, D Dorian, A Aeolian, E
    /// Phrygian and B Locrian, which run clockwise round the circle. Each
    /// is spelled as the key is, so G♭ major's are C♭ Lydian to F Locrian
    /// and F♯ major's B Lydian to A♯ Phrygian, but never with a double
    /// sharp or flat said of it: F♯ major's Locrian is F Locrian.
    public var modes: [ModalScale] { Mode.allCases.map(mode) }

    /// The key's mode `mode`, on its degree of the key and spelled as the
    /// key is: G major's Ionian is G Ionian, its Lydian C Lydian. Where its
    /// major or minor, spelled from that home, would need a double sharp or
    /// flat, it is written as the mode on its own is: F♯ major's Locrian is
    /// F Locrian, as E♯ minor would need F𝄪.
    public func mode(_ mode: Mode) -> ModalScale {
        let rotations: [Mode: Int] = [
            .ionian: 0, .dorian: 1, .phrygian: 2, .lydian: 3, .mixolydian: 4, .aeolian: 5,
            .locrian: 6,
        ]
        let degree = rotations[mode] ?? 0
        let home = PitchClass(tonic.value + Mode.ionian.intervals[degree])
        let spelled = ModalScale(home: home, mode: mode, writtenAs: spelledScale[degree])
        let yardstick = ModalScale(home: home, mode: mode.yardstick, writtenAs: spelled.notes[0])
        return yardstick.notes.contains(where: Spelling.isDouble)
            ? ModalScale(home: home, mode: mode) : spelled
    }
}

extension ModalScale {
    /// The same mode a fifth up, spelled by letter as the next key on the
    /// circle writes it: F♯ Lydian above B Lydian, not G♭ Lydian.
    public var fifthUp: ModalScale { parent.neighbors.dominant.mode(mode) }
}
