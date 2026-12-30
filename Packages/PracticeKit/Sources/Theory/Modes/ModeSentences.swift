extension ModeGuide {
    /// How the mode turns major or minor on its home into its parent key's
    /// notes: "G Mixolydian is G major with F♯ lowered to F: the notes of C
    /// major, with G as home." Where that major or minor, spelled from
    /// the mode's home, would need a double sharp or flat, the parent comes
    /// first and each change is said by its degree and the mode's own note,
    /// as nobody writes E♯ minor's F𝄪: "E♯ Locrian is F♯ major’s notes with
    /// E♯ (played as F) as home: minor with its 2nd and 5th lowered, to F♯
    /// (♭2) and B (♭5)." None for major and minor themselves.
    public static func bridge(of scale: ModalScale) -> String? {
        guard !scale.mode.isYardstick else { return nil }
        let home = Spelling.played(scale.notes[0])
        if scale.yardstickNeedsADouble {
            let changes = scale.changes
            let degrees = changes.map { String(ordinal(of: $0)) }.joined(separator: " and ")
            let notes = changes.map(Self.noteAndDegree).joined(separator: " and ")
            let quality = scale.mode.isMajor ? "major" : "minor"
            let moved = scale.raises.first == true ? "raised" : "lowered"
            return
                "\(scale.name) is \(scale.parent.name)’s notes with \(home) as home: \(quality) with its \(degrees) \(moved), to \(notes)."
        }
        let moves = zip(scale.changes, scale.raises).map { change, raised in
            "\(Spelling.played(change.instead)) \(raised ? "raised" : "lowered") to \(Spelling.played(change.note))"
        }
        return
            "\(scale.name) is \(yardstick(of: scale)) with \(moves.joined(separator: " and ")): the notes of \(scale.parent.name), with \(home) as home."
    }

    /// The mode in one line, as a chooser lists it under its name: "G major
    /// with F, not F♯." Major and minor are the everyday bright and dark
    /// scales. Where that major or minor would need a double sharp or flat,
    /// each change is said by its degree: "Minor with a flat 2nd, F♯, and a
    /// flat 5th, B."
    public static func brief(of scale: ModalScale) -> String {
        switch scale.mode {
        case .ionian: return "The everyday bright scale."
        case .aeolian: return "The everyday dark scale."
        case .lydian, .mixolydian, .dorian, .phrygian, .locrian:
            if scale.yardstickNeedsADouble {
                let changes = scale.changes.map {
                    "a \(ModalScale.Change.words(for: $0.degree)), \(Spelling.played($0.note))"
                }
                let quality = scale.mode.isMajor ? "Major" : "Minor"
                return "\(quality) with \(changes.joined(separator: ", and "))."
            }
            let changes = scale.changes.map {
                "\(Spelling.played($0.note)), not \(Spelling.played($0.instead))"
            }
            return "\(yardstick(of: scale)) with \(changes.joined(separator: " and "))."
        }
    }

    /// The major or minor the mode is heard against, on its home: "G
    /// major" for G Mixolydian, "E natural minor" for E Dorian. Where the
    /// mode's own spelling of home would give it a double sharp or flat,
    /// it is written as the circle writes that key, as nobody plays E♯
    /// minor's F𝄪: "F natural minor" for E♯ Locrian, "A♭ major" for G♯
    /// Mixolydian. Nil for major and minor themselves.
    public static func yardstickName(of scale: ModalScale) -> String? {
        guard !scale.mode.isYardstick else { return nil }
        let home =
            scale.yardstickNeedsADouble
            ? ModalScale(home: scale.home, mode: scale.mode.yardstick).notes[0] : scale.notes[0]
        return "\(home) \(scale.mode.isMajor ? "major" : "natural minor")"
    }

    /// The degree's number as an ordinal: "2nd" for "♭2", "6th" for "♮6".
    static func ordinal(of change: ModalScale.Change) -> Substring {
        ModalScale.Change.words(for: change.degree).split(separator: " ").last ?? ""
    }

    /// "F♯ (♭2)", or "B♭" alone for Dorian's ♮6, whose sign beside a flat
    /// note would read as a contradiction.
    static func noteAndDegree(_ change: ModalScale.Change) -> String {
        let note = Spelling.played(change.note)
        return change.said == change.degree ? "\(note) (\(change.degree))" : note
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
    /// name: "Written C♯, not D♭: C♯ Dorian has 5 sharps, D♭ Dorian 7
    /// flats." When both need as many the other is offered, as it is for a
    /// white key written with a flat or sharp (C♭ Lydian, also written B
    /// Lydian). None for a white key written plainly.
    public static func respelling(of scale: ModalScale) -> String? {
        let named = { (home: String) in "\(home) \(scale.mode.name)" }
        return respelling(of: scale, named: named, counted: named)
    }

    /// Why a scale whose sharps or flats are those of `parent` is written
    /// as it is: `named` names it from a home ("G♭ major pentatonic"), and
    /// `counted` the scale whose sharps or flats are counted ("G♭ major").
    static func respelling(
        of parent: ModalScale, named: (String) -> String, counted: (String) -> String
    ) -> String? {
        let sharpName = parent.home.name(flats: false)
        let flatName = parent.home.name(flats: true)
        let written = parent.notes[0]
        guard let other = [sharpName, flatName].first(where: { $0 != written }) else {
            return nil
        }
        let otherNotes = ModalScale(home: parent.home, mode: parent.mode, writtenAs: other).notes
        if otherNotes.contains(where: Spelling.isDouble) {
            let double = other == sharpName ? "sharp" : "flat"
            return
                "Written \(written), not \(other): \(counted(other)) would need a double \(double)."
        }
        let these = Accidentals(parent.notes)
        let those = Accidentals(otherNotes)
        return these.count < those.count
            ? "Written \(written), not \(other): \(counted(written)) has \(these), \(counted(other)) \(those)."
            : "Also written \(named(other)), with \(those) instead of \(these)."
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
    /// The seven modes on `shown`'s home, brightest first, as choosing
    /// each shows it: `shown` as it is written, the rest as any mode is.
    public static func ladder(from shown: ModalScale) -> [ModalScale] {
        Mode.allCases.map { $0 == shown.mode ? shown : ModalScale(home: shown.home, mode: $0) }
    }

    /// The ladder's home, and the modes on it that write home the other
    /// way, so their notes read against it: "Home: D♭, written C♯ from
    /// Dorian to Locrian.", "Home: E♯ (played as F), written F in the
    /// other six."
    public static func ladderHome(of shown: ModalScale) -> String {
        let home = shown.notes[0]
        let rewritten = Dictionary(
            grouping: ladder(from: shown).filter { $0.notes[0] != home }, by: { $0.notes[0] })
        let written = rewritten.keys.sorted().compactMap { name in
            rewritten[name].map { "written \(name) \(spanned($0.map(\.mode)))" }
        }
        return (["Home: \(Spelling.played(home))"] + written).joined(separator: ", ") + "."
    }

    /// The circle's rule worked on `shown`'s home, each mode's sharps or
    /// flats down the row, each count with its kind: "On G, darker step by
    /// step: G Lydian has 2 sharps, G Ionian 1 sharp, G Mixolydian none, G
    /// Dorian 1 flat, …". Where home is written anew, the count the rule
    /// gives beside it: "C♯ Dorian 5 sharps (as D♭ Dorian, 7 flats)".
    public static func signaturesAlongTheRow(from shown: ModalScale) -> String {
        let rungs = ladder(from: shown)
        let counts = rungs.indices.map { index in
            let scale = rungs[index]
            let count = counted(scale.parent)
            guard index > 0, scale.notes[0] != rungs[index - 1].notes[0],
                let written = scale.parent.enharmonic
            else { return (scale.name, count) }
            return (
                scale.name, "\(count) (as \(written.mode(scale.mode).name), \(counted(written)))"
            )
        }
        guard let (firstName, firstCount) = counts.first, let (lastName, lastCount) = counts.last
        else { return "" }
        let middle = counts.dropFirst().dropLast().map { "\($0.0) \($0.1)" }
        let listed = (["\(firstName) has \(firstCount)"] + middle).joined(separator: ", ")
        return
            "On \(Spelling.played(shown.notes[0])), darker step by step: \(listed) and \(lastName) \(lastCount)."
    }

    /// A key's sharps or flats, counted with their kind: "1 sharp", "4
    /// flats", "none".
    private static func counted(_ key: Key) -> String {
        let marks = key.signature
        guard let first = marks.first else { return "none" }
        let kind = first.contains("♭") ? "flat" : "sharp"
        return "\(marks.count) \(kind)\(marks.count == 1 ? "" : "s")"
    }

    /// Modes in ladder order, as a span where three or more are side by
    /// side ("from Dorian to Locrian"), else a list ("in Lydian and
    /// Mixolydian"); all but the shown one are "the other six".
    private static func spanned(_ modes: [Mode]) -> String {
        let names = modes.map(\.name)
        guard let first = modes.first, let last = modes.last else { return "" }
        if modes.count == Mode.allCases.count - 1 { return "in the other six" }
        if modes.count > 2, last.brightness - first.brightness == modes.count - 1 {
            return "from \(first.name) to \(last.name)"
        }
        let listed =
            names.count > 1
            ? names.dropLast().joined(separator: ", ") + " and " + last.name : first.name
        return "in \(listed)"
    }

    /// The mode on the brightness ladder by what sets it apart from major
    /// or minor on its home, as its lesson and the diamond name it: "F
    /// (♭7)" in G Mixolydian, "E (raised 6th)" in G Dorian, "no change"
    /// for major and minor themselves, and where a note is written on a
    /// letter with no fret of its own, where it's played: "C♭ (♭7),
    /// played as B", "G♭ C♭ (♭2 ♭5), C♭ played as B". The degrees are
    /// joined by non-breaking spaces, so a narrow rung never splits "(♭2
    /// ♭5)". The step from the rung before is ``darkerStep(of:)``'s to
    /// say.
    public static func ladderLabel(_ scale: ModalScale) -> String {
        let changes = scale.changes
        guard !changes.isEmpty else { return "no change" }
        let notes = changes.map(\.note).joined(separator: " ")
        let degrees = changes.map(\.said).joined(separator: " ").replacing(" ", with: "\u{A0}")
        let played = changes.compactMap { change in
            Spelling.playedAs(change.note).map {
                changes.count == 1 ? "played as \($0)" : "\(change.note) played as \($0)"
            }
        }
        return (["\(notes) (\(degrees))"] + played).joined(separator: ", ")
    }

    /// A rung as VoiceOver says it, all it shows: "G Mixolydian, bluesy
    /// major: F (flat 7)".
    public static func spokenRung(_ scale: ModalScale) -> String {
        let label = ladderLabel(scale).replacing("\u{A0}", with: " ")
        return Spelling.spoken("\(scale.name), \(feel(of: scale.mode)): \(label)")
    }

    /// A rung's help tag: what it shows and the row's keys, which nothing on
    /// it shows. Space starts the backing chords with nothing sounding and
    /// stops any sound, as the Playback menu names it.
    public static func rungHelp(_ scale: ModalScale) -> String {
        "Show \(scale.name); ← and → step brighter or darker, and Space starts the backing chords or stops what’s playing"
    }

    /// Each rung's step on `shown`'s ladder from the rung before it, as the
    /// row writes both: "One step darker than G Ionian: F♯ becomes F."
    /// Where home is written anew it says so, "from here" only when every
    /// darker rung keeps that name.
    public static func ladderSteps(from shown: ModalScale) -> [String] {
        let rungs = ladder(from: shown)
        return rungs.indices.map { index in
            guard index > 0, let step = rungs[index].darkerStep(from: rungs[index - 1]) else {
                return "The brightest of the seven: each step darker lowers one note."
            }
            let home = rungs[index].notes[0]
            let kept = rungs[index...].allSatisfy { $0.notes[0] == home }
            let rewrite =
                step.rewritesHome
                ? " Same home note, written \(Spelling.played(home)) \(kept ? "from here" : "here")."
                : ""
            return
                "One step darker than \(step.brighter): \(Spelling.played(step.from)) becomes \(Spelling.played(step.to)).\(rewrite)"
        }
    }

    /// The step from the next brighter mode on the same home, as its
    /// ladder shows it (``ladderSteps(from:)``).
    public static func darkerStep(of scale: ModalScale) -> String {
        ladderSteps(from: scale)[scale.mode.brightness]
    }

    /// What the panel says beside its diamond: the chord that gives the
    /// mode away and which of its changed notes that chord holds; for
    /// major and minor, that they are the yardsticks.
    public static func giveaway(of scale: ModalScale, sevenths: Bool = false) -> String? {
        if scale.mode.isYardstick {
            return
                "The \(scale.mode.isMajor ? "major" : "natural minor") scale: the yardstick the other modes are heard against."
        }
        guard let giveaway = giveawayChord(of: scale) else { return nil }
        let notes = giveaway.held.map(giveaway.played).joined(separator: " and ")
        // With Sevenths on, the row shows Fmaj7 and Bm7♭5, not F and Bdim.
        let shown =
            sevenths
            ? scale.chords(sevenths: true).first { $0.chord.root == giveaway.chord.chord.root }?
                .name : nil
        let role =
            switch (giveaway.held.count == scale.changes.count, giveaway.held.count == 1) {
            case (true, true): "the note that makes the mode"
            case (true, false): "the notes that make the mode"
            case (false, true): "one of the notes that make the mode"
            case (false, false): "notes that make the mode"
            }
        // The chord and the note can share a name (F and F): "the F chord"
        // keeps them apart.
        if giveaway.isHome {
            let degrees = giveaway.held.map { "\(giveaway.played($0)), the \($0.said)," }
                .joined(separator: " and ")
            // Bm7♭5, the row's chord with Sevenths on, is half-diminished.
            let kind = shown == nil ? "diminished" : "half-diminished"
            return
                "The diamond marks home, \(Spelling.played(shown ?? giveaway.name)): \(degrees) makes the home chord \(kind), and no other mode’s home chord is."
        }
        // Other chords of the mode hold its notes too (Dm holds Mixolydian's
        // F): what gives it away is the backing playing this one against
        // home, so the sentence says that, not that only it holds them.
        let chord =
            shown.map { seventh in
                let played = Spelling.playedAs(seventh).map { ", played as \($0)" } ?? ""
                return "\(giveaway.name) chord (\(seventh)\(played))"
            } ?? Spelling.played(chord: giveaway.name)
        return
            "The diamond marks the \(chord): the backing plays it against home because it holds \(notes), \(role)."
    }
}

extension Key {
    /// The seven modes made of this key's notes, brightest first: for C
    /// major, F Lydian, C Ionian, G Mixolydian, D Dorian, A Aeolian, E
    /// Phrygian and B Locrian, which run clockwise round the circle. Each
    /// is spelled as the key is, so G♭ major's are C♭ Lydian to F Locrian
    /// and F♯ major's B Lydian to E♯ Locrian.
    public var modes: [ModalScale] { Mode.allCases.map(mode) }

    /// The key's mode `mode`, on its degree of the key and spelled as the
    /// key is: G major's Ionian is G Ionian, its Lydian C Lydian, and F♯
    /// major's Locrian E♯ Locrian, whose sentences say its changes by
    /// degree, as E♯ minor would need F𝄪 (``ModeGuide/bridge(of:)``).
    public func mode(_ mode: Mode) -> ModalScale {
        let rotations: [Mode: Int] = [
            .ionian: 0, .dorian: 1, .phrygian: 2, .lydian: 3, .mixolydian: 4, .aeolian: 5,
            .locrian: 6,
        ]
        let degree = rotations[mode] ?? 0
        let home = PitchClass(tonic.value + Mode.ionian.intervals[degree])
        return ModalScale(home: home, mode: mode, writtenAs: spelledScale[degree])
    }
}

extension ModalScale {
    /// The same mode a fifth up, spelled by letter as the next key on the
    /// circle writes it: F♯ Lydian above B Lydian, not G♭ Lydian.
    public var fifthUp: ModalScale { parent.neighbors.dominant.mode(mode) }
}
