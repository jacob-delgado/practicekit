/// A song's key as heard with the player's Key shift: the recording's
/// chords and notes named as they sound, spelled as the key heard writes
/// them, and that key named for the Key control.
public struct HeardKey: Equatable, Sendable {
    /// The recording's key, if known.
    public let recorded: ModalScale?
    /// How far the song is moved.
    public let shift: KeyShift

    /// The song in `recorded`, moved by `shift`.
    public init(recorded: ModalScale?, shift: KeyShift) {
        self.recorded = recorded
        self.shift = shift
    }

    /// The key heard; nil when the recording's isn't known.
    public var heard: ModalScale? { recorded?.shifted(by: shift) }

    /// A recorded chord as heard: Am7 up 2 is "Bm7", and a song in G down 2
    /// has "B♭" where the recording has C.
    public func name(of chord: Chord) -> String {
        let moved = chord.transposed(by: shift)
        guard let heard else { return moved.symbol }
        return heard.spell(rootOf: moved) + moved.quality.rawValue
    }

    /// The song's chords as a guitar with a capo on fret `capo` plays
    /// them: named by their shapes, as a chart for a capo is written. A
    /// song in G shifted up 2 to A is G shapes behind a capo on 2.
    public func behind(capo: Int) -> HeardKey {
        HeardKey(recorded: recorded, shift: shift.down(by: capo))
    }

    /// What to play behind a capo of the person's own on fret `capo`, on
    /// a guitar in `tuning`: "Play G shapes with capo 2; the song stays in
    /// A.", and on a guitar tuned a half step down, D shapes with capo 2
    /// for a song in E♭: the capo raises them two frets and the tuning
    /// lowers them one. Nil when the recording's key isn't known.
    public func shapesAdvice(capo: Int, tuning: GuitarTuning = .standard) -> String? {
        guard let heard, let shape = shapes(behindCapo: capo, in: tuning) else { return nil }
        let tuned = (tuning.shapesOffset ?? 0) == 0 ? "" : " in \(tuning.name)"
        return
            "Play \(shape) shapes with capo \(capo)\(tuned); the song stays in \(Self.name(of: heard))."
    }

    /// The shapes a guitar in `tuning` plays the song with behind a capo
    /// on fret `capo`, named by their key: "G", "Am". Nil when the
    /// recording's key isn't known, or on an open tuning, whose shapes are
    /// its own.
    public func shapes(behindCapo capo: Int, in tuning: GuitarTuning) -> String? {
        guard let offset = tuning.shapesOffset, let shapes = behind(capo: capo + offset).heard
        else { return nil }
        return shapes.notes[0] + (shapes.isMinor ? "m" : "")
    }

    /// The chord the recording has where `heard` is heard: what a chord
    /// named by ear is kept as, whatever the shift.
    public func recorded(_ heard: Chord) -> Chord {
        heard.transposed(by: shift.reversed)
    }

    /// A recorded note (a MIDI number) as heard, with its octave: B3 up 1
    /// is "C4".
    public func name(ofNote midi: Int) -> String {
        Self.spell(midi + shift.semitones, in: heard)
    }

    /// A recorded note (a MIDI number) as heard, without its octave, as
    /// the key spells it: G♯4 in A minor up 1 is "A".
    public func pitchName(ofNote midi: Int) -> String {
        let pitch = PitchClass(midi + shift.semitones)
        return heard?.spell(pitch) ?? pitch.name(flats: false)
    }

    /// A note as the recording has it, with its octave: a guitar string's,
    /// which the shift leaves alone, since it moves the song, not the
    /// strings.
    public func recordedName(ofNote midi: Int) -> String {
        Self.spell(midi, in: recorded)
    }

    /// The key heard, named as a guitarist names it: "A", "F minor"; nil
    /// when the recording's isn't known.
    public var heardName: String? { heard.map(Self.name(of:)) }

    /// The key for the Key control, its shift counted in frets as a
    /// guitarist moves a shape: "Original", "A (up 2 frets)" for a song in
    /// G, "F minor (up 1 fret)" for one in E minor, or "Up 2 frets" when
    /// the recording's key isn't known.
    public var shown: String { phrase.capitalizedFirst }

    /// The key after a label, as a sentence goes on: "Key: A (up 2 frets)",
    /// "Key: down 1 fret" when the recording's key isn't known, or
    /// "Key: original".
    public var phrase: String {
        guard shift != .none else { return "original" }
        guard let heard else { return move }
        return "\(Self.name(of: heard)) (\(move))"
    }

    /// The key as a guitarist names it, for a list of songs: "G", "E
    /// minor", "A (up 2 frets)" moved from G; with the recording's key
    /// unknown only the move, "down 1 fret", and nil when it isn't moved.
    public var named: String? {
        guard shift == .none else { return phrase }
        return heard.map(Self.name(of:))
    }

    /// The key for VoiceOver: "Original", "A, up 2 frets" for a song in G,
    /// or "Down 1 fret" when the recording's key isn't known.
    public var spoken: String {
        guard shift != .none else { return "Original" }
        guard let heard else { return move.capitalizedFirst }
        return "\(Self.name(of: heard)), \(move)"
    }

    /// The key heard in a chord symbol's few letters, for a crowded bar:
    /// "A", "F♯m"; or with the key unknown the shift in words, "Up 2", or
    /// "Original", as the Key control says them.
    public var short: String {
        guard let heard else {
            let semitones = shift.semitones
            guard semitones != 0 else { return "Original" }
            return "\(semitones > 0 ? "Up" : "Down") \(abs(semitones))"
        }
        return heard.notes[0] + (heard.isMinor ? "m" : "")
    }

    /// Every form ``short`` takes for this recording at the shifts the
    /// player plays (``KeyShift/playable``), each once: what a crowded bar
    /// lays the key out by, so moving it never moves the bar's other parts.
    public var shortFormsAtEveryShift: [String] {
        var forms: [String] = []
        for shift in KeyShift.playable {
            let form = HeardKey(recorded: recorded, shift: shift).short
            if !forms.contains(form) { forms.append(form) }
        }
        return forms
    }

    /// How far the song is moved, in frets: "up 2 frets", "down 1 fret".
    public var move: String {
        let count = abs(shift.semitones)
        let frets = count == 1 ? "1 fret" : "\(count) frets"
        return "\(shift > .none ? "up" : "down") \(frets)"
    }

    /// "A" for a major key, "F minor", "A Mixolydian".
    private static func name(of key: ModalScale) -> String {
        switch key.mode {
        case .ionian: key.notes[0]
        case .aeolian: "\(key.notes[0]) minor"
        default: key.name
        }
    }

    /// The octave goes with the letter: B4 written as G♭ major's fourth is
    /// C♭5.
    private static func spell(_ midi: Int, in key: ModalScale?) -> String {
        let pitch = PitchClass(midi)
        let name = key?.spell(pitch) ?? pitch.name(flats: false)
        let octave = midi / 12 - 1 + (name.hasPrefix("C♭") ? 1 : name.hasPrefix("B♯") ? -1 : 0)
        return name + "\(octave)"
    }
}

extension String {
    /// "Up 2" from "up 2".
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension KeyShift {
    /// Whether it moves the song a whole octave, which keeps its key.
    private var isAnOctave: Bool { semitones.magnitude == 12 }

    /// The move in frets as the Key control counts, with the key heard
    /// when the song's recorded key is known: "up 1 fret (B♭ minor)",
    /// "down 2 frets", "an octave up".
    public func saidAsMoved(recorded: ModalScale?) -> String {
        guard !isAnOctave else { return said ?? "" }
        let heard = HeardKey(recorded: recorded, shift: self)
        return heard.move + (heard.heardName.map { " (\($0))" } ?? "")
    }
}
