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
        // Home as the mode spells it: "Hear D♯ Natural Minor, Then D♯
        // Phrygian", not E♭ minor as the chooser writes it.
        yardstick = mode.flatMap { mode in
            mode.yardstick.scaleType.map {
                let home = ModalScale(home: scale.key, mode: mode).notes[0]
                return Line(
                    name: "\(home) \($0 == .major ? "major" : "natural minor")",
                    intervals: $0.intervals)
            }
        }
        backing = mode.map { ModeGuide.backing(of: ModalScale(home: scale.key, mode: $0)) } ?? []
    }

    init(_ modal: ModalScale) {
        home = modal.home
        line = Line(name: modal.name, intervals: modal.mode.intervals)
        let kind = modal.mode.isMajor ? "major" : "natural minor"
        yardstick =
            modal.mode.isYardstick
            ? nil
            : Line(name: "\(modal.notes[0]) \(kind)", intervals: modal.mode.yardstick.intervals)
        backing = ModeGuide.backing(of: modal)
    }

    /// What the comparison plays, in order: the yardstick, then this.
    var heard: [Line] { (yardstick.map { [$0] } ?? []) + [line] }
}

extension String {
    /// The string with its first letter capitalized: "open position" →
    /// "Open position", to start a sentence.
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }

    /// "G natural minor" → "G Natural Minor", for a button's title.
    var titleCased: String {
        split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(
            separator: " ")
    }
}
