import Foundation

/// One chord as a guitarist would play it in standard tuning: its name, a
/// voicing, and the family of shape it comes from. The database the Daily
/// Quiz asks "What chord is this?" from.
public struct ChordVoicing: Hashable, Sendable, Identifiable {
    /// Where the shape comes from.
    public enum Shape: String, Hashable, Sendable, CaseIterable {
        /// An open chord, using open strings.
        case open
        /// The open E chord's shape moved up the neck: root on the low E.
        case eShape
        /// The open A chord's shape moved up the neck: root on the A string.
        case aShape
        /// The open C chord's shape moved up the neck, behind a barre.
        case cShape
        /// The open D chord's shape moved up the neck: root on the D string.
        case dShape
    }

    /// The chord.
    public let chord: Chord
    /// The bass note of a slash chord ("D/F♯"); nil when the root is lowest.
    public let bass: PitchClass?
    /// The shape's family.
    public let shape: Shape
    /// What each string does, low E first.
    public let voicing: Voicing

    /// "D/F♯", "Bm7♭5", "B♭maj7".
    public var name: String {
        guard let bassName else { return chord.symbol }
        return chord.symbol + "/" + bassName
    }

    /// A slash chord's bass note as its name spells it: "F♯" in D/F♯, not
    /// G♭; nil when the root is lowest.
    public var bassName: String? {
        guard let bass else { return nil }
        let interval = PitchClass(bass.value - chord.root.value).value
        // Letter steps above the root for each interval: a minor second
        // is a second (C/D♭), a minor sixth a sixth (C/A♭).
        let steps =
            [0: 0, 1: 1, 2: 1, 3: 2, 4: 2, 5: 3, 6: 4, 7: 4, 8: 5, 9: 5, 10: 6, 11: 6][interval]
            ?? 0
        return Spelling.name(bass, stepsAbove: chord.rootName, steps: steps)
    }

    /// The name and the frets: unique in the library.
    public var id: String { "\(name) \(voicing.chart)" }

    /// The sounding notes as MIDI numbers, low string first.
    public var midiNotes: [Int] {
        zip(Fretboard.openStrings.reversed(), voicing.frets).compactMap { open, fret in
            fret.map { open + $0 }
        }
    }

    /// The highest fret pressed; 0 for an all-open chord.
    public var highestFret: Int { voicing.frets.compactMap(\.self).max() ?? 0 }
}

/// Every chord PracticeKit can show on a guitar: open chords, sixths, add9s
/// and slash chords as they are usually played, and the movable E, A, C
/// and D shapes on every root up to the 20th fret.
public enum ChordLibrary {
    /// The highest fret any voicing uses: every common acoustic and
    /// electric guitar has at least 20.
    public static let lastFret = 20

    /// Every voicing, open chords first, then by shape and fret.
    public static let all: [ChordVoicing] = opens + movables

    /// The voicings of `chord`, without a slash bass.
    public static func voicings(of chord: Chord) -> [ChordVoicing] {
        all.filter { $0.chord == chord && $0.bass == nil }
    }

    /// Frets relative to the shape's position (nil: not played) and the
    /// finger on each string (0: open or not played), low E first.
    private typealias Template = (frets: [Int?], fingers: [Int])

    private static func make(
        _ symbol: String, bass: String? = nil, _ shape: ChordVoicing.Shape, _ frets: [Int?],
        _ fingers: [Int]
    ) -> ChordVoicing {
        let chord = Chord(symbol: symbol) ?? Chord(root: PitchClass(0), quality: .major)
        let kind: Voicing.Kind =
            switch shape {
            case .open: chord.quality == .power ? .power : .open
            case .eShape, .aShape: chord.quality == .power ? .power : .barre
            case .cShape, .dShape: .small
            }
        let voicing = Voicing(
            kind: kind, frets: frets,
            fingers: zip(frets, fingers).map { fret, finger in
                fret == nil || fret == 0 || finger == 0 ? nil : finger
            },
            id:
                "\(shape.rawValue)-\(frets.map { $0.map(String.init) ?? "x" }.joined(separator: "."))",
            title: "", note: "")
        return ChordVoicing(
            chord: chord, bass: bass.flatMap(PitchClass.init(name:)), shape: shape,
            voicing: voicing)
    }

    /// Open chords as guitarists play them, including the sixths, add9s,
    /// power chords and slash chords that are only played open. Left out:
    /// shapes that read as another chord just as well, like x32210 (C6
    /// without its fifth, or Am/C).
    private static let opens: [ChordVoicing] = [
        make("C", .open, [nil, 3, 2, 0, 1, 0], [0, 3, 2, 0, 1, 0]),
        make("A", .open, [nil, 0, 2, 2, 2, 0], [0, 0, 1, 2, 3, 0]),
        make("G", .open, [3, 2, 0, 0, 0, 3], [2, 1, 0, 0, 0, 3]),
        make("E", .open, [0, 2, 2, 1, 0, 0], [0, 2, 3, 1, 0, 0]),
        make("D", .open, [nil, nil, 0, 2, 3, 2], [0, 0, 0, 1, 3, 2]),
        make("Am", .open, [nil, 0, 2, 2, 1, 0], [0, 0, 2, 3, 1, 0]),
        make("Em", .open, [0, 2, 2, 0, 0, 0], [0, 2, 3, 0, 0, 0]),
        make("Dm", .open, [nil, nil, 0, 2, 3, 1], [0, 0, 0, 2, 3, 1]),
        make("E7", .open, [0, 2, 0, 1, 0, 0], [0, 2, 0, 1, 0, 0]),
        make("A7", .open, [nil, 0, 2, 0, 2, 0], [0, 0, 2, 0, 3, 0]),
        make("D7", .open, [nil, nil, 0, 2, 1, 2], [0, 0, 0, 2, 1, 3]),
        make("G7", .open, [3, 2, 0, 0, 0, 1], [3, 2, 0, 0, 0, 1]),
        make("C7", .open, [nil, 3, 2, 3, 1, 0], [0, 3, 2, 4, 1, 0]),
        make("B7", .open, [nil, 2, 1, 2, 0, 2], [0, 2, 1, 3, 0, 4]),
        make("Am7", .open, [nil, 0, 2, 0, 1, 0], [0, 0, 2, 0, 1, 0]),
        make("Em7", .open, [0, 2, 0, 0, 0, 0], [0, 2, 0, 0, 0, 0]),
        make("Dm7", .open, [nil, nil, 0, 2, 1, 1], [0, 0, 0, 2, 1, 1]),
        make("Cmaj7", .open, [nil, 3, 2, 0, 0, 0], [0, 3, 2, 0, 0, 0]),
        make("Fmaj7", .open, [nil, nil, 3, 2, 1, 0], [0, 0, 3, 2, 1, 0]),
        make("Amaj7", .open, [nil, 0, 2, 1, 2, 0], [0, 0, 2, 1, 3, 0]),
        make("Dmaj7", .open, [nil, nil, 0, 2, 2, 2], [0, 0, 0, 1, 1, 1]),
        make("Gmaj7", .open, [3, 2, 0, 0, 0, 2], [3, 2, 0, 0, 0, 1]),
        make("Asus2", .open, [nil, 0, 2, 2, 0, 0], [0, 0, 1, 2, 0, 0]),
        make("Dsus2", .open, [nil, nil, 0, 2, 3, 0], [0, 0, 0, 1, 3, 0]),
        make("Asus4", .open, [nil, 0, 2, 2, 3, 0], [0, 0, 1, 2, 3, 0]),
        make("Dsus4", .open, [nil, nil, 0, 2, 3, 3], [0, 0, 0, 1, 3, 4]),
        make("Esus4", .open, [0, 2, 2, 2, 0, 0], [0, 2, 3, 4, 0, 0]),
        make("E5", .open, [0, 2, 2, nil, nil, nil], [0, 1, 2, 0, 0, 0]),
        make("A5", .open, [nil, 0, 2, 2, nil, nil], [0, 0, 1, 2, 0, 0]),
        make("D5", .open, [nil, nil, 0, 2, 3, nil], [0, 0, 0, 1, 3, 0]),
        make("A6", .open, [nil, 0, 2, 2, 2, 2], [0, 0, 1, 1, 1, 1]),
        make("D6", .open, [nil, nil, 0, 2, 0, 2], [0, 0, 0, 1, 0, 2]),
        make("E6", .open, [0, 2, 2, 1, 2, 0], [0, 2, 3, 1, 4, 0]),
        make("G6", .open, [3, 2, 0, 0, 0, 0], [3, 2, 0, 0, 0, 0]),
        make("Cadd9", .open, [nil, 3, 2, 0, 3, 0], [0, 2, 1, 0, 3, 0]),
        make("Gadd9", .open, [3, 2, 0, 2, 0, 3], [2, 1, 0, 3, 0, 4]),
        make("Eadd9", .open, [0, 2, 4, 1, 0, 0], [0, 2, 4, 1, 0, 0]),
        make("Aadd9", .open, [nil, 0, 2, 4, 2, 0], [0, 0, 1, 4, 2, 0]),
        make("D", bass: "F♯", .open, [2, nil, 0, 2, 3, 2], [2, 0, 0, 1, 4, 3]),
        make("G", bass: "B", .open, [nil, 2, 0, 0, 0, 3], [0, 1, 0, 0, 0, 3]),
        make("C", bass: "G", .open, [3, 3, 2, 0, 1, 0], [4, 3, 2, 0, 1, 0]),
        make("C", bass: "E", .open, [0, 3, 2, 0, 1, 0], [0, 3, 2, 0, 1, 0]),
        make("Am", bass: "G", .open, [3, nil, 2, 2, 1, 0], [4, 0, 2, 3, 1, 0]),
        make("A", bass: "E", .open, [0, 0, 2, 2, 2, 0], [0, 0, 1, 2, 3, 0]),
        make("E", bass: "G♯", .open, [4, nil, 2, 1, 0, 0], [4, 0, 2, 1, 0, 0]),
    ]

    /// A movable shape: the string its root is on (0 is the low E), the
    /// root's fret within the template, and each quality's template.
    private struct Family {
        let shape: ChordVoicing.Shape
        let string: Int
        let rootAt: Int
        let templates: [ChordQuality: Template]
    }

    /// The movable shapes.
    private static let families: [Family] = [
        Family(
            shape: .eShape, string: 0, rootAt: 0,
            templates: [
                .major: ([0, 2, 2, 1, 0, 0], [1, 3, 4, 2, 1, 1]),
                .minor: ([0, 2, 2, 0, 0, 0], [1, 3, 4, 1, 1, 1]),
                .dominant7: ([0, 2, 0, 1, 0, 0], [1, 3, 1, 2, 1, 1]),
                .minor7: ([0, 2, 0, 0, 0, 0], [1, 3, 1, 1, 1, 1]),
                .major7: ([0, nil, 1, 1, 0, nil], [1, 0, 3, 4, 2, 0]),
                .minor7Flat5: ([0, nil, 0, 0, -1, nil], [2, 0, 3, 4, 1, 0]),
                .diminished: ([0, 1, 2, 0, nil, nil], [1, 2, 3, 1, 0, 0]),
                .sus4: ([0, 2, 2, 2, 0, 0], [1, 2, 3, 4, 1, 1]),
                .power: ([0, 2, 2, nil, nil, nil], [1, 3, 4, 0, 0, 0]),
            ]
        ),
        Family(
            shape: .aShape, string: 1, rootAt: 0,
            templates: [
                // The ring finger's bar mutes the top string.
                .major: ([nil, 0, 2, 2, 2, nil], [0, 1, 3, 3, 3, 0]),
                .minor: ([nil, 0, 2, 2, 1, 0], [0, 1, 3, 4, 2, 1]),
                .dominant7: ([nil, 0, 2, 0, 2, 0], [0, 1, 3, 1, 4, 1]),
                .minor7: ([nil, 0, 2, 0, 1, 0], [0, 1, 3, 1, 2, 1]),
                .major7: ([nil, 0, 2, 1, 2, 0], [0, 1, 3, 2, 4, 1]),
                .minor7Flat5: ([nil, 0, 1, 0, 1, nil], [0, 1, 3, 2, 4, 0]),
                .diminished: ([nil, 0, 1, 2, 1, nil], [0, 1, 2, 4, 3, 0]),
                .sus2: ([nil, 0, 2, 2, 0, 0], [0, 1, 3, 4, 1, 1]),
                .sus4: ([nil, 0, 2, 2, 3, 0], [0, 1, 2, 3, 4, 1]),
                .sixth: ([nil, 0, 2, 2, 2, 2], [0, 1, 3, 3, 3, 3]),
                .power: ([nil, 0, 2, 2, nil, nil], [0, 1, 3, 4, 0, 0]),
            ]
        ),
        Family(
            shape: .cShape, string: 1, rootAt: 3,
            templates: [
                .major: ([nil, 3, 2, 0, 1, 0], [0, 4, 3, 1, 2, 1])
            ]
        ),
        Family(
            shape: .dShape, string: 2, rootAt: 0,
            templates: [
                .major: ([nil, nil, 0, 2, 3, 2], [0, 0, 1, 2, 4, 3]),
                .minor: ([nil, nil, 0, 2, 3, 1], [0, 0, 1, 3, 4, 2]),
                .dominant7: ([nil, nil, 0, 2, 1, 2], [0, 0, 1, 3, 2, 4]),
            ]
        ),
    ]

    /// Every movable shape on every root, at each position between the 1st
    /// and the 20th fret.
    private static let movables: [ChordVoicing] = families.flatMap { family in
        family.templates.sorted { $0.key.rawValue < $1.key.rawValue }.flatMap { entry in
            (1...lastFret).compactMap { position in
                place(family, entry.key, entry.value, at: position)
            }
        }
    }

    /// `template` of `family` with its lowest fret at `position`, or nil
    /// when it would run past the last fret.
    private static func place(
        _ family: Family, _ quality: ChordQuality, _ template: Template, at position: Int
    ) -> ChordVoicing? {
        let frets = template.frets.map { $0.map { $0 + position } }
        guard let top = frets.compactMap(\.self).max(), top <= lastFret else { return nil }
        let open = Fretboard.openStrings.reversed()[family.string]
        let chord = Chord(root: PitchClass(open + position + family.rootAt), quality: quality)
        return make(chord.symbol, family.shape, frets, template.fingers)
    }
}
