import Theory

/// A scale as ``ScaleListener`` plays it: its home and notes, the major or
/// minor it is heard against, and its backing chords. Made from a drill's
/// scale or from any of the seven modes, Locrian included.
struct Hearable: Equatable {
    /// One scale to play up and down.
    struct Line: Equatable {
        /// "G Mixolydian".
        let name: String
        /// Semitones above home, rising within an octave.
        let intervals: [Int]
    }

    let home: PitchClass
    let line: Line
    /// The major or minor heard before it; nil for a scale that is one.
    let yardstick: Line?
    /// A mode's backing loop; empty for a scale that isn't a mode.
    let backing: [ModeGuide.BackingChord]

    init(_ scale: Scale) {
        home = scale.key
        line = Line(name: scale.name, intervals: scale.type.intervals)
        let mode = scale.type.mode
        yardstick = mode?.yardstick.scaleType.map {
            Line(name: Scale(key: scale.key, type: $0).name, intervals: $0.intervals)
        }
        backing = mode.map { ModeGuide.backing(home: scale.key, mode: $0) } ?? []
    }

    init(_ modal: ModalScale) {
        home = modal.home
        line = Line(name: modal.name, intervals: modal.mode.intervals)
        let kind = modal.mode.isMajor ? "major" : "natural minor"
        yardstick =
            modal.mode.isYardstick
            ? nil
            : Line(name: "\(modal.notes[0]) \(kind)", intervals: modal.mode.yardstick.intervals)
        backing = ModeGuide.backing(home: modal.home, mode: modal.mode)
    }

    /// What the comparison plays, in order: the yardstick, then this.
    var heard: [Line] { (yardstick.map { [$0] } ?? []) + [line] }
}

extension String {
    /// "G natural minor" → "G Natural Minor", for a button's title.
    var titleCased: String {
        split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(
            separator: " ")
    }
}
