/// How a beat is played.
public enum BeatEmphasis: UInt16, CaseIterable, Sendable {
    /// Louder and higher: the start of a group.
    case accent
    /// An ordinary beat.
    case normal
    /// Not played.
    case silent
}

/// The sound of the clicks.
public enum ClickSound: String, CaseIterable, Sendable {
    case click, woodblock, hiHat
    /// A voice counting the beats ("one, two, three, four", "and" between).
    /// Until its words are ready it plays the click.
    case spoken
}

/// Everything the metronome plays by (docs/design.md, *Metronome*). A plain
/// value with no arrays, so the audio thread can copy it without allocating.
public struct MetronomeSettings: Equatable, Sendable {
    /// The slowest and fastest tempos offered.
    public static let tempoRange = 30.0...240.0
    /// The time signatures offered, as (beats, note value).
    public static let meters = [(2, 4), (3, 4), (4, 4), (5, 4), (6, 8), (7, 8)]

    /// Beats per minute, kept within ``tempoRange``.
    public var tempoBPM = 100.0 {
        didSet {
            tempoBPM = min(max(tempoBPM, Self.tempoRange.lowerBound), Self.tempoRange.upperBound)
        }
    }
    /// Beats in a bar, 1 to 8.
    public private(set) var beatsPerBar = 4
    /// The note that gets a beat (4 or 8), for display.
    public private(set) var noteValue = 4
    /// Clicks per beat: 1 quarter, 2 eighths, 3 triplets, 4 sixteenths.
    /// The extra clicks are softer.
    public var clicksPerBeat = 1 {
        didSet { clicksPerBeat = min(max(clicksPerBeat, 1), 4) }
    }
    /// The sound.
    public var sound = ClickSound.click
    /// Click volume, 0 to 1.
    public var volume: Float = 0.8
    /// Gap click: bars played, then bars left silent (0 for no gap).
    public var gapBarsOn = 0
    /// Gap click: bars left silent after ``gapBarsOn`` bars.
    public var gapBarsOff = 0
    /// Speed trainer: BPM added every ``trainerEveryBars`` bars (0 for off).
    public var trainerStepBPM = 0
    /// Speed trainer: how many bars between steps.
    public var trainerEveryBars = 4
    /// Speed trainer: the tempo it stops at.
    public var trainerCapBPM = 160.0
    /// Bars counted in before the rhythm starts: 0, 1 or 2. Every beat of a
    /// count-in clicks; the gap click and speed trainer count from after it.
    public var countInBars = 0 {
        didSet { countInBars = min(max(countInBars, 0), 2) }
    }
    private var emphasisBits: UInt16 = 0

    /// 4/4 at 100 BPM, accent on 1.
    public init() {
        setMeter(beats: 4, noteValue: 4)
    }

    /// Changes the time signature, with the start of each group accented.
    public mutating func setMeter(beats: Int, noteValue: Int) {
        beatsPerBar = min(max(beats, 1), 8)
        self.noteValue = noteValue
        accentGroupStarts()
    }

    /// The beats (from 0) that start a group: 1 and 4 in 6/8, felt as two
    /// groups of three eighths; 1 alone otherwise.
    public var groupStarts: [Int] {
        beatsPerBar == 6 && noteValue == 8 ? [0, 3] : [0]
    }

    /// Whether the bar has a backbeat to click alone: 2/4 and 4/4.
    public var hasBackbeat: Bool {
        noteValue == 4 && (beatsPerBar == 2 || beatsPerBar == 4)
    }

    /// How beat `beat` (from 0) is played.
    public func emphasis(ofBeat beat: Int) -> BeatEmphasis {
        BeatEmphasis(rawValue: (emphasisBits >> UInt16(2 * (beat % 8))) & 0b11) ?? .normal
    }

    /// Sets how beat `beat` (from 0) is played.
    public mutating func setEmphasis(_ emphasis: BeatEmphasis, ofBeat beat: Int) {
        let shift = UInt16(2 * (beat % 8))
        emphasisBits = (emphasisBits & ~(0b11 << shift)) | (emphasis.rawValue << shift)
    }

    /// Preset: the start of each group accented (``groupStarts``), the
    /// rest normal.
    public mutating func accentGroupStarts() {
        let starts = groupStarts
        for beat in 0..<8 { setEmphasis(starts.contains(beat) ? .accent : .normal, ofBeat: beat) }
    }

    /// Preset: every beat the same.
    public mutating func allEven() {
        for beat in 0..<8 { setEmphasis(.normal, ofBeat: beat) }
    }

    /// Preset: only beats 2 and 4 (the backbeat), the rest silent.
    public mutating func twoAndFourOnly() {
        for beat in 0..<8 { setEmphasis(beat % 2 == 1 ? .normal : .silent, ofBeat: beat) }
    }

    /// The tempo in bar `bar` (from 0), with the speed trainer's steps.
    public func tempo(inBar bar: Int) -> Double {
        guard trainerStepBPM > 0, trainerEveryBars > 0 else { return tempoBPM }
        let stepped = tempoBPM + Double(trainerStepBPM * (bar / trainerEveryBars))
        return min(max(stepped, tempoBPM), max(trainerCapBPM, tempoBPM))
    }

    /// Whether bar `bar` (from 0) is a silent bar of the gap click.
    public func isGap(bar: Int) -> Bool {
        guard gapBarsOn > 0, gapBarsOff > 0 else { return false }
        return bar % (gapBarsOn + gapBarsOff) >= gapBarsOn
    }
}
