import Foundation

/// One way to play a chord: what each string does, from the low E string
/// to the high E, and which finger does it.
public struct Voicing: Hashable, Sendable, Identifiable {
    /// The kinds of shape, easiest first.
    public enum Kind: Hashable, Sendable {
        /// An open chord, using open strings.
        case open
        /// Two or three strings: the root and fifth.
        case power
        /// An open chord's shape (`shape`) with a capo at this fret.
        case capo(Int, shape: Chord)
        /// Four strings, no full barre.
        case small
        /// A full barre with the root on the low E (E shape) or A string.
        case barre
    }

    /// The kind of shape.
    public let kind: Kind
    /// Each string's fret, low E first; nil when the string is not played.
    /// With a capo, frets count from the capo.
    public let frets: [Int?]
    /// Each string's finger, low E first; nil for open or unplayed strings.
    public let fingers: [Int?]
    /// The name the song's chosen shape is saved under.
    public let id: String
    /// What the way is called: "E shape, capo 3".
    public let title: String
    /// A short note on what the shape is and why to pick it.
    public let note: String
    /// Whether it leaves out part of the chord (a power chord standing in
    /// for a major or minor chord).
    public var isSubstitute = false

    /// 1 (easiest) to 3: open and power chords, and open shapes behind a
    /// capo, then small shapes and power chords standing in, then full
    /// barres.
    public var difficulty: Int {
        switch kind {
        case .open, .capo: 1
        case .power: isSubstitute ? 2 : 1
        case .small: 2
        case .barre: 3
        }
    }

    /// The order among ways of the same difficulty: whole chords before a
    /// substitute, small shapes before a capo.
    var order: Int {
        switch kind {
        case .open: 0
        case .power: isSubstitute ? 4 : 1
        case .small: 2
        case .capo: 3
        case .barre: 5
        }
    }

    /// One finger laid flat across neighboring strings at one fret.
    public struct Barre: Hashable, Sendable {
        /// The finger laid flat.
        public let finger: Int
        /// The fret it presses.
        public let fret: Int
        /// The strings it covers, low E as 0.
        public let strings: ClosedRange<Int>

        /// `finger` across `strings` at `fret`.
        public init(finger: Int, fret: Int, strings: ClosedRange<Int>) {
            self.finger = finger
            self.fret = fret
            self.strings = strings
        }
    }

    /// Each finger that presses more than one string at the same fret,
    /// across the strings from its lowest to its highest, first finger first.
    public var barres: [Barre] {
        let pressed = zip(frets, fingers).enumerated().compactMap { string, press in
            press.0.flatMap { fret in press.1.map { (string: string, fret: fret, finger: $0) } }
        }
        let byFinger = Dictionary(grouping: pressed) { [$0.finger, $0.fret] }
        return byFinger.values.compactMap { presses -> Barre? in
            guard presses.count > 1, let first = presses.first,
                let low = presses.map(\.string).min(), let high = presses.map(\.string).max()
            else { return nil }
            return Barre(finger: first.finger, fret: first.fret, strings: low...high)
        }
        .sorted { ($0.finger, $0.fret) < ($1.finger, $1.fret) }
    }

    /// The fret the capo sits at; 0 without one.
    public var capo: Int {
        if case .capo(let fret, _) = kind { fret } else { 0 }
    }

    /// The frets as a chord chart writes them: "x32010", or with frets past
    /// 9 separated: "8-10-10-9-8-8"; behind a capo, "022100 · capo 3".
    public var chart: String {
        capo > 0 ? "\(fretMarks) · capo \(capo)" : fretMarks
    }

    /// The frets alone, without the capo: "022100".
    private var fretMarks: String {
        let marks = frets.map { $0.map(String.init) ?? "x" }
        return frets.contains { ($0 ?? 0) > 9 } ? marks.joined(separator: "-") : marks.joined()
    }

    /// Each string's fret, low E first, written one way whatever the
    /// frets, for a person to read: "x-3-2-0-1-0", "x-x-10-9-8-8". A
    /// chart's run-together "x32010" can't hold a fret past 9.
    public var fretsByString: String {
        frets.map { $0.map(String.init) ?? "x" }.joined(separator: "-")
    }

    /// The shape as dots on a neck, low string first: each played string's
    /// fret, as `frets` counts it, with its finger.
    public var dotsOnTheNeck: [FretNote] {
        frets.enumerated().compactMap { index, fret in
            fret.map { FretNote(string: 6 - index, fret: $0, finger: fingers[index]) }
        }
    }

    /// The fingers that press a string at the same fret in `other` too, so
    /// they can stay down through the change: C to Am keeps the first and
    /// middle. None behind another capo, where the frets aren't alike.
    public func fingersKept(into other: Voicing) -> [Int] {
        guard capo == other.capo else { return [] }
        let shared = Set(dotsOnTheNeck).intersection(other.dotsOnTheNeck)
        return Set(shared.compactMap(\.finger)).sorted()
    }

    /// The dots on the neck a barre doesn't cover: drawn beside each
    /// barre's bar, as a chord box draws them.
    public var dotsBesideTheBarres: [FretNote] {
        let barres = self.barres
        return dotsOnTheNeck.filter { dot in
            !barres.contains { $0.fret == dot.fret && $0.strings.contains(6 - dot.string) }
        }
    }

    /// The strings not played, numbered as a neck numbers them (6 is the
    /// low E).
    public var mutedStrings: Set<Int> {
        Set(frets.enumerated().filter { $0.element == nil }.map { 6 - $0.offset })
    }

    /// The sounding pitches in hertz, low string first, for hearing it.
    public var hertz: [Double] {
        zip(Fretboard.openStrings.reversed(), frets).compactMap { open, fret in
            fret.map { 440 * pow(2, Double(open + $0 + capo - 69) / 12) }
        }
    }
}

/// The ways to play a chord on a standard-tuned guitar.
public enum ChordShapes {
    /// Every way PracticeKit knows to play `chord`, easiest first.
    public static func ways(toPlay chord: Chord) -> [Voicing] {
        let others = otherFingerings(chord)
        let open: [Voicing] =
            openShapes[chord].map { shape in
                // Beside another fingering, each says which fingers it takes.
                let title =
                    others.isEmpty ? "Open chord" : "Open chord, fingers \(fingering(shape))"
                return [
                    voicing(
                        .open, shape, id: "open", title: title,
                        note: "Near the nut, with open strings.")
                ]
            } ?? []
        let unbarred = open + others + power(chord) + small(chord)
        let ways = unbarred + capos(chord) + lowerFirst(barres(chord))
        // Sorting is stable: ways alike keep the order they are made in.
        return ways.sorted { ($0.difficulty, $0.order) < ($1.difficulty, $1.order) }
    }

    /// Barres by fret, the lower on the neck first, as Bm's fret-2 barre is
    /// taught before its fret-7 one.
    private static func lowerFirst(_ barres: [Voicing]) -> [Voicing] {
        barres.sorted { lowestFret($0) < lowestFret($1) }
    }

    /// The lowest fret a shape presses: a barre's fret.
    private static func lowestFret(_ way: Voicing) -> Int {
        way.frets.compactMap { $0 }.min() ?? 0
    }

    /// The fingers a shape takes, low string first: "2-1-3".
    private static func fingering(_ shape: Shape) -> String {
        shape.fingers.filter { $0 > 0 }.map(String.init).joined(separator: "-")
    }

    /// The open G fingered 3-2-4, which teachers give for changing to C:
    /// the ring and middle fingers move over one string to C's x32010 as
    /// they are, where from the 2-1-3 every finger moves.
    private static func otherFingerings(_ chord: Chord) -> [Voicing] {
        guard chord == Self.chord("G") else { return [] }
        return [
            voicing(
                .open, ([3, 2, 0, 0, 0, 3], [3, 2, 0, 0, 0, 4]), id: "open-324",
                title: "Open chord, fingers 3-2-4",
                note:
                    "For changing to C: the ring and middle fingers keep their shape and move over one string."
            )
        ]
    }

    /// Frets and fingers, low E first; -1 is a string not played.
    private typealias Shape = (frets: [Int], fingers: [Int])

    private static func voicing(
        _ kind: Voicing.Kind, _ shape: Shape, id: String, title: String, note: String
    ) -> Voicing {
        Voicing(
            kind: kind, frets: shape.frets.map { $0 < 0 ? nil : $0 },
            // An open string has no finger, whatever the moved shape says.
            fingers: zip(shape.frets, shape.fingers).map { $0 <= 0 || $1 <= 0 ? nil : $1 },
            id: id, title: title, note: note)
    }

    private static func chord(_ name: String) -> Chord {
        Chord(symbol: name) ?? Chord(root: PitchClass(0), quality: .major)
    }

    /// The open chords beginners learn first.
    private static let openShapes: [Chord: Shape] = [
        chord("C"): ([-1, 3, 2, 0, 1, 0], [0, 3, 2, 0, 1, 0]),
        chord("A"): ([-1, 0, 2, 2, 2, 0], [0, 0, 1, 2, 3, 0]),
        chord("G"): ([3, 2, 0, 0, 0, 3], [2, 1, 0, 0, 0, 3]),
        chord("E"): ([0, 2, 2, 1, 0, 0], [0, 2, 3, 1, 0, 0]),
        chord("D"): ([-1, -1, 0, 2, 3, 2], [0, 0, 0, 1, 3, 2]),
        chord("Am"): ([-1, 0, 2, 2, 1, 0], [0, 0, 2, 3, 1, 0]),
        chord("Em"): ([0, 2, 2, 0, 0, 0], [0, 2, 3, 0, 0, 0]),
        chord("Dm"): ([-1, -1, 0, 2, 3, 1], [0, 0, 0, 2, 3, 1]),
        chord("E7"): ([0, 2, 0, 1, 0, 0], [0, 2, 0, 1, 0, 0]),
        chord("A7"): ([-1, 0, 2, 0, 2, 0], [0, 0, 2, 0, 3, 0]),
        chord("D7"): ([-1, -1, 0, 2, 1, 2], [0, 0, 0, 2, 1, 3]),
        chord("G7"): ([3, 2, 0, 0, 0, 1], [3, 2, 0, 0, 0, 1]),
        chord("C7"): ([-1, 3, 2, 3, 1, 0], [0, 3, 2, 4, 1, 0]),
        chord("B7"): ([-1, 2, 1, 2, 0, 2], [0, 2, 1, 3, 0, 4]),
        chord("Am7"): ([-1, 0, 2, 0, 1, 0], [0, 0, 2, 0, 1, 0]),
        chord("Em7"): ([0, 2, 0, 0, 0, 0], [0, 2, 0, 0, 0, 0]),
        chord("Dm7"): ([-1, -1, 0, 2, 1, 1], [0, 0, 0, 2, 1, 1]),
        chord("Cmaj7"): ([-1, 3, 2, 0, 0, 0], [0, 3, 2, 0, 0, 0]),
        chord("Fmaj7"): ([-1, -1, 3, 2, 1, 0], [0, 0, 3, 2, 1, 0]),
        chord("Amaj7"): ([-1, 0, 2, 1, 2, 0], [0, 0, 2, 1, 3, 0]),
        chord("Dmaj7"): ([-1, -1, 0, 2, 2, 2], [0, 0, 0, 1, 1, 1]),
        chord("Gmaj7"): ([3, 2, 0, 0, 0, 2], [3, 2, 0, 0, 0, 1]),
        chord("Asus2"): ([-1, 0, 2, 2, 0, 0], [0, 0, 1, 2, 0, 0]),
        chord("Dsus2"): ([-1, -1, 0, 2, 3, 0], [0, 0, 0, 1, 3, 0]),
        chord("Asus4"): ([-1, 0, 2, 2, 3, 0], [0, 0, 1, 2, 3, 0]),
        chord("Dsus4"): ([-1, -1, 0, 2, 3, 3], [0, 0, 0, 1, 3, 4]),
        chord("Esus4"): ([0, 2, 2, 2, 0, 0], [0, 2, 3, 4, 0, 0]),
    ]

    /// An open shape of the same quality with a capo, when the capo sits at
    /// fret 1 to 7.
    private static func capos(_ chord: Chord) -> [Voicing] {
        openShapes.compactMap { open, shape -> Voicing? in
            let fret = PitchClass(chord.root.value - open.root.value).value
            guard open.quality == chord.quality, (1...7).contains(fret) else { return nil }
            return voicing(
                .capo(fret, shape: open), shape, id: "capo-\(fret)-\(open.symbol)",
                // The capo is said above the cards and in the box.
                title: "\(open.symbol) shape",
                note: "Sounds as \(chord.symbol).")
        }
        .sorted { $0.capo < $1.capo }
    }

    /// The fret of `pitch` on an open string tuned to `open`, from 1 to 12.
    private static func fret(of pitch: PitchClass, onStringTuned open: Int) -> Int {
        let fret = PitchClass(pitch.value - open).value
        return fret == 0 ? 12 : fret
    }

    /// A shape's frets moved up to `root`; unplayed strings stay -1.
    private static func offsets(_ frets: [Int], at root: Int) -> [Int] {
        frets.map { $0 < 0 ? -1 : $0 + root }
    }

    /// Full barres with the root on the low E string and on the A string.
    private static func barres(_ chord: Chord) -> [Voicing] {
        let eShape: [ChordQuality: Shape] = [
            .major: ([0, 2, 2, 1, 0, 0], [1, 3, 4, 2, 1, 1]),
            .minor: ([0, 2, 2, 0, 0, 0], [1, 3, 4, 1, 1, 1]),
            .dominant7: ([0, 2, 0, 1, 0, 0], [1, 3, 1, 2, 1, 1]),
            .minor7: ([0, 2, 0, 0, 0, 0], [1, 3, 1, 1, 1, 1]),
        ]
        // The major's ring finger lies across three strings and mutes the
        // top one, as most hands do; few can let it ring under the bar.
        let aShape: [ChordQuality: Shape] = [
            .major: ([-1, 0, 2, 2, 2, -1], [0, 1, 3, 3, 3, 0]),
            .minor: ([-1, 0, 2, 2, 1, 0], [0, 1, 3, 4, 2, 1]),
            .dominant7: ([-1, 0, 2, 0, 2, 0], [0, 1, 3, 1, 4, 1]),
            .minor7: ([-1, 0, 2, 0, 1, 0], [0, 1, 3, 1, 2, 1]),
            .major7: ([-1, 0, 2, 1, 2, 0], [0, 1, 3, 2, 4, 1]),
            .sus2: ([-1, 0, 2, 2, 0, 0], [0, 1, 3, 4, 1, 1]),
            .sus4: ([-1, 0, 2, 2, 3, 0], [0, 1, 2, 3, 4, 1]),
        ]
        var result: [Voicing] = []
        if let shape = eShape[chord.quality] {
            let root = fret(of: chord.root, onStringTuned: 40)
            let way = voicing(
                .barre, (offsets(shape.frets, at: root), shape.fingers), id: "barre-E",
                title: "\(openShapeName("E", chord.quality))-shape barre",
                note:
                    "Full barre at fret \(root), root on the low E string. The hardest; it builds strength."
            )
            result.append(way)
        }
        if let shape = aShape[chord.quality] {
            let root = fret(of: chord.root, onStringTuned: 45)
            let quiet = "touch the low E with your first finger's tip to keep it quiet."
            let way = voicing(
                .barre, (offsets(shape.frets, at: root), shape.fingers),
                id: "barre-A", title: "\(openShapeName("A", chord.quality))-shape barre",
                note: chord.quality == .major
                    ? "Root on the A string at fret \(root). The ring finger lies across the next three strings and mutes the top one; \(quiet)"
                    : "Barre at fret \(root), root on the A string; \(quiet)")
            result.append(way)
        }
        return result
    }

    /// The open chord a moved shape comes from, as teachers name it: "Em"
    /// for a minor barre with its root on the low E.
    private static func openShapeName(_ root: String, _ quality: ChordQuality) -> String {
        chord(root).rootName + quality.rawValue
    }

    /// The top four strings of the E-shape barre: no full barre to press.
    /// A minor chord rooted lower on the A string takes the open Am's
    /// instead, moved up, as Bm's xx4432 is taught rather than xx9777; a
    /// major chord rooted lower on the D string the open D's, as E♭'s
    /// xx1343 is taught rather than its shape at frets 11 to 13. Each
    /// leaves the low E and A strings out, so the strum starts on the D
    /// string.
    private static func small(_ chord: Chord) -> [Voicing] {
        let shapes: [ChordQuality: Shape] = [
            .major: ([-1, -1, 2, 1, 0, 0], [0, 0, 3, 2, 1, 1]),
            .minor: ([-1, -1, 2, 0, 0, 0], [0, 0, 3, 1, 1, 1]),
            .dominant7: ([-1, -1, 0, 1, 0, 0], [0, 0, 1, 2, 1, 1]),
        ]
        guard let shape = shapes[chord.quality] else { return [] }
        let strum = " Start your strum on the D string."
        let root = fret(of: chord.root, onStringTuned: 40)
        let rootOnA = fret(of: chord.root, onStringTuned: 45)
        let rootOnD = fret(of: chord.root, onStringTuned: 50)
        // Not at the nut, where it is the open D chord itself.
        if chord.quality == .major, rootOnD > 0, rootOnD < root {
            let frets = rootOnD == 1 ? "1 fret" : "\(rootOnD) frets"
            return [
                voicing(
                    .small, (offsets([-1, -1, 0, 2, 3, 2], at: rootOnD), [0, 0, 1, 2, 4, 3]),
                    id: "small", title: "Four-string shape",
                    note: "The open D shape moved up \(frets), your first finger on the D string."
                        + strum)
            ]
        }
        if chord.quality == .minor, rootOnA < root {
            let frets = rootOnA == 1 ? "1 fret" : "\(rootOnA) frets"
            return [
                voicing(
                    .small, (offsets([-1, -1, 2, 2, 1, 0], at: rootOnA), [0, 0, 3, 4, 2, 1]),
                    id: "small", title: "Four-string shape",
                    note:
                        "The open Am shape moved up \(frets): your first finger takes the top string the nut played, and the other three make the Am shape. No barre to press."
                        + strum)
            ]
        }
        return [
            voicing(
                .small, (offsets(shape.frets, at: root), shape.fingers),
                id: "small", title: "Four-string shape",
                note: "First finger across fret \(root), no full barre." + strum)
        ]
    }

    /// Root, fifth and octave with the root on the low E string, and on
    /// the A string.
    private static func power(_ chord: Chord) -> [Voicing] {
        guard chord.quality == .power || chord.quality == .major || chord.quality == .minor else {
            return []
        }
        return PowerString.both.map { string in
            let isOpen = PitchClass(string.open).value == chord.root.value
            let root = isOpen ? 0 : fret(of: chord.root, onStringTuned: string.open)
            let shape = (offsets(string.frets, at: root), isOpen ? string.atNut : string.moved)
            // Spelled as the chord it stands in for: C♯m's is C♯5, not D♭5.
            // Named in the note, not the title, where "G5" reads as a fret.
            let name = chord.rootName + ChordQuality.power.rawValue
            let what =
                "\(name): root (the note it's named for),\(isOpen ? " the \(string.name) open," : "") fifth and octave: no third, so neither major nor minor. Lay your first finger lightly across the higher strings to mute them."
            let note =
                chord.quality == .power
                ? what : "\(what) For rock rhythm when the full chord is too much."
            // Two power chords to a chord, so each says where its root is.
            var power = voicing(
                .power, shape, id: string.id, title: "Power chord, root on the \(string.shortName)",
                note: note)
            power.isSubstitute = chord.quality != .power
            return power
        }
    }
}

/// A power chord's shape with its root on one string: its fingers up the
/// neck, and with the root open (E5 and A5, fingered 1 and 2).
private struct PowerString {
    let open: Int
    let frets: [Int]
    let moved: [Int]
    let atNut: [Int]
    let id: String
    let name: String
    /// The name a card's title has room for: "low E".
    let shortName: String

    static let both = [
        PowerString(
            open: 40, frets: [0, 2, 2, -1, -1, -1], moved: [1, 3, 4, 0, 0, 0],
            atNut: [0, 1, 2, 0, 0, 0], id: "power", name: "low E string", shortName: "low E"),
        PowerString(
            open: 45, frets: [-1, 0, 2, 2, -1, -1], moved: [0, 1, 3, 4, 0, 0],
            atNut: [0, 0, 1, 2, 0, 0], id: "power-A", name: "A string", shortName: "A string"),
    ]
}
