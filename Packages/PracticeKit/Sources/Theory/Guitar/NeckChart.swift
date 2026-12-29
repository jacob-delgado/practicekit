/// A key's major scale or a mode on the Theory page's neck, frets 0 to 12:
/// which notes each view shows, how each is marked and what it says, and a
/// sentence for what the marks mean.
public struct NeckChart: Sendable {
    /// What the neck shows. A key has the first three; a mode all five.
    public enum View: String, CaseIterable, Identifiable, Sendable {
        /// Every note, by name.
        case notes = "Notes"
        /// Every note, by its degree against major.
        case degrees = "Degrees"
        /// The home chord's notes, and a mode's changed notes.
        case homeChord = "Home Chord"
        /// The notes to land on over the chord playing, the rest faded.
        case targets = "Targets"
        /// The pentatonic box the mode grows from, and the notes it adds,
        /// its first box bright and the rest faded.
        case fromPentatonic = "From Pentatonic"

        /// Itself, for `ForEach`.
        public var id: Self { self }
    }

    /// How a note is drawn.
    public enum Mark: Hashable, Sendable {
        /// Home.
        case home
        /// A note of the scale.
        case plain
        /// A note that makes the mode differ from major or minor: a diamond.
        case changed
        /// A note to land on over the chord playing.
        case target
        /// The rest of the scale, faded beside the targets.
        case rest
        /// A note the mode adds to its pentatonic: a square.
        case added
    }

    /// One note on the neck.
    public struct Dot: Hashable, Sendable {
        /// Where it is; `isRoot` when it is drawn as home.
        public let note: FretNote
        /// What it says: a name, a degree, a place in the chord, or "+C".
        public let label: String
        /// How it is drawn.
        public let mark: Mark
    }

    /// The views it offers, in order.
    public let views: [View]
    /// What the squares are, as the key under the neck names them: the
    /// notes a mode adds to its pentatonic, "Not in G major pentatonic:
    /// added by G Mixolydian"; nil for a key, which has none.
    public let addedAre: String?
    private let pitches: [PitchClass]
    private let names: [String]
    private let degrees: [String]
    private let homeChord: String
    private let mode: Mode?
    private let changes: [ModalScale.Change]
    /// A key's newest sharp or flat, as its signature writes it last.
    private let newest: String?
    /// Where the newest sharp or flat falls, by the rule lessons 4 and 5
    /// teach: "always the key’s 7th note, a fret below home".
    private let newestRule: String?
    private let whatMakesIt: String?
    private let pentatonic: PentatonicBase?
    /// The frets of the pentatonic's first box, the one a player knows.
    private let box: ClosedRange<Int>?

    /// `key`'s major scale, or on the circle's inner ring its relative
    /// minor's, home marked; the degrees against major, as a mode's are.
    public init(_ key: Key, on ring: Key.Ring = .major) {
        let scale = key.scale(on: ring)
        views = [.notes, .degrees, .homeChord]
        pitches = scale.pitches
        names = scale.notes
        degrees = scale.degrees
        homeChord = scale.chords()[0].name
        mode = nil
        changes = []
        newest = key.signature.last
        newestRule = newest.map { Self.rule(for: $0, of: key, on: ring) }
        whatMakesIt = nil
        pentatonic = nil
        addedAre = nil
        box = nil
    }

    /// `modal`, its changed notes marked.
    public init(_ modal: ModalScale) {
        views = View.allCases
        pitches = modal.pitches
        names = modal.notes
        degrees = modal.degrees
        homeChord = modal.chords()[0].name
        mode = modal.mode
        changes = modal.changes
        newest = nil
        newestRule = nil
        whatMakesIt = modal.whatMakesIt
        pentatonic = modal.fromPentatonic
        addedAre = pentatonic.map { "Not in \($0.name): added by \(modal.name)" }
        box = pentatonic.map { Fretboard.frets(of: $0.pentatonic, in: .number(1)) }
    }

    /// What the diamonds are, as the key under the neck names them: the
    /// notes that make a mode, or a key's newest sharp or flat ("F♯: the
    /// newest sharp"); nil where nothing is marked.
    public var markedAre: String? {
        whatMakesIt ?? newest.map { "\(Spelling.played($0)): the newest \(newestKind)" }
    }

    /// The frets `view` draws: 0 to 12, or to the end of the pentatonic's
    /// box where it runs past the 12th fret (D's, from fret 10).
    public func frets(_ view: View) -> ClosedRange<Int> {
        guard view == .fromPentatonic, let box else { return 0...12 }
        return 0...max(12, box.upperBound)
    }

    /// The notes `view` shows, string by string; for targets, over `chord`
    /// while the backing chords play, else over the home chord.
    public func dots(_ view: View, over chord: ModeGuide.BackingChord? = nil) -> [Dot] {
        let homeTriad = Set([0, 2, 4].map { pitches[$0] })
        let targets = chord.map { Set($0.tonesMIDI.map(PitchClass.init)) } ?? homeTriad
        return (1...6).flatMap { string in
            frets(view).compactMap { fret in
                let pitch = Fretboard.pitch(string: string, fret: fret)
                guard let degree = pitches.firstIndex(of: pitch),
                    view != .homeChord || homeTriad.contains(pitch) || changed.contains(pitch)
                else { return nil }
                let outsideTheBox =
                    view == .fromPentatonic && box.map { !$0.contains(fret) } == true
                let mark =
                    outsideTheBox
                    ? .rest : mark(of: pitch, degree: degree, in: view, targets: targets)
                return Dot(
                    note: FretNote(string: string, fret: fret, finger: nil, isRoot: mark == .home),
                    label: label(degree: degree, in: view), mark: mark)
            }
        }
    }

    /// What `view`'s marks mean; for targets, naming `chord` while the
    /// backing chords play. Nil for a key's notes, whose only mark, home,
    /// the key under the neck already names.
    public func legend(_ view: View, over chord: ModeGuide.BackingChord? = nil) -> String? {
        switch view {
        case .notes:
            if let newestRule {
                return "Diamond: the newest \(newestKind), \(newestRule)."
            }
            guard !changes.isEmpty else { return nil }
            return changes.count > 1
                ? "Diamonds: \(changedNamed), what make it \(modeName)."
                : "Diamond: \(changedNamed), what makes it \(modeName)."
        case .degrees:
            // A change said in words, Dorian's raised 6th, has a dot that
            // reads as major's degree, so the legend says why it is one.
            let marked = changes.filter { $0.said != $0.degree }
                .map { change in
                    let number = change.degree.drop { "♮♭♯".contains($0) }
                    return ", marked \(number) as in major, where minor has ♭\(number)"
                }
                .joined()
            let diamond =
                changes.count > 1
                ? " The diamonds are \(changedNamed)\(marked)."
                : " The diamond is \(changedNamed)\(marked)."
            let newestDiamond = newest.map {
                " The diamond is \(Spelling.played($0)), the newest \(newestKind)."
            }
            return "Degrees against major: 1 is home."
                + (changes.isEmpty ? newestDiamond ?? "" : diamond)
        case .homeChord:
            let start = "The home chord, \(Spelling.played(homeChord)), where it sits"
            guard !changes.isEmpty else { return start + "." }
            return changes.count > 1
                ? start + ", and the diamonds: \(changedNamed), the notes to lean on over it."
                : start + ", and the diamond: \(changedNamed), the note to lean on over it."
        case .targets:
            let now =
                chord.map { "Now \(Spelling.played($0.symbol))" }
                ?? "Start the backing chords and the targets follow each chord. Now the home chord, \(Spelling.played(homeChord))"
            let diamond =
                changes.isEmpty
                ? "" : "; the \(changes.count > 1 ? "diamonds" : "diamond"), \(changedNamed)"
            return now + ": bright, its notes to land on" + diamond
                + "; faded, the rest of the scale."
        case .fromPentatonic:
            return pentatonicLegend
        }
    }

    /// Where `newest`, `key`'s newest sharp or flat, falls in the key on
    /// `ring`: the major's 7th for a sharp and 4th for a flat, as lessons 4
    /// and 5 teach; a minor key's names its relative major's, as the rule
    /// is the major's and the note is another degree from the minor's home.
    private static func rule(for newest: String, of key: Key, on ring: Key.Ring) -> String {
        let isFlat = newest.hasSuffix("♭")
        let degree = isFlat ? "4th" : "7th"
        switch ring {
        case .major:
            return "always the key’s \(degree) note" + (isFlat ? "" : ", a fret below home")
        case .relativeMinor:
            let minor = key.scale(on: ring)
            let ordinals = ["1st", "2nd", "3rd", "4th", "5th", "6th", "7th"]
            let here = minor.notes.firstIndex(of: newest).map { ordinals[$0] } ?? degree
            return
                "the \(degree) of \(key.name), its relative major, and here \(minor.everydayName)’s \(here)"
        }
    }

    private var changed: Set<PitchClass> {
        Set(changes.compactMap { PitchClass(name: $0.note) })
    }

    private var newestKind: String { newest?.hasSuffix("♭") == true ? "flat" : "sharp" }

    private var modeName: String { mode?.name ?? "" }

    /// "F, the ♭7", "C, the ♭2 and F, the ♭5", or "E, the raised 6th".
    private var changedNamed: String {
        changes.map { "\(Spelling.played($0.note)), the \($0.said)" }.joined(separator: " and ")
    }

    /// Where the hand sits for the box, as a box of dots alone doesn't
    /// say: " Index finger at fret 2, one finger per fret."
    private var hand: String {
        guard let box else { return "" }
        let perFret = box.count == 4 ? ", one finger per fret" : ""
        return " Index finger at fret \(box.lowerBound)\(perFret)."
    }

    private var pentatonicLegend: String {
        guard let pentatonic else {
            return mode.map { "\($0.name)’s flat 5th is in neither pentatonic." } ?? ""
        }
        let changedNotes = changes.map(\.note)
        let squares = pentatonic.added.filter { !changedNotes.contains($0) }
        let squaresNamed = squares.map { Spelling.played($0) }.joined(separator: " and ")
        // The shape is what the player knows, not that key's; a major
        // pentatonic's is named by its own position and the minor box it is.
        let first = ScalePosition.number(1)
        let shape =
            pentatonic.pentatonic.type == .majorPentatonic
            ? "major pentatonic's \(first.name) (the minor pentatonic's box \(first.minorPentatonicBoxShape ?? 2) shape)"
            : "minor pentatonic's box 1"
        let box = "The \(shape), moved to \(Spelling.played(names[0])), bright." + hand
        let faded = " Faded: the rest of the scale."
        guard !changes.isEmpty else {
            return box + " It adds \(squaresNamed), the squares." + faded
        }
        let diamonds = changes.count > 1 ? "the diamonds" : "the diamond"
        let makes = changes.count > 1 ? "make" : "makes"
        let degreesNamed = changes.map(\.said).joined(separator: " and ")
        return box
            // "Marked by squares": a note is drawn wherever the box
            // reaches it, so one note can be two squares.
            + " It adds \(squaresNamed), marked by squares, and \(changedNotes.map { Spelling.played($0) }.joined(separator: " and ")), \(diamonds): the \(degreesNamed) that \(makes) it \(modeName)."
            + faded
    }

    private func mark(
        of pitch: PitchClass, degree: Int, in view: View, targets: Set<PitchClass>
    )
        -> Mark
    {
        let isChanged = changed.contains(pitch)
        switch view {
        case .notes, .degrees:
            let isNewest = newest.flatMap(PitchClass.init(name:)) == pitch
            return degree == 0 ? .home : isChanged || isNewest ? .changed : .plain
        case .homeChord:
            return isChanged ? .changed : degree == 0 ? .home : .target
        case .targets:
            return isChanged ? .changed : targets.contains(pitch) ? .target : .rest
        case .fromPentatonic:
            let isAdded = pentatonic.map { !$0.pentatonic.contains(pitch) } ?? false
            return isChanged ? .changed : isAdded ? .added : degree == 0 ? .home : .plain
        }
    }

    private func label(degree: Int, in view: View) -> String {
        switch view {
        // A changed note as the legend and the diamond name it.
        case .degrees: degrees[degree]
        // The chord's 3rd and 5th as the scale has them: ♭3 in Dorian, ♭5 in Locrian.
        case .homeChord:
            degree == 0 ? "R" : [2, 4].contains(degree) ? degrees[degree] : names[degree]
        default: names[degree]
        }
    }
}
